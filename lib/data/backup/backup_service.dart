import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../core/app_info.dart';
import '../../core/canonical_json.dart';
import '../../core/date_only.dart';
import '../../data/db/app_database.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/post_it_history.dart';
import '../../domain/entities/routine.dart';
import '../../domain/entities/tag.dart';
import '../db/converters.dart';
import '../mappers/mappers.dart';
import '../repositories/drift_routine_repository.dart';
import '../sync/pending_tombstones.dart';
import '../sync/sync_payload.dart';
import 'backup_document.dart';

/// Snapshot local criado antes de uma importação.
final class BackupSnapshot {
  const BackupSnapshot({
    required this.path,
    required this.createdAt,
    required this.sizeBytes,
  });

  final String path;
  final DateTime createdAt;
  final int sizeBytes;
}

final class BackupImportResult {
  const BackupImportResult({
    required this.counts,
    required this.snapshot,
    this.preservedTombstones = 0,
    this.importedTombstones = 0,
  });

  final BackupCounts counts;
  final BackupSnapshot snapshot;

  /// Exclusões pendentes mantidas na outbox e reaplicadas após a restauração.
  final int preservedTombstones;

  /// Tombstones distintos recebidos do arquivo de backup.
  final int importedTombstones;
}

/// Exportação, validação e restauração completas do banco local.
final class BackupService {
  BackupService({
    required AppDatabase database,
    required this.backupDirectory,
    DateTime Function()? now,
    this.appVersion = appVersionString,
  }) : _db = database,
       _now = now ?? DateTime.now;

  static const _snapshotPrefix = 'pre-import-';
  static const _snapshotRetention = 5;

  final AppDatabase _db;
  final Future<Directory> Function() backupDirectory;
  final DateTime Function() _now;
  final String appVersion;

  Future<BackupDocument> buildExport() {
    return _db.transaction(() async {
      final postIts = await (_db.select(
        _db.postIts,
      )..orderBy([(table) => OrderingTerm(expression: table.id)])).get();
      final notes = await (_db.select(
        _db.notes,
      )..orderBy([(table) => OrderingTerm(expression: table.id)])).get();
      final noteLines =
          await (_db.select(_db.noteLines)..orderBy([
                (table) => OrderingTerm(expression: table.noteId),
                (table) => OrderingTerm(expression: table.position),
                (table) => OrderingTerm(expression: table.id),
              ]))
              .get();
      final history =
          await (_db.select(_db.postItHistoryEntries)..orderBy([
                (table) => OrderingTerm(expression: table.createdAt),
                (table) => OrderingTerm(expression: table.id),
              ]))
              .get();
      final settings =
          await (_db.select(_db.appSettings)
                ..where((table) => table.key.like('planner.sync.%').not())
                ..orderBy([(table) => OrderingTerm(expression: table.key)]))
              .get();
      final tags = await (_db.select(
        _db.tags,
      )..orderBy([(table) => OrderingTerm(expression: table.name)])).get();
      final routines = await DriftRoutineRepository(_db).loadAll();
      final tombstones = await loadPendingTombstones(_db);

      return BackupDocument(
        schemaVersion: _db.schemaVersion,
        appVersion: appVersion,
        exportedAt: _now().toUtc(),
        data: {
          'postIts': [for (final row in postIts) _postItToJson(row)],
          'notes': [for (final row in notes) _noteToJson(row)],
          'noteLines': [for (final row in noteLines) _noteLineToJson(row)],
          'history': [for (final row in history) _historyToJson(row)],
          'tags': [for (final row in tags) _tagToJson(row)],
          'routines': [for (final routine in routines) _routineToJson(routine)],
          'routineExecutions': [
            for (final row
                in await (_db.select(_db.routineExecutions)..orderBy([
                      (table) => OrderingTerm(expression: table.executedAt),
                    ]))
                    .get())
              {
                'id': row.id,
                'routineId': row.routineId,
                'routineName': row.routineName,
                'targetTitle': row.targetTitle,
                'itemId': row.itemId,
                'intervalId': row.intervalId,
                'reminderId': row.reminderId,
                'date': row.date.toIso8601String(),
                'executedAt': _iso(row.executedAt),
                'origin': row.origin.name,
                'dedupeKey': row.dedupeKey,
              },
          ],
          'settings': [
            for (final row in settings) {'key': row.key, 'value': row.value},
          ],
          'pendingTombstones': [
            for (final row in tombstones) _tombstoneToJson(row),
          ],
        },
      );
    });
  }

  Future<String> exportToJson() async => (await buildExport()).toJsonString();

  /// Cria um snapshot do estado atual e depois substitui tudo pelo backup.
  Future<BackupImportResult> importJson(String raw) async {
    final document = BackupDocument.parse(raw);

    // Garante um snapshot válido antes de qualquer escrita destrutiva.
    final snapshot = await _createSnapshot();
    late List<SyncOutboxRow> mergedTombstones;

    try {
      await _db.transaction(() async {
        final localTombstones = await loadPendingTombstones(_db);
        final routineStates = await (_db.select(
          _db.syncRowStates,
        )..where((table) => table.entity.equals(syncEntityRoutine))).get();
        mergedTombstones = _mergeTombstones(
          localTombstones,
          document.pendingTombstones,
        );

        await _db.delete(_db.postItHistoryEntries).go();
        await _db.delete(_db.postIts).go();
        await _db.delete(_db.noteLines).go();
        await _db.delete(_db.notes).go();
        await _db.delete(_db.tags).go();
        await _db.delete(_db.routineIntervalCompletions).go();
        await _db.delete(_db.routineIntervals).go();
        await _db.delete(_db.routineSections).go();
        await _db.delete(_db.routineCompletions).go();
        await _db.delete(_db.routineItems).go();
        await _db.delete(_db.routineReminders).go();
        await _db.delete(_db.routineExecutions).go();
        await _db.delete(_db.routines).go();
        await _db.customStatement(
          "DELETE FROM app_settings WHERE key NOT LIKE 'planner.sync.%'",
        );
        // A importação substitui o estado local: a fila e o cursor antigos
        // deixam de representar os dados e são descartados. Configuração de
        // servidor e deviceId permanecem.
        await _db.delete(_db.syncOutbox).go();
        await _db.delete(_db.syncRowStates).go();
        await _db.delete(_db.syncBases).go();
        await _db.customStatement(
          "DELETE FROM sync_states WHERE key IN ('cursor', 'last_sync_at', 'last_error')",
        );

        final notes = [
          for (final entry in _rows(document.data, 'notes'))
            NoteRow(
              id: _string(entry, 'id'),
              title: _string(entry, 'title'),
              type: _noteType(_string(entry, 'type')),
              markdown: _nullableString(entry, 'markdown'),
              createdAt: _timestamp(entry, 'createdAt'),
              updatedAt: _timestamp(entry, 'updatedAt'),
              deletedAt: _nullableTimestamp(entry, 'deletedAt'),
            ),
        ];
        final noteIds = {for (final note in notes) note.id};

        final noteLines = [
          for (final entry in _rows(document.data, 'noteLines'))
            NoteLineRow(
              id: _string(entry, 'id'),
              noteId: _stringIn(entry, 'noteId', noteIds),
              position: _int(entry, 'position'),
              content: _string(entry, 'content'),
              isChecked: _bool(entry, 'isChecked'),
            ),
        ];

        final postIts = [
          for (final entry in _rows(document.data, 'postIts'))
            PostItRow(
              id: _string(entry, 'id'),
              title: _string(entry, 'title'),
              type: _postItType(_string(entry, 'type')),
              status: _postItStatus(_string(entry, 'status')),
              isHighlight: _bool(entry, 'isHighlight'),
              details: _nullableString(entry, 'details'),
              noteId: _nullableStringIn(entry, 'noteId', noteIds),
              noteExcerpt: _nullableString(entry, 'noteExcerpt'),
              sourceNoteId: _nullableString(entry, 'sourceNoteId'),
              startDate: _nullableDate(entry, 'startDate'),
              endDate: _nullableDate(entry, 'endDate'),
              recurrence: _eventRecurrence(
                _nullableString(entry, 'recurrence'),
              ),
              recurrenceInterval: _optionalInt(entry, 'recurrenceInterval', 1),
              recurrenceEndDate: _nullableDate(entry, 'recurrenceEndDate'),
              seriesId: _nullableString(entry, 'seriesId'),
              occurrenceStatuses: _occurrenceStatuses(
                entry['occurrenceStatuses'],
              ),
              timeMinutes: _nullableInt(entry, 'timeMinutes'),
              reminderMinutes: _nullableInt(entry, 'reminderMinutes'),
              tagIds: _stringList(entry['tagIds']),
              sortOrder: _int(entry, 'sortOrder'),
              lastRolloverAt: _nullableTimestamp(entry, 'lastRolloverAt'),
              createdAt: _timestamp(entry, 'createdAt'),
              updatedAt: _timestamp(entry, 'updatedAt'),
              deletedAt: _nullableTimestamp(entry, 'deletedAt'),
            ),
        ];
        final postItIds = {for (final postIt in postIts) postIt.id};

        final history = [
          for (final entry in _rows(document.data, 'history'))
            PostItHistoryRow(
              id: _string(entry, 'id'),
              postItId: _stringIn(entry, 'postItId', postItIds),
              action: _historyAction(_string(entry, 'action')),
              fromValue: _nullableString(entry, 'fromValue'),
              toValue: _nullableString(entry, 'toValue'),
              createdAt: _timestamp(entry, 'createdAt'),
            ),
        ];

        final tags = [
          for (final entry in _rowsOrEmpty(document.data, 'tags'))
            TagRow(
              id: _string(entry, 'id'),
              name: _string(entry, 'name'),
              tone: _tagTone(_string(entry, 'tone')),
              createdAt: _timestamp(entry, 'createdAt'),
              updatedAt: _timestamp(entry, 'updatedAt'),
              deletedAt: _nullableTimestamp(entry, 'deletedAt'),
            ),
        ];

        final settings = [
          for (final entry in _rows(document.data, 'settings'))
            if (!_string(entry, 'key').startsWith('planner.sync.'))
              AppSetting(
                key: _string(entry, 'key'),
                value: _string(entry, 'value'),
              ),
        ];

        await _db.batch((batch) {
          batch.insertAll(_db.notes, notes);
          batch.insertAll(_db.noteLines, noteLines);
          batch.insertAll(_db.postIts, postIts);
          batch.insertAll(_db.postItHistoryEntries, history);
          batch.insertAll(_db.tags, tags);
          batch.insertAll(_db.appSettings, settings);
        });

        for (final entry in _rowsOrEmpty(document.data, 'routines')) {
          final routineId = _string(entry, 'id');
          final routineCreatedAt = _timestamp(entry, 'createdAt');
          final routineUpdatedAt = _timestamp(entry, 'updatedAt');
          await _db
              .into(_db.routines)
              .insert(
                RoutinesCompanion.insert(
                  id: routineId,
                  name: _string(entry, 'name'),
                  details: Value(_nullableString(entry, 'details')),
                  mode: Value(_routineMode(_string(entry, 'mode'))),
                  weekdays: Value(
                    routineWeekdayMask(_weekdays(entry['weekdays'])),
                  ),
                  createdAt: routineCreatedAt,
                  updatedAt: routineUpdatedAt,
                ),
              );

          for (final itemEntry in _rowsOrEmpty(entry, 'items')) {
            final itemId = _string(itemEntry, 'id');
            await _db
                .into(_db.routineItems)
                .insert(
                  RoutineItemsCompanion.insert(
                    id: itemId,
                    routineId: routineId,
                    title: _string(itemEntry, 'title'),
                    details: Value(_nullableString(itemEntry, 'details')),
                    position: _int(itemEntry, 'position'),
                    createdAt: routineCreatedAt,
                    updatedAt: routineUpdatedAt,
                  ),
                );
            for (final date in _dateList(itemEntry['completedDates'])) {
              await _db
                  .into(_db.routineCompletions)
                  .insert(
                    RoutineCompletionsCompanion.insert(
                      routineItemId: itemId,
                      date: date,
                      completedAt: routineUpdatedAt,
                    ),
                  );
            }
          }

          for (final sectionEntry in _rowsOrEmpty(entry, 'sections')) {
            final sectionId = _string(sectionEntry, 'id');
            await _db
                .into(_db.routineSections)
                .insert(
                  RoutineSectionsCompanion.insert(
                    id: sectionId,
                    routineId: routineId,
                    title: _string(sectionEntry, 'title'),
                    position: _int(sectionEntry, 'position'),
                    startMinutes: Value(
                      _nullableInt(sectionEntry, 'startMinutes'),
                    ),
                    endMinutes: Value(_nullableInt(sectionEntry, 'endMinutes')),
                    createdAt: routineCreatedAt,
                    updatedAt: routineUpdatedAt,
                  ),
                );
            for (final intervalEntry in _rowsOrEmpty(
              sectionEntry,
              'intervals',
            )) {
              final intervalId = _string(intervalEntry, 'id');
              await _db
                  .into(_db.routineIntervals)
                  .insert(
                    RoutineIntervalsCompanion.insert(
                      id: intervalId,
                      sectionId: sectionId,
                      startMinutes: _int(intervalEntry, 'startMinutes'),
                      endMinutes: _int(intervalEntry, 'endMinutes'),
                      position: _int(intervalEntry, 'position'),
                      taskTitle: Value(_nullableString(intervalEntry, 'title')),
                      taskDetails: Value(
                        _nullableString(intervalEntry, 'details'),
                      ),
                      createdAt: routineCreatedAt,
                      updatedAt: routineUpdatedAt,
                    ),
                  );
              for (final date in _dateList(intervalEntry['completedDates'])) {
                await _db
                    .into(_db.routineIntervalCompletions)
                    .insert(
                      RoutineIntervalCompletionsCompanion.insert(
                        intervalId: intervalId,
                        date: date,
                        completedAt: routineUpdatedAt,
                      ),
                    );
              }
            }
          }

          for (final reminderEntry in _rowsOrEmpty(entry, 'reminders')) {
            await _db
                .into(_db.routineReminders)
                .insert(
                  RoutineRemindersCompanion.insert(
                    id: _string(reminderEntry, 'id'),
                    routineId: routineId,
                    itemId: Value(_nullableString(reminderEntry, 'itemId')),
                    intervalId: Value(
                      _nullableString(reminderEntry, 'intervalId'),
                    ),
                    mode: _routineReminderMode(_string(reminderEntry, 'mode')),
                    timesPerDay: Value(_int(reminderEntry, 'timesPerDay')),
                    startMinutes: Value(_int(reminderEntry, 'startMinutes')),
                    endMinutes: Value(_int(reminderEntry, 'endMinutes')),
                    times: Value(_intList(reminderEntry['times'])),
                    weekdays: Value(
                      routineWeekdayMask(_weekdays(reminderEntry['weekdays'])),
                    ),
                    enabled: Value(reminderEntry['enabled'] != false),
                    paused: Value(reminderEntry['paused'] == true),
                    createdAt: routineCreatedAt,
                    updatedAt: routineUpdatedAt,
                  ),
                );
          }
        }

        for (final entry in _rowsOrEmpty(document.data, 'routineExecutions')) {
          await _db
              .into(_db.routineExecutions)
              .insertOnConflictUpdate(
                RoutineExecutionsCompanion.insert(
                  id: _string(entry, 'id'),
                  routineId: _string(entry, 'routineId'),
                  routineName: Value(_nullableString(entry, 'routineName')),
                  targetTitle: Value(_nullableString(entry, 'targetTitle')),
                  itemId: Value(_nullableString(entry, 'itemId')),
                  intervalId: Value(_nullableString(entry, 'intervalId')),
                  reminderId: Value(_nullableString(entry, 'reminderId')),
                  date: _nullableDate(entry, 'date')!,
                  executedAt: _timestamp(entry, 'executedAt'),
                  origin: _routineExecutionOrigin(_string(entry, 'origin')),
                  dedupeKey: _string(entry, 'dedupeKey'),
                ),
              );
        }

        // Uma importação não pode apagar exclusões ainda não confirmadas.
        // Reaplica os tombstones sobre o estado restaurado e os mantém na
        // outbox com o mesmo changeId/baseRev/timestamp.
        for (final tombstone in mergedTombstones) {
          await applyLocalTombstone(_db, tombstone);
          await restoreOutboxTombstone(_db, tombstone);
        }

        // Mantém a revisão de rotinas já sincronizadas. Sem isso, a próxima
        // sincronização trataria uma rotina restaurada como nova e poderia
        // recriá-la no servidor ou gerar uma cópia de conflito.
        for (final state in routineStates) {
          final routine =
              await (_db.select(_db.routines)
                    ..where((table) => table.id.equals(state.entityId)))
                  .getSingleOrNull();
          if (routine == null) continue;
          await _db
              .into(_db.syncRowStates)
              .insertOnConflictUpdate(
                SyncRowStatesCompanion.insert(
                  entity: state.entity,
                  entityId: state.entityId,
                  serverRev: state.serverRev,
                  lastSyncedAt: state.lastSyncedAt,
                ),
              );
        }
      });
    } on BackupException {
      rethrow;
    } on Object catch (error) {
      throw BackupException(BackupErrorCode.ioError, error.toString());
    }

    return BackupImportResult(
      counts: document.counts,
      snapshot: snapshot,
      preservedTombstones: mergedTombstones.length,
      importedTombstones: _distinctTombstoneKeys(document.pendingTombstones)
          .length,
    );
  }

  Future<List<BackupSnapshot>> listSnapshots() async {
    final directory = await backupDirectory();
    if (!directory.existsSync()) return const [];
    final entries = <BackupSnapshot>[];
    for (final entity in directory.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(_snapshotPrefix) || !name.endsWith('.s2p.json')) {
        continue;
      }
      final stat = entity.statSync();
      entries.add(
        BackupSnapshot(
          path: entity.path,
          createdAt: stat.modified,
          sizeBytes: stat.size,
        ),
      );
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  Future<BackupImportResult> restoreSnapshot(BackupSnapshot snapshot) async {
    final raw = File(snapshot.path).readAsStringSync();
    return importJson(raw);
  }

  Future<BackupSnapshot> _createSnapshot() async {
    final raw = await exportToJson();
    final directory = await backupDirectory();
    directory.createSync(recursive: true);
    final now = _now().toUtc();
    final stamp =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}-'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '$_snapshotPrefix$stamp.s2p.json',
    );
    file.writeAsStringSync(raw, flush: true);

    // Verifica o arquivo recém-escrito antes de permitir a substituição.
    try {
      final written = BackupDocument.parse(file.readAsStringSync());
      if (written.counts != BackupDocument.parse(raw).counts) {
        throw const BackupException(
          BackupErrorCode.ioError,
          'snapshot não confere com o estado atual',
        );
      }
    } on BackupException {
      _deleteQuietly(file);
      rethrow;
    }

    await _pruneSnapshots(directory, keepPath: file.path);
    return BackupSnapshot(
      path: file.path,
      createdAt: now,
      sizeBytes: file.lengthSync(),
    );
  }

  Future<void> _pruneSnapshots(
    Directory directory, {
    required String keepPath,
  }) async {
    final files = <File>[];
    for (final entity in directory.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.startsWith(_snapshotPrefix) && name.endsWith('.s2p.json')) {
        files.add(entity);
      }
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    while (files.length > _snapshotRetention) {
      final candidate = files.first;
      if (candidate.path == keepPath) return;
      files.removeAt(0);
      _deleteQuietly(candidate);
    }
  }

  static void _deleteQuietly(File file) {
    try {
      file.deleteSync();
    } on FileSystemException {
      // Snapshot antigo já removido ou inacessível.
    }
  }

  List<SyncOutboxRow> _mergeTombstones(
    List<SyncOutboxRow> local,
    List<BackupPendingTombstone> incoming,
  ) {
    final merged = <String, SyncOutboxRow>{
      for (final row in local) _tombstoneKey(row.entity, row.entityId): row,
    };
    for (final entry in incoming) {
      final candidate = SyncOutboxRow(
        entity: entry.entity,
        entityId: entry.entityId,
        payload: canonicalJsonEncode(entry.payload),
        baseRev: entry.baseRev,
        changeId: entry.changeId,
        updatedAt: entry.updatedAt.toUtc().millisecondsSinceEpoch,
        attempts: entry.attempts,
        lastError: entry.lastError,
      );
      final key = _tombstoneKey(candidate.entity, candidate.entityId);
      final current = merged[key];
      merged[key] = current == null
          ? candidate
          : _preferTombstone(current, candidate);
    }
    return merged.values.toList()..sort((a, b) {
      final byEntity = a.entity.compareTo(b.entity);
      if (byEntity != 0) return byEntity;
      return a.entityId.compareTo(b.entityId);
    });
  }

  SyncOutboxRow _preferTombstone(SyncOutboxRow a, SyncOutboxRow b) {
    final sameChange = a.changeId == b.changeId;
    if (sameChange && a.payload != b.payload) {
      throw BackupException(
        BackupErrorCode.invalidData,
        'changeId ${a.changeId} com payloads divergentes',
      );
    }
    if (a.baseRev != b.baseRev) {
      return a.baseRev > b.baseRev ? a : b;
    }
    if (a.updatedAt != b.updatedAt) {
      return a.updatedAt > b.updatedAt ? a : b;
    }
    if (a.payload == b.payload) {
      // Mesmo estado terminal; preserva a identidade local e os metadados
      // mais completos.
      return SyncOutboxRow(
        entity: a.entity,
        entityId: a.entityId,
        payload: a.payload,
        baseRev: a.baseRev,
        changeId: a.changeId,
        updatedAt: a.updatedAt,
        attempts: a.attempts > b.attempts ? a.attempts : b.attempts,
        lastError: a.lastError ?? b.lastError,
      );
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'tombstones conflitantes para ${a.entity}/${a.entityId}',
    );
  }

  Set<String> _distinctTombstoneKeys(List<BackupPendingTombstone> entries) => {
    for (final entry in entries) _tombstoneKey(entry.entity, entry.entityId),
  };

  static String _tombstoneKey(String entity, String entityId) =>
      '$entity\u0000$entityId';

  Map<String, Object?> _tombstoneToJson(SyncOutboxRow row) {
    final decoded = jsonDecode(row.payload);
    return {
      'entity': row.entity,
      'entityId': row.entityId,
      'payload': decoded is Map<String, Object?>
          ? decoded
          : Map<String, Object?>.from(decoded as Map),
      'baseRev': row.baseRev,
      'changeId': row.changeId,
      'updatedAt': _iso(row.updatedAt),
      'attempts': row.attempts,
      'lastError': row.lastError,
    };
  }

  Map<String, Object?> _postItToJson(PostItRow row) => {
    'id': row.id,
    'title': row.title,
    'type': row.type.name,
    'status': row.status.name,
    'isHighlight': row.isHighlight,
    'details': row.details,
    'noteId': row.noteId,
    'noteExcerpt': row.noteExcerpt,
    'sourceNoteId': row.sourceNoteId,
    'startDate': row.startDate?.toIso8601String(),
    'endDate': row.endDate?.toIso8601String(),
    'recurrence': row.recurrence.name,
    'recurrenceInterval': row.recurrenceInterval,
    'recurrenceEndDate': row.recurrenceEndDate?.toIso8601String(),
    'seriesId': row.seriesId,
    'occurrenceStatuses': {
      for (final entry in row.occurrenceStatuses.entries)
        entry.key.toIso8601String(): entry.value.name,
    },
    'timeMinutes': row.timeMinutes,
    'reminderMinutes': row.reminderMinutes,
    'tagIds': row.tagIds,
    'sortOrder': row.sortOrder,
    'lastRolloverAt': _isoOrNull(row.lastRolloverAt),
    'createdAt': _iso(row.createdAt),
    'updatedAt': _iso(row.updatedAt),
    'deletedAt': _isoOrNull(row.deletedAt),
  };

  Map<String, Object?> _noteToJson(NoteRow row) => {
    'id': row.id,
    'title': row.title,
    'type': row.type.name,
    'markdown': row.markdown,
    'createdAt': _iso(row.createdAt),
    'updatedAt': _iso(row.updatedAt),
    'deletedAt': _isoOrNull(row.deletedAt),
  };

  Map<String, Object?> _noteLineToJson(NoteLineRow row) => {
    'id': row.id,
    'noteId': row.noteId,
    'position': row.position,
    'content': row.content,
    'isChecked': row.isChecked,
  };

  Map<String, Object?> _historyToJson(PostItHistoryRow row) => {
    'id': row.id,
    'postItId': row.postItId,
    'action': row.action.name,
    'fromValue': row.fromValue,
    'toValue': row.toValue,
    'createdAt': _iso(row.createdAt),
  };

  Map<String, Object?> _tagToJson(TagRow row) => {
    'id': row.id,
    'name': row.name,
    'tone': row.tone.name,
    'createdAt': _iso(row.createdAt),
    'updatedAt': _iso(row.updatedAt),
    'deletedAt': _isoOrNull(row.deletedAt),
  };

  Map<String, Object?> _routineToJson(Routine routine) => {
    'id': routine.id,
    'name': routine.name,
    'details': routine.details,
    'mode': routine.mode.name,
    'weekdays': routine.weekdays.toList()..sort(),
    'items': [
      for (final item in routine.items)
        {
          'id': item.id,
          'title': item.title,
          'details': item.details,
          'position': item.position,
          'completedDates': [
            for (final date in item.completedDates.toList()..sort())
              date.toIso8601String(),
          ],
        },
    ],
    'sections': [
      for (final section in routine.sections)
        {
          'id': section.id,
          'title': section.title,
          'position': section.position,
          'startMinutes': section.startMinutes,
          'endMinutes': section.endMinutes,
          'intervals': [
            for (final interval in section.intervals)
              {
                'id': interval.id,
                'startMinutes': interval.startMinutes,
                'endMinutes': interval.endMinutes,
                'position': interval.position,
                'title': interval.title,
                'details': interval.details,
                'completedDates': [
                  for (final date in interval.completedDates.toList()..sort())
                    date.toIso8601String(),
                ],
              },
          ],
        },
    ],
    'reminders': [
      for (final reminder in routine.reminders)
        {
          'id': reminder.id,
          'itemId': reminder.itemId,
          'intervalId': reminder.intervalId,
          'mode': reminder.mode.name,
          'timesPerDay': reminder.timesPerDay,
          'startMinutes': reminder.startMinutes,
          'endMinutes': reminder.endMinutes,
          'times': reminder.times,
          'weekdays': reminder.weekdays.toList()..sort(),
          'enabled': reminder.enabled,
          'paused': reminder.paused,
        },
    ],
    'createdAt': _iso(dateTimeToStorage(routine.createdAt)),
    'updatedAt': _iso(dateTimeToStorage(routine.updatedAt)),
  };

  static String _iso(int milliseconds) => DateTime.fromMillisecondsSinceEpoch(
    milliseconds,
    isUtc: true,
  ).toIso8601String();

  static String? _isoOrNull(int? milliseconds) =>
      milliseconds == null ? null : _iso(milliseconds);

  static List<Map<String, Object?>> _rows(
    Map<String, Object?> data,
    String key,
  ) {
    final value = data[key];
    if (value is! List) {
      throw BackupException(BackupErrorCode.invalidData, 'data.$key ausente');
    }
    final rows = <Map<String, Object?>>[];
    for (final entry in value) {
      if (entry is! Map<String, Object?>) {
        throw BackupException(
          BackupErrorCode.invalidData,
          'data.$key contém item inválido',
        );
      }
      rows.add(entry);
    }
    return rows;
  }

  static List<Map<String, Object?>> _rowsOrEmpty(
    Map<String, Object?> data,
    String key,
  ) {
    if (data[key] == null) return const [];
    return _rows(data, key);
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is String && item.isNotEmpty) item,
    ];
  }

  static Map<DateOnly, PostItStatus> _occurrenceStatuses(Object? value) {
    if (value is! Map) return const {};
    final result = <DateOnly, PostItStatus>{};
    for (final entry in value.entries) {
      if (entry.key is! String || entry.value is! String) continue;
      try {
        final status = PostItStatus.values.firstWhere(
          (candidate) => candidate.name == entry.value,
        );
        if (status != PostItStatus.active) {
          result[DateOnly.parse(entry.key as String)] = status;
        }
      } on Object {
        // Entrada inválida não invalida o restante do backup.
      }
    }
    return result;
  }

  static int? _nullableInt(Map<String, Object?> row, String key) {
    final value = row[key];
    return value is int ? value : null;
  }

  static String _string(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is String && value.isNotEmpty) return value;
    throw BackupException(BackupErrorCode.invalidData, '$key inválido');
  }

  static String? _nullableString(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is String) return value;
    throw BackupException(BackupErrorCode.invalidData, '$key inválido');
  }

  static String _stringIn(
    Map<String, Object?> row,
    String key,
    Set<String> allowed,
  ) {
    final value = _string(row, key);
    if (!allowed.contains(value)) {
      throw BackupException(
        BackupErrorCode.invalidData,
        '$key referencia registro ausente',
      );
    }
    return value;
  }

  static String? _nullableStringIn(
    Map<String, Object?> row,
    String key,
    Set<String> allowed,
  ) {
    final value = _nullableString(row, key);
    if (value == null) return null;
    if (!allowed.contains(value)) {
      throw BackupException(
        BackupErrorCode.invalidData,
        '$key referencia registro ausente',
      );
    }
    return value;
  }

  static int _int(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is int) return value;
    throw BackupException(BackupErrorCode.invalidData, '$key inválido');
  }

  static bool _bool(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is bool) return value;
    throw BackupException(BackupErrorCode.invalidData, '$key inválido');
  }

  static int _timestamp(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is! String) {
      throw BackupException(BackupErrorCode.invalidData, '$key inválido');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw BackupException(BackupErrorCode.invalidData, '$key inválido');
    }
    return parsed.toUtc().millisecondsSinceEpoch;
  }

  static int? _nullableTimestamp(Map<String, Object?> row, String key) =>
      row[key] == null ? null : _timestamp(row, key);

  static DateOnly? _nullableDate(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is! String) {
      throw BackupException(BackupErrorCode.invalidData, '$key inválido');
    }
    try {
      return DateOnly.parse(value);
    } on FormatException {
      throw BackupException(BackupErrorCode.invalidData, '$key inválido');
    }
  }

  static NoteType _noteType(String name) {
    for (final value in NoteType.values) {
      if (value.name == name) return value;
    }
    throw BackupException(BackupErrorCode.invalidData, 'tipo de nota $name');
  }

  static PostItType _postItType(String name) {
    for (final value in PostItType.values) {
      if (value.name == name) return value;
    }
    throw BackupException(BackupErrorCode.invalidData, 'tipo de post-it $name');
  }

  static PostItStatus _postItStatus(String name) {
    for (final value in PostItStatus.values) {
      if (value.name == name) return value;
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'estado de post-it $name',
    );
  }

  static EventRecurrence _eventRecurrence(String? name) {
    if (name == null) return EventRecurrence.none;
    for (final value in EventRecurrence.values) {
      if (value.name == name) return value;
    }
    return EventRecurrence.none;
  }

  static TagTone _tagTone(String name) {
    if (name == 'tertiarySoft') return TagTone.tertiary;
    for (final value in TagTone.values) {
      if (value.name == name) return value;
    }
    return TagTone.primary;
  }

  static int _optionalInt(Map<String, Object?> row, String key, int fallback) {
    final value = row[key];
    return value is int ? value : fallback;
  }

  static PostItHistoryAction _historyAction(String name) {
    for (final value in PostItHistoryAction.values) {
      if (value.name == name) return value;
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'ação de histórico $name',
    );
  }

  static RoutineMode _routineMode(String name) {
    for (final value in RoutineMode.values) {
      if (value.name == name) return value;
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'formato de rotina $name',
    );
  }

  static Set<int> _weekdays(Object? value) {
    if (value is! List) return const {};
    final days = <int>{};
    for (final day in value) {
      if (day is int && day >= 1 && day <= 7) days.add(day);
    }
    return days;
  }

  static List<int> _intList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is int && item >= 0 && item < 24 * 60) item,
    ];
  }

  static RoutineReminderMode _routineReminderMode(String name) {
    for (final value in RoutineReminderMode.values) {
      if (value.name == name) return value;
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'modalidade de lembrete $name',
    );
  }

  static RoutineExecutionOrigin _routineExecutionOrigin(String name) {
    for (final value in RoutineExecutionOrigin.values) {
      if (value.name == name) return value;
    }
    throw BackupException(
      BackupErrorCode.invalidData,
      'origem de execução $name',
    );
  }

  static List<DateOnly> _dateList(Object? value) {
    if (value is! List) return const [];
    final dates = <DateOnly>[];
    for (final entry in value) {
      if (entry is! String) {
        throw const BackupException(
          BackupErrorCode.invalidData,
          'data de conclusão inválida',
        );
      }
      try {
        dates.add(DateOnly.parse(entry));
      } on FormatException {
        throw const BackupException(
          BackupErrorCode.invalidData,
          'data de conclusão inválida',
        );
      }
    }
    return dates;
  }
}

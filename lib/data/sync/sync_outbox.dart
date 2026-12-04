import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/canonical_json.dart';
import '../../core/date_only.dart';
import '../../data/db/app_database.dart';
import '../../data/db/converters.dart';
import '../mappers/mappers.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/post_it_history.dart';
import '../../domain/entities/routine.dart';
import '../../domain/entities/tag.dart';
import 'sync_payload.dart';

/// Grava a outbox na mesma transação das alterações locais.
///
/// Cada alteração coalesce por `(entity, entityId)`; o payload é o estado
/// completo, então o servidor sempre recebe a versão mais recente.
final class SyncOutboxRecorder {
  SyncOutboxRecorder(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Future<void> recordPostIt(PostIt postIt) => _record(
    syncEntityPostIt,
    postIt.id,
    postItPayload(postIt),
    postIt.updatedAt,
  );

  Future<void> recordPostIts(Iterable<PostIt> postIts) async {
    for (final postIt in postIts) {
      await recordPostIt(postIt);
    }
  }

  Future<void> recordNote(Note note) =>
      _record(syncEntityNote, note.id, notePayload(note), note.updatedAt);

  Future<void> recordHistory(PostItHistoryEntry entry) => _record(
    syncEntityHistory,
    entry.id,
    historyPayload(entry),
    entry.createdAt,
  );

  Future<void> recordHistoryEntries(
    Iterable<PostItHistoryEntry> entries,
  ) async {
    for (final entry in entries) {
      await recordHistory(entry);
    }
  }

  Future<void> recordTag(Tag tag) =>
      _record(syncEntityTag, tag.id, tagPayload(tag), tag.updatedAt);

  Future<void> recordRoutine(Routine routine, {DateTime? deletedAt}) => _record(
    syncEntityRoutine,
    routine.id,
    routinePayload(routine, deletedAt: deletedAt),
    deletedAt ?? routine.updatedAt,
  );

  Future<void> recordRoutineExecution(
    RoutineExecution execution, {
    DateTime? at,
  }) => _record(
    syncEntityRoutineExecution,
    execution.id,
    routineExecutionPayload(execution),
    at ?? execution.executedAt,
  );

  /// Tombstone local de uma execução removida.
  ///
  /// A linha da outbox é preservada até o ack do servidor; o payload mantém os
  /// campos necessários para a exclusão idempotente e para impedir recriação.
  Future<void> recordRoutineExecutionDeletion(
    RoutineExecution execution, {
    required DateTime deletedAt,
  }) => _record(
    syncEntityRoutineExecution,
    execution.id,
    routineExecutionPayload(execution, deletedAt: deletedAt),
    deletedAt,
  );

  /// Enfileira rotinas locais que ainda não têm outbox nem estado de sync.
  ///
  /// Instalações anteriores à 0.6.0 criavam rotinas sem gravar outbox. Sem este
  /// passo, uma rotina antiga nunca seria enviada até ser editada.
  Future<int> queueUnsyncedRoutines() async {
    final rows = await _db.select(_db.routines).get();
    if (rows.isEmpty) return 0;

    final queued = {
      for (final row in await (_db.select(
        _db.syncOutbox,
      )..where((table) => table.entity.equals(syncEntityRoutine))).get())
        row.entityId,
    };
    final synced = {
      for (final row in await (_db.select(
        _db.syncRowStates,
      )..where((table) => table.entity.equals(syncEntityRoutine))).get())
        row.entityId,
    };
    final itemRows = await (_db.select(
      _db.routineItems,
    )..orderBy([(table) => OrderingTerm(expression: table.position)])).get();
    final completionRows = await _db.select(_db.routineCompletions).get();

    final itemsByRoutine = <String, List<RoutineItemRow>>{};
    for (final row in itemRows) {
      itemsByRoutine.putIfAbsent(row.routineId, () => []).add(row);
    }
    final completionsByItem = <String, Set<DateOnly>>{};
    for (final row in completionRows) {
      completionsByItem.putIfAbsent(row.routineItemId, () => {}).add(row.date);
    }

    var count = 0;
    for (final row in rows) {
      if (queued.contains(row.id) || synced.contains(row.id)) continue;
      await recordRoutine(
        routineFromRows(
          row,
          itemsByRoutine[row.id] ?? const [],
          completionsByItem,
        ),
      );
      count++;
    }
    return count;
  }

  Future<void> _record(
    String entity,
    String entityId,
    Map<String, Object?> payload,
    DateTime at,
  ) async {
    final existing =
        await (_db.select(_db.syncOutbox)..where(
              (table) =>
                  table.entity.equals(entity) & table.entityId.equals(entityId),
            ))
            .getSingleOrNull();

    var baseRev = existing?.baseRev;
    if (baseRev == null) {
      final state =
          await (_db.select(_db.syncRowStates)..where(
                (table) =>
                    table.entity.equals(entity) &
                    table.entityId.equals(entityId),
              ))
              .getSingleOrNull();
      baseRev = state?.serverRev ?? 0;
    }

    await _db
        .into(_db.syncOutbox)
        .insertOnConflictUpdate(
          SyncOutboxCompanion.insert(
            entity: entity,
            entityId: entityId,
            payload: canonicalJsonEncode(payload),
            changeId: _uuid.v4(),
            updatedAt: dateTimeToStorage(at),
            baseRev: Value(baseRev),
            attempts: const Value(0),
            lastError: const Value(null),
          ),
        );
  }
}

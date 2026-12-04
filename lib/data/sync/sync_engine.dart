// ignore_for_file: prefer_initializing_formals

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/canonical_json.dart';
import '../db/app_database.dart';
import '../db/converters.dart';
import '../sync/sync_apply.dart';
import '../sync/sync_dataset.dart';
import '../sync/sync_models.dart';
import '../sync/pending_tombstones.dart';
import '../sync/sync_outbox.dart';
import '../sync/sync_payload.dart';
import '../sync/sync_state_store.dart';
import '../sync/sync_transport.dart';
import '../sync/routine_merge.dart';

/// Executa push/pull, resolve conflitos e mantém cursor/outbox consistentes.
final class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required SyncTransport transport,
    required SyncStateStore state,
    SyncApplyService? apply,
    SyncOutboxRecorder? outbox,
    Uuid? uuid,
    DateTime Function()? now,
    this.batchSize = 200,
    this.supportsRoutines = true,
    this.supportsRoutineExecutions = true,
  }) : _db = database,
       _transport = transport,
       _state = state,
       _apply = apply ?? SyncApplyService(database),
       _outbox = outbox ?? SyncOutboxRecorder(database),
       _uuid = uuid ?? const Uuid(),
       _now = now ?? DateTime.now;

  final AppDatabase _db;
  final SyncTransport _transport;
  final SyncStateStore _state;
  final SyncApplyService _apply;
  final SyncOutboxRecorder _outbox;
  final Uuid _uuid;
  final DateTime Function() _now;
  final int batchSize;

  /// Servidores anteriores à 0.2.2 recusam a entidade `routine`. Nesse caso as
  /// rotinas ficam na outbox local e o restante do sync continua funcionando.
  final bool supportsRoutines;

  /// Servidores anteriores à 0.2.3 não conhecem `routineExecution`; nesse caso
  /// as execuções ficam retidas na outbox sem invalidar o sync inteiro.
  final bool supportsRoutineExecutions;

  /// Executa rodadas até esvaziar as mudanças suportadas da outbox.
  ///
  /// O lote máximo é [batchSize]; uma exclusão de 450 execuções, por exemplo,
  /// exige várias requisições. O laço para quando não há mais mudanças
  /// suportadas ou quando três rodadas consecutivas não fazem progresso.
  Future<SyncReport> run() async {
    final deviceId = await _state.ensureDeviceId();
    try {
      await _outbox.queueUnsyncedRoutines();
      var pushed = 0;
      var pulled = 0;
      var conflicts = 0;
      var copies = 0;
      var cursor = await _state.cursor();
      var stalled = 0;
      var firstRound = true;

      while (true) {
        final pendingBefore = await _supportedPendingCount();
        if (pendingBefore == 0 && !firstRound) break;

        final round = await _runRound(deviceId, allowRetry: true);
        firstRound = false;
        pushed += round.pushed;
        pulled += round.pulled;
        conflicts += round.conflicts;
        copies += round.copies;
        cursor = round.cursor;

        final pendingAfter = await _supportedPendingCount();
        if (pendingAfter == 0) break;
        if (pendingAfter >= pendingBefore && round.pushed == 0) {
          if (!round.retryNeeded) break;
          stalled++;
          if (stalled >= 3) break;
        } else {
          stalled = 0;
        }
      }

      final finishedAt = _now().toUtc();
      await _state.setLastSyncAt(finishedAt);
      await _state.setLastError(null);
      return SyncReport(
        pushed: pushed,
        pulled: pulled,
        conflicts: conflicts,
        copies: copies,
        cursor: cursor,
        finishedAt: finishedAt,
      );
    } on Object catch (error) {
      await _state.setLastError(error.toString());
      rethrow;
    }
  }

  Future<int> _supportedPendingCount() async {
    final rows = await _db.select(_db.syncOutbox).get();
    return rows.where((row) {
      if (!supportsRoutines && row.entity == syncEntityRoutine) return false;
      if (!supportsRoutineExecutions &&
          row.entity == syncEntityRoutineExecution) {
        return false;
      }
      return true;
    }).length;
  }

  /// Envia o conjunto local completo e remove do servidor o que não existe
  /// aqui. Usado quando o usuário escolhe “manter local”.
  Future<SyncReport> replaceWithLocal() async {
    final deviceId = await _state.ensureDeviceId();
    final dataset = await SyncDatasetService(_db).snapshot();
    final entities = [
      for (final entity in dataset)
        if (supportsRoutines || entity.entity != syncEntityRoutine)
          if (supportsRoutineExecutions ||
              entity.entity != syncEntityRoutineExecution)
            entity,
    ];
    try {
      final result = await _transport.replace(
        deviceId: deviceId,
        entities: entities,
      );
      final finishedAt = _now().toUtc();
      await _db.transaction(() async {
        await _db.delete(_db.syncOutbox).go();
        await _db.delete(_db.syncRowStates).go();
        for (final deletion in result.deletions) {
          if (deletion.entity == syncEntityRoutineExecution) {
            await _removeLocalExecution(deletion.entityId);
          }
          await _db
              .into(_db.syncRowStates)
              .insertOnConflictUpdate(
                SyncRowStatesCompanion.insert(
                  entity: deletion.entity,
                  entityId: deletion.entityId,
                  serverRev: deletion.rev,
                  lastSyncedAt: dateTimeToStorage(finishedAt),
                ),
              );
        }
        for (final entry in result.revs.entries) {
          final parts = entry.key.split('\u0000');
          if (parts.length != 2) continue;
          await _db
              .into(_db.syncRowStates)
              .insertOnConflictUpdate(
                SyncRowStatesCompanion.insert(
                  entity: parts[0],
                  entityId: parts[1],
                  serverRev: entry.value,
                  lastSyncedAt: dateTimeToStorage(finishedAt),
                ),
              );
        }
        await _state.setCursor(result.cursor);
      });
      await _state.setLastSyncAt(finishedAt);
      await _state.setLastError(null);
      return SyncReport(
        pushed: entities.length,
        pulled: 0,
        conflicts: 0,
        copies: 0,
        cursor: result.cursor,
        finishedAt: finishedAt,
      );
    } on Object catch (error) {
      await _state.setLastError(error.toString());
      rethrow;
    }
  }

  /// Substitui o conteúdo local pelo snapshot remoto. Usado quando o usuário
  /// escolhe “manter remoto”.
  Future<SyncReport> replaceWithRemote() async {
    final snapshot = await _transport.snapshot();
    try {
      await _db.transaction(() async {
        final pendingTombstones = await loadPendingTombstones(_db);
        await _db.delete(_db.syncOutbox).go();
        await _db.delete(_db.syncRowStates).go();
        await _db.delete(_db.postItHistoryEntries).go();
        await _db.delete(_db.postIts).go();
        await _db.delete(_db.noteLines).go();
        await _db.delete(_db.notes).go();
        await _db.delete(_db.tags).go();
        if (supportsRoutines) {
          await _db.delete(_db.routineCompletions).go();
          await _db.delete(_db.routineItems).go();
          await _db.delete(_db.routines).go();
        }
        if (supportsRoutineExecutions) {
          await _db.delete(_db.routineExecutions).go();
        }
        await _state.setCursor(0);

        for (final change in _sortedSnapshotEntities(snapshot.entities)) {
          switch (change.entity) {
            case syncEntityNote:
              await _apply.applyNote(change.payload, change.rev);
              break;
            case syncEntityPostIt:
              await _apply.applyPostIt(change.payload, change.rev);
              break;
            case syncEntityHistory:
              await _apply.applyHistory(change.payload, change.rev);
              break;
            case syncEntityTag:
              await _apply.applyTag(change.payload, change.rev);
              break;
            case syncEntityRoutine:
              if (supportsRoutines) {
                await _apply.applyRoutine(change.payload, change.rev);
              }
              break;
            case syncEntityRoutineExecution:
              if (supportsRoutineExecutions) {
                await _apply.applyRoutineExecution(
                  change.payload,
                  change.rev,
                  deleted: change.deleted,
                  entityId: change.entityId,
                );
              }
              break;
          }
        }

        // "Manter remoto" substitui o estado local, mas não pode anular uma
        // exclusão já confirmada localmente e ainda pendente de envio.
        for (final tombstone in pendingTombstones) {
          await applyLocalTombstone(_db, tombstone);
          await restoreOutboxTombstone(_db, tombstone);
        }
        await _state.setCursor(snapshot.cursor);
      });
      final finishedAt = _now().toUtc();
      await _state.setLastSyncAt(finishedAt);
      await _state.setLastError(null);
      return SyncReport(
        pushed: 0,
        pulled: snapshot.entities.length,
        conflicts: 0,
        copies: 0,
        cursor: snapshot.cursor,
        finishedAt: finishedAt,
      );
    } on Object catch (error) {
      await _state.setLastError(error.toString());
      rethrow;
    }
  }

  Future<_RoundResult> _runRound(
    String deviceId, {
    required bool allowRetry,
  }) async {
    final since = await _state.cursor();
    final pendingQuery = _db.select(_db.syncOutbox)
      ..orderBy([(table) => OrderingTerm(expression: table.updatedAt)]);
    final unsupported = <String>[
      if (!supportsRoutines) syncEntityRoutine,
      if (!supportsRoutineExecutions) syncEntityRoutineExecution,
    ];
    if (unsupported.isNotEmpty) {
      pendingQuery.where((table) => table.entity.isNotIn(unsupported));
    }
    final rows = await (pendingQuery..limit(batchSize * 5)).get();
    final supportedRows = [
      for (final row in rows)
        if (supportsRoutines || row.entity != syncEntityRoutine)
          if (supportsRoutineExecutions ||
              row.entity != syncEntityRoutineExecution)
            row,
    ].take(batchSize).toList(growable: false);
    final changes = [for (final row in supportedRows) _toChange(row)];
    final pushedPayloads = {
      for (final change in changes) change.changeId: change.payload,
    };
    final pushedByEntity = {
      for (final row in supportedRows)
        '${row.entity}\u0000${row.entityId}': row,
    };

    final response = await _transport.sync(
      deviceId: deviceId,
      since: since,
      changes: changes,
      limit: batchSize,
    );

    var retryNeeded = false;
    var copies = 0;

    await _db.transaction(() async {
      final conflictKeys = {
        for (final conflict in response.conflicts)
          '${conflict.entity}\u0000${conflict.entityId}',
      };
      for (final change in _sortedByEntity(response.changes)) {
        await _applyChange(change);
        if (change.entity == syncEntityRoutine &&
            !conflictKeys.contains(
              '${change.entity}\u0000${change.entityId}',
            )) {
          await _storeBase(change.entity, change.entityId, change.payload);
        }
      }

      for (final conflict in response.conflicts) {
        final row =
            pushedByEntity['${conflict.entity}\u0000${conflict.entityId}'];
        if (row == null) continue;

        final current =
            await (_db.select(_db.syncOutbox)..where(
                  (table) =>
                      table.entity.equals(row.entity) &
                      table.entityId.equals(row.entityId),
                ))
                .getSingleOrNull();
        if (current == null || current.changeId != row.changeId) {
          // Houve edição local depois do push: preserva a versão nova e apenas
          // alinha a revisão para a próxima tentativa.
          if (current != null) {
            await _setBaseRev(current, conflict.server.rev);
          }
          continue;
        }

        if (conflict.entity == syncEntityRoutine) {
          final localPayload = _decode(row.payload);
          final localDeleted = _isDeleted(row.entity, localPayload);
          final serverDeleted = conflict.server.payload['deletedAt'] != null;
          if (!localDeleted && !serverDeleted) {
            final base = await _loadBase(conflict.entity, conflict.entityId);
            if (base != null) {
              final merged = mergeRoutinePayloads(
                base: base,
                local: localPayload,
                server: conflict.server.payload,
              );
              if (merged != null &&
                  canonicalJsonEncode(merged) ==
                      canonicalJsonEncode(conflict.server.payload)) {
                await _deleteRow(row);
                await _applyChange(conflict.server);
                await _storeBase(
                  conflict.entity,
                  conflict.entityId,
                  conflict.server.payload,
                );
                continue;
              }
              if (merged != null) {
                await _apply.applyRoutine(merged, conflict.server.rev);
                await _replaceMergedRow(row, merged, conflict.server.rev);
                if (allowRetry) retryNeeded = true;
                continue;
              }
            }
          }
          // Conflito no mesmo elemento: preserva o original e a versão local
          // como cópia, sem depender de qual relógio é mais novo.
          if (!localDeleted) {
            copies += await _copyLocal(row);
          }
          await _deleteRow(row);
          await _applyChange(conflict.server);
          await _storeBase(
            conflict.entity,
            conflict.entityId,
            conflict.server.payload,
          );
          continue;
        }

        if (conflict.entity == syncEntityRoutineExecution) {
          final localPayload = _decode(row.payload);
          final localDeleted = _isDeleted(row.entity, localPayload);
          if (conflict.server.deleted) {
            // Exclusão remota é terminal: remove o registro local mesmo que a
            // cópia local tenha um horário mais novo.
            await _deleteRow(row);
            await _applyChange(conflict.server);
            continue;
          }
          if (localDeleted) {
            // Exclusão confirmada localmente não pode perder para uma
            // atualização remota; realinha a revisão e tenta de novo.
            await _removeLocalExecution(row.entityId);
            await _setBaseRev(row, conflict.server.rev);
            if (allowRetry) retryNeeded = true;
            continue;
          }
        }

        final resolution = _resolve(row, conflict, deviceId);
        switch (resolution) {
          case _Resolution.identical:
            await _deleteRow(row);
            await _applyChange(conflict.server);
          case _Resolution.keepLocal:
            if (allowRetry) {
              await _setBaseRev(row, conflict.server.rev);
              retryNeeded = true;
            } else {
              copies += await _copyLocal(row);
              await _deleteRow(row);
              await _applyChange(conflict.server);
            }
          case _Resolution.serverWins:
            if (_needsCopy(row, conflict.server)) {
              copies += await _copyLocal(row);
            }
            await _deleteRow(row);
            await _applyChange(conflict.server);
        }
      }

      for (final ack in response.acks) {
        final row =
            await (_db.select(_db.syncOutbox)
                  ..where((table) => table.changeId.equals(ack.changeId)))
                .getSingleOrNull();
        if (row != null) {
          if (row.changeId == ack.changeId) {
            await _deleteRow(row);
          } else {
            await _setBaseRev(row, ack.rev);
          }
        }
        final acceptedPayload = pushedPayloads[ack.changeId];
        if (ack.entity == syncEntityRoutine && acceptedPayload != null) {
          await _storeBase(ack.entity, ack.entityId, acceptedPayload);
        }
        await _db
            .into(_db.syncRowStates)
            .insertOnConflictUpdate(
              SyncRowStatesCompanion.insert(
                entity: ack.entity,
                entityId: ack.entityId,
                serverRev: ack.rev,
                lastSyncedAt: dateTimeToStorage(_now().toUtc()),
              ),
            );
      }

      // Cursor e aplicação das mudanças na mesma transação local.
      await _state.setCursor(response.cursor);
    });

    return _RoundResult(
      pushed: response.acks.length,
      pulled: response.changes.length,
      conflicts: response.conflicts.length,
      copies: copies,
      cursor: response.cursor,
      retryNeeded: retryNeeded,
    );
  }

  SyncChange _toChange(SyncOutboxRow row) {
    final payload = _decode(row.payload);
    return SyncChange(
      changeId: row.changeId,
      entity: row.entity,
      entityId: row.entityId,
      baseRev: row.baseRev,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row.updatedAt,
        isUtc: true,
      ),
      deleted: _isDeleted(row.entity, payload),
      payload: payload,
    );
  }

  _Resolution _resolve(
    SyncOutboxRow row,
    SyncConflict conflict,
    String deviceId,
  ) {
    final localPayload = _decode(row.payload);
    if (row.entity == syncEntityRoutineExecution) {
      if (conflict.server.deleted) return _Resolution.serverWins;
      if (_isDeleted(row.entity, localPayload)) return _Resolution.keepLocal;
    }
    final localCanonical = canonicalJsonEncode(localPayload);
    final serverCanonical = canonicalJsonEncode(conflict.server.payload);
    if (localCanonical == serverCanonical) return _Resolution.identical;

    final localTime = DateTime.fromMillisecondsSinceEpoch(
      row.updatedAt,
      isUtc: true,
    );
    final serverTime = conflict.server.updatedAt;
    if (localTime.isAfter(serverTime)) return _Resolution.keepLocal;
    // Empate: servidor vence, evitando depender de relógio/ordem de dispositivo.
    return _Resolution.serverWins;
  }

  bool _needsCopy(SyncOutboxRow row, SyncRemoteChange server) {
    final local = _decode(row.payload);
    if (_isDeleted(row.entity, local)) return false;
    return row.entity != syncEntityHistory &&
        row.entity != syncEntityRoutineExecution;
  }

  Future<int> _copyLocal(SyncOutboxRow row) async {
    final payload = _decode(row.payload);
    switch (row.entity) {
      case syncEntityPostIt:
        final copy = await _conflictCopyPostIt(payload);
        await _apply.applyPostIt(copy, 0);
        await _outbox.recordPostIt(postItFromPayload(copy));
        return 1;
      case syncEntityNote:
        final copy = _conflictCopyNote(payload);
        await _apply.applyNote(copy, 0);
        await _outbox.recordNote(noteFromPayload(copy));
        return 1;
      case syncEntityRoutine:
        final copy = _conflictCopyRoutine(payload);
        await _apply.applyRoutine(copy, 0);
        await _outbox.recordRoutine(routineFromPayload(copy));
        return 1;
      default:
        return 0;
    }
  }

  Future<Map<String, Object?>> _conflictCopyPostIt(
    Map<String, Object?> payload,
  ) async {
    final copy = Map<String, Object?>.from(payload);
    copy['id'] = _uuid.v4();
    copy['title'] = _copyTitle(payload['title'] as String?);
    final noteId = payload['noteId'];
    if (noteId is String && !await _hasNote(noteId)) {
      copy['noteId'] = null;
    }
    return copy;
  }

  Map<String, Object?> _conflictCopyNote(Map<String, Object?> payload) {
    final copy = Map<String, Object?>.from(payload);
    final noteId = _uuid.v4();
    copy['id'] = noteId;
    copy['title'] = _copyTitle(payload['title'] as String?);
    final lines = payload['lines'];
    if (lines is List) {
      copy['lines'] = [
        for (final line in lines)
          if (line is Map)
            {
              ...Map<String, Object?>.from(line),
              'id': _uuid.v4(),
              'noteId': noteId,
            },
      ];
    }
    return copy;
  }

  Map<String, Object?> _conflictCopyRoutine(Map<String, Object?> payload) {
    final copy = Map<String, Object?>.from(payload);
    copy['id'] = _uuid.v4();
    copy['name'] = _copyTitle(payload['name'] as String?);
    final items = payload['items'];
    if (items is List) {
      copy['items'] = [
        for (final item in items)
          if (item is Map)
            {...Map<String, Object?>.from(item), 'id': _uuid.v4()},
      ];
    }
    final sections = payload['sections'];
    if (sections is List) {
      copy['sections'] = [
        for (final section in sections)
          if (section is Map) _conflictCopySection(section),
      ];
    }
    return copy;
  }

  /// Recria IDs de cards e intervalos para a cópia de conflito.
  ///
  /// Sem isso, os IDs globais colidiriam com os da rotina original e a
  /// aplicação sobrescreveria os cards originais em vez de duplicá-los.
  Map<String, Object?> _conflictCopySection(Map<Object?, Object?> raw) {
    final section = Map<String, Object?>.from(raw);
    final sectionId = _uuid.v4();
    section['id'] = sectionId;
    final intervals = section['intervals'];
    if (intervals is List) {
      section['intervals'] = [
        for (final interval in intervals)
          if (interval is Map)
            {
              ...Map<String, Object?>.from(interval),
              'id': _uuid.v4(),
              'sectionId': sectionId,
            },
      ];
    }
    return section;
  }

  Future<bool> _hasNote(String id) async {
    final row = await (_db.select(
      _db.notes,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    return row != null;
  }

  String _copyTitle(String? title) {
    final base = (title == null || title.trim().isEmpty)
        ? 'Post-it'
        : title.trim();
    return '[Conflito] $base';
  }

  Future<void> _setBaseRev(SyncOutboxRow row, int rev) async {
    await (_db.update(_db.syncOutbox)..where(
          (table) =>
              table.entity.equals(row.entity) &
              table.entityId.equals(row.entityId),
        ))
        .write(SyncOutboxCompanion(baseRev: Value(rev)));
  }

  Future<void> _replaceMergedRow(
    SyncOutboxRow row,
    Map<String, Object?> payload,
    int baseRev,
  ) async {
    final updatedAt =
        DateTime.tryParse((payload['updatedAt'] as String?) ?? '')?.toUtc() ??
        _now().toUtc();
    await (_db.update(_db.syncOutbox)..where(
          (table) =>
              table.entity.equals(row.entity) &
              table.entityId.equals(row.entityId),
        ))
        .write(
          SyncOutboxCompanion(
            payload: Value(canonicalJsonEncode(payload)),
            changeId: Value(_uuid.v4()),
            updatedAt: Value(dateTimeToStorage(updatedAt)),
            baseRev: Value(baseRev),
            attempts: const Value(0),
            lastError: const Value(null),
          ),
        );
  }

  Future<Map<String, Object?>?> _loadBase(
    String entity,
    String entityId,
  ) async {
    final row =
        await (_db.select(_db.syncBases)..where(
              (table) =>
                  table.entity.equals(entity) & table.entityId.equals(entityId),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    return _decode(row.payload);
  }

  Future<void> _storeBase(
    String entity,
    String entityId,
    Map<String, Object?> payload,
  ) async {
    await _db
        .into(_db.syncBases)
        .insertOnConflictUpdate(
          SyncBasesCompanion.insert(
            entity: entity,
            entityId: entityId,
            payload: canonicalJsonEncode(payload),
            updatedAt: dateTimeToStorage(_now().toUtc()),
          ),
        );
  }

  Future<void> _removeLocalExecution(String id) async {
    await (_db.delete(
      _db.routineExecutions,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<void> _deleteRow(SyncOutboxRow row) async {
    await (_db.delete(_db.syncOutbox)..where(
          (table) =>
              table.entity.equals(row.entity) &
              table.entityId.equals(row.entityId) &
              table.changeId.equals(row.changeId),
        ))
        .go();
  }

  Future<void> _applyChange(SyncRemoteChange change) async {
    switch (change.entity) {
      case syncEntityNote:
        await _apply.applyNote(change.payload, change.rev);
      case syncEntityPostIt:
        await _apply.applyPostIt(change.payload, change.rev);
      case syncEntityHistory:
        await _apply.applyHistory(change.payload, change.rev);
      case syncEntityTag:
        await _apply.applyTag(change.payload, change.rev);
      case syncEntityRoutine:
        await _apply.applyRoutine(change.payload, change.rev);
      case syncEntityRoutineExecution:
        await _apply.applyRoutineExecution(
          change.payload,
          change.rev,
          deleted: change.deleted,
          entityId: change.entityId,
        );
      default:
        throw SyncException('entidade desconhecida ${change.entity}');
    }
  }

  static List<SyncRemoteChange> _sortedByEntity(
    List<SyncRemoteChange> changes,
  ) {
    int priority(String entity) => switch (entity) {
      syncEntityTag => 0,
      syncEntityNote => 1,
      syncEntityPostIt => 2,
      _ => 3,
    };
    return [...changes]
      ..sort((a, b) => priority(a.entity).compareTo(priority(b.entity)));
  }

  static List<SyncSnapshotEntity> _sortedSnapshotEntities(
    List<SyncSnapshotEntity> entities,
  ) {
    int priority(String entity) => switch (entity) {
      syncEntityTag => 0,
      syncEntityNote => 1,
      syncEntityPostIt => 2,
      _ => 3,
    };
    return [...entities]
      ..sort((a, b) => priority(a.entity).compareTo(priority(b.entity)));
  }

  static Map<String, Object?> _decode(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, Object?>.from(decoded);
    throw const SyncException('payload local inválido');
  }

  static bool _isDeleted(String entity, Map<String, Object?> payload) {
    if (entity == syncEntityHistory) return false;
    return payload['deletedAt'] != null;
  }
}

enum _Resolution { identical, keepLocal, serverWins }

final class _RoundResult {
  const _RoundResult({
    required this.pushed,
    required this.pulled,
    required this.conflicts,
    required this.copies,
    required this.cursor,
    required this.retryNeeded,
  });

  final int pushed;
  final int pulled;
  final int conflicts;
  final int copies;
  final int cursor;
  final bool retryNeeded;
}

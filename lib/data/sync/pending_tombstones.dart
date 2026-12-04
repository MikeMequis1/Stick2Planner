import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'sync_payload.dart';

/// Lê as exclusões ainda não confirmadas pelo servidor.
Future<List<SyncOutboxRow>> loadPendingTombstones(AppDatabase db) async {
  final rows =
      await (db.select(db.syncOutbox)..orderBy([
            (table) => OrderingTerm(expression: table.entity),
            (table) => OrderingTerm(expression: table.entityId),
          ]))
          .get();
  return [
    for (final row in rows)
      if (_isTombstone(row.entity, row.payload)) row,
  ];
}

bool _isTombstone(String entity, String rawPayload) {
  if (entity == syncEntityHistory) return false;
  try {
    final decoded = jsonDecode(rawPayload);
    return decoded is Map && decoded['deletedAt'] != null;
  } on FormatException {
    return false;
  }
}

/// Reaplica um tombstone no banco restaurado.
Future<void> applyLocalTombstone(AppDatabase db, SyncOutboxRow row) async {
  switch (row.entity) {
    case syncEntityPostIt:
      await (db.delete(
        db.postIts,
      )..where((table) => table.id.equals(row.entityId))).go();
    case syncEntityNote:
      await (db.delete(
        db.notes,
      )..where((table) => table.id.equals(row.entityId))).go();
    case syncEntityTag:
      await (db.delete(
        db.tags,
      )..where((table) => table.id.equals(row.entityId))).go();
    case syncEntityRoutine:
      await (db.delete(
        db.routines,
      )..where((table) => table.id.equals(row.entityId))).go();
    case syncEntityRoutineExecution:
      await (db.delete(
        db.routineExecutions,
      )..where((table) => table.id.equals(row.entityId))).go();
  }
}

/// Reenfileira o tombstone preservando identidade, revisão e timestamp.
Future<void> restoreOutboxTombstone(AppDatabase db, SyncOutboxRow row) {
  return db
      .into(db.syncOutbox)
      .insertOnConflictUpdate(
        SyncOutboxCompanion.insert(
          entity: row.entity,
          entityId: row.entityId,
          payload: row.payload,
          changeId: row.changeId,
          updatedAt: row.updatedAt,
          baseRev: Value(row.baseRev),
          attempts: Value(row.attempts),
          lastError: Value(row.lastError),
        ),
      );
}

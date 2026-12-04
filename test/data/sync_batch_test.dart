import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/data/db/app_database.dart';
import 'package:stick2planner/data/sync/sync_engine.dart';
import 'package:stick2planner/data/sync/sync_models.dart';
import 'package:stick2planner/data/sync/sync_outbox.dart';
import 'package:stick2planner/data/sync/sync_state_store.dart';
import 'package:stick2planner/data/sync/sync_transport.dart';
import 'package:stick2planner/domain/entities/routine.dart';

final class _AckTransport implements SyncTransport {
  final List<int> batches = [];

  @override
  Future<SyncResponse> sync({
    required String deviceId,
    required int since,
    required List<SyncChange> changes,
    int limit = 200,
  }) async {
    batches.add(changes.length);
    return SyncResponse(
      acks: [
        for (final change in changes)
          SyncAck(
            changeId: change.changeId,
            entity: change.entity,
            entityId: change.entityId,
            rev: 1,
          ),
      ],
      conflicts: const [],
      changes: const [],
      cursor: since + changes.length,
      more: false,
    );
  }

  @override
  Future<ServerHealth> health() => throw UnimplementedError();

  @override
  Future<PairResult> pair({
    required String pairingToken,
    required String deviceId,
    required String deviceName,
  }) => throw UnimplementedError();

  @override
  Future<SyncCounts> stats() async => const SyncCounts();

  @override
  Future<RemoteSyncSnapshot> snapshot() async =>
      const RemoteSyncSnapshot(entities: [], cursor: 0);

  @override
  Future<SyncReplaceResult> replace({
    required String deviceId,
    required List<SyncSnapshotEntity> entities,
  }) async => const SyncReplaceResult(revs: {}, cursor: 0);
}

void main() {
  final at = DateTime.utc(2026, 11, 4, 12);

  Future<void> seedTombstones(AppDatabase db, int count) async {
    final recorder = SyncOutboxRecorder(db);
    for (var index = 0; index < count; index++) {
      await recorder.recordRoutineExecutionDeletion(
        RoutineExecution(
          id: 'batch-$index',
          routineId: 'batch-routine',
          date: DateOnly(2026, 11, 4),
          executedAt: at,
          origin: RoutineExecutionOrigin.app,
          dedupeKey: 'batch|$index',
        ),
        deletedAt: at,
      );
    }
  }

  for (final count in [199, 200, 201, 450, 1000]) {
    test('processa $count tombstones em lotes de 200', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await seedTombstones(db, count);
      final transport = _AckTransport();
      final engine = SyncEngine(
        database: db,
        transport: transport,
        state: SyncStateStore(db),
        now: () => at,
      );

      final report = await engine.run();

      expect(report.pushed, count);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      final expected = <int>[];
      var remaining = count;
      while (remaining > 0) {
        final size = remaining > 200 ? 200 : remaining;
        expected.add(size);
        remaining -= size;
      }
      expect(transport.batches, expected);
    });
  }
}

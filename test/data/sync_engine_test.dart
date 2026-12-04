import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/data/db/app_database.dart';
import 'package:stick2planner/data/db/converters.dart';
import 'package:stick2planner/data/repositories/drift_note_repository.dart';
import 'package:stick2planner/data/repositories/drift_post_it_repository.dart';
import 'package:stick2planner/data/repositories/drift_routine_repository.dart';
import 'package:stick2planner/data/sync/sync_engine.dart';
import 'package:stick2planner/data/sync/sync_models.dart';
import 'package:stick2planner/data/sync/sync_outbox.dart';
import 'package:stick2planner/data/sync/sync_payload.dart';
import 'package:stick2planner/data/sync/sync_state_store.dart';
import 'package:stick2planner/data/sync/sync_transport.dart';
import 'package:stick2planner/domain/entities/note.dart';
import 'package:stick2planner/domain/entities/post_it.dart';
import 'package:stick2planner/domain/entities/post_it_history.dart';
import 'package:stick2planner/domain/entities/routine.dart';

final class FakeTransport implements SyncTransport {
  FakeTransport(this.handler, {this.replaceHandler, this.snapshotHandler});

  final FutureOr<SyncResponse> Function(
    int call,
    List<SyncChange> changes,
    int since,
  )
  handler;
  final FutureOr<SyncReplaceResult> Function(List<SyncSnapshotEntity> entities)?
  replaceHandler;
  final FutureOr<RemoteSyncSnapshot> Function()? snapshotHandler;

  int calls = 0;
  final List<List<SyncChange>> sent = [];
  final List<int> cursors = [];

  @override
  Future<SyncResponse> sync({
    required String deviceId,
    required int since,
    required List<SyncChange> changes,
    int limit = 200,
  }) async {
    calls++;
    sent.add(changes);
    cursors.add(since);
    return handler(calls, changes, since);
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
      snapshotHandler?.call() ??
      const RemoteSyncSnapshot(entities: [], cursor: 0);

  @override
  Future<SyncReplaceResult> replace({
    required String deviceId,
    required List<SyncSnapshotEntity> entities,
  }) async =>
      replaceHandler?.call(entities) ??
      const SyncReplaceResult(revs: {}, cursor: 0);
}

void main() {
  final t0 = DateTime.utc(2026, 11, 4, 12);

  AppDatabase openDb() {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    return db;
  }

  PostIt localPostIt({
    String id = 'p1',
    String title = 'Local',
    DateTime? updatedAt,
  }) => PostIt(
    id: id,
    title: title,
    type: PostItType.task,
    status: PostItStatus.active,
    startDate: DateOnly(2026, 11, 4),
    createdAt: t0,
    updatedAt: updatedAt ?? t0,
  );

  SyncRemoteChange remotePostIt(PostIt postIt, {int rev = 1}) =>
      SyncRemoteChange(
        entity: syncEntityPostIt,
        entityId: postIt.id,
        rev: rev,
        deleted: postIt.isDeleted,
        updatedAt: postIt.updatedAt,
        payload: postItPayload(postIt),
      );

  SyncResponse response({
    List<SyncAck> acks = const [],
    List<SyncConflict> conflicts = const [],
    List<SyncRemoteChange> changes = const [],
    int cursor = 0,
  }) => SyncResponse(
    acks: acks,
    conflicts: conflicts,
    changes: changes,
    cursor: cursor,
    more: false,
  );

  Future<SyncOutboxRow> onlyOutbox(AppDatabase db) async =>
      (await db.select(db.syncOutbox).get()).single;

  SyncEngine engineFor(AppDatabase db, SyncTransport transport) => SyncEngine(
    database: db,
    transport: transport,
    state: SyncStateStore(db),
    now: () => t0,
  );

  test('push recebe ack, aplica pull e avança cursor', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt());
    final pushed = await onlyOutbox(db);
    final remote = localPostIt(id: 'p2', title: 'Remoto');

    final transport = FakeTransport(
      (call, changes, since) => response(
        acks: [
          SyncAck(
            changeId: pushed.changeId,
            entity: pushed.entity,
            entityId: pushed.entityId,
            rev: 1,
          ),
        ],
        changes: [remotePostIt(remote, rev: 1)],
        cursor: 7,
      ),
    );

    final report = await engineFor(db, transport).run();

    expect(report.pushed, 1);
    expect(report.pulled, 1);
    expect(report.cursor, 7);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect(await SyncStateStore(db).cursor(), 7);

    final postIts = await DriftPostItRepository(db).loadAll();
    expect(postIts.map((postIt) => postIt.id).toSet(), {'p1', 'p2'});

    final state = await db.select(db.syncRowStates).get();
    expect(state.firstWhere((row) => row.entityId == 'p1').serverRev, 1);
  });

  test('falha de rede preserva outbox e cursor', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt());
    final transport = FakeTransport(
      (call, changes, since) =>
          throw const SyncException('offline', retryable: true),
    );

    await expectLater(
      engineFor(db, transport).run(),
      throwsA(isA<SyncException>()),
    );

    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    final state = SyncStateStore(db);
    expect(await state.cursor(), 0);
    expect(await state.lastError(), isNotNull);
  });

  test('tombstone de execução sobrevive ao reinício até o ack', () async {
    final directory = await Directory.systemTemp.createTemp('s2p_sync_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'planner.sqlite'));

    var db = AppDatabase(NativeDatabase(file));
    final repository = DriftRoutineRepository(db);
    await repository.save(
      Routine(
        id: 'r1',
        name: 'Hidratação',
        weekdays: const {3},
        items: const [
          RoutineItem(
            id: 'water',
            routineId: 'r1',
            title: 'Beber água',
            position: 0,
          ),
        ],
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: 'exec-1',
        routineId: 'r1',
        itemId: 'water',
        date: DateOnly(2026, 11, 4),
        executedAt: t0,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|water|2026-11-04|manual',
      ),
    );
    await repository.delete('r1', keepHistory: false);
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await DriftRoutineRepository(db).loadExecutions(), isEmpty);
    final pending = await db.select(db.syncOutbox).get();
    final tombstone = pending.singleWhere((row) => row.entityId == 'exec-1');
    expect(tombstone.payload, contains('deletedAt'));

    final transport = FakeTransport(
      (call, changes, since) => response(
        acks: [
          for (final change in changes)
            SyncAck(
              changeId: change.changeId,
              entity: change.entity,
              entityId: change.entityId,
              rev: 1,
            ),
        ],
        cursor: 1,
      ),
    );
    await engineFor(db, transport).run();

    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('manter local reaplica exclusão terminal vinda do servidor', () async {
    final db = openDb();
    final repository = DriftRoutineRepository(db);
    await repository.save(
      Routine(
        id: 'r1',
        name: 'Hidratação',
        weekdays: const {3},
        items: const [
          RoutineItem(
            id: 'water',
            routineId: 'r1',
            title: 'Beber água',
            position: 0,
          ),
        ],
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: 'exec-1',
        routineId: 'r1',
        itemId: 'water',
        date: DateOnly(2026, 11, 4),
        executedAt: t0,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|water|2026-11-04|manual',
      ),
    );
    final transport = FakeTransport(
      (call, changes, since) => response(),
      replaceHandler: (entities) => SyncReplaceResult(
        revs: const {},
        cursor: 5,
        deletions: [
          SyncSnapshotEntity(
            entity: syncEntityRoutineExecution,
            entityId: 'exec-1',
            rev: 3,
            updatedAt: t0,
            deleted: true,
            payload: const {},
          ),
        ],
      ),
    );

    await engineFor(db, transport).replaceWithLocal();

    expect(await repository.loadExecutions(), isEmpty);
    final state = await db.select(db.syncRowStates).get();
    expect(state.singleWhere((row) => row.entityId == 'exec-1').serverRev, 3);
  });

  test('manter remoto substitui o histórico local pelo servidor', () async {
    final db = openDb();
    final repository = DriftRoutineRepository(db);
    await repository.save(
      Routine(
        id: 'r1',
        name: 'Local',
        weekdays: const {3},
        items: const [
          RoutineItem(
            id: 'water',
            routineId: 'r1',
            title: 'Beber água',
            position: 0,
          ),
        ],
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: 'exec-local',
        routineId: 'r1',
        itemId: 'water',
        date: DateOnly(2026, 11, 4),
        executedAt: t0,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|water|2026-11-04|manual',
      ),
    );
    final remote = RoutineExecution(
      id: 'exec-remote',
      routineId: 'r-remote',
      routineName: 'Remota',
      targetTitle: 'Ler',
      itemId: 'read',
      date: DateOnly(2026, 11, 5),
      executedAt: t0,
      origin: RoutineExecutionOrigin.app,
      dedupeKey: 'item|read|2026-11-05|manual',
    );
    final transport = FakeTransport(
      (call, changes, since) => response(),
      snapshotHandler: () => RemoteSyncSnapshot(
        entities: [
          SyncSnapshotEntity(
            entity: syncEntityRoutineExecution,
            entityId: remote.id,
            rev: 2,
            updatedAt: t0,
            deleted: false,
            payload: routineExecutionPayload(remote),
          ),
        ],
        cursor: 9,
      ),
    );

    final report = await engineFor(db, transport).replaceWithRemote();

    expect(
      (await repository.loadExecutions()).map((execution) => execution.id),
      ['exec-remote'],
    );
    expect(report.cursor, 9);
  });

  test('manter remoto preserva tombstones pendentes', () async {
    final db = openDb();
    final repository = DriftRoutineRepository(db);
    final routine = Routine(
      id: 'r1',
      name: 'Hidratação',
      weekdays: const {3},
      items: const [
        RoutineItem(
          id: 'water',
          routineId: 'r1',
          title: 'Beber água',
          position: 0,
        ),
      ],
      createdAt: t0,
      updatedAt: t0,
    );
    final execution = RoutineExecution(
      id: 'exec-1',
      routineId: 'r1',
      itemId: 'water',
      date: DateOnly(2026, 11, 4),
      executedAt: t0,
      origin: RoutineExecutionOrigin.app,
      dedupeKey: 'item|water|2026-11-04|manual',
    );
    await repository.save(routine);
    await repository.recordExecution(execution);
    await repository.delete('r1', keepHistory: false);

    final transport = FakeTransport(
      (call, changes, since) => response(),
      snapshotHandler: () => RemoteSyncSnapshot(
        entities: [
          SyncSnapshotEntity(
            entity: syncEntityRoutine,
            entityId: 'r1',
            rev: 3,
            updatedAt: t0,
            deleted: false,
            payload: routinePayload(routine),
          ),
          SyncSnapshotEntity(
            entity: syncEntityRoutineExecution,
            entityId: 'exec-1',
            rev: 3,
            updatedAt: t0,
            deleted: false,
            payload: routineExecutionPayload(execution),
          ),
        ],
        cursor: 8,
      ),
    );

    await engineFor(db, transport).replaceWithRemote();

    expect(await repository.loadAll(), isEmpty);
    expect(await repository.loadExecutions(), isEmpty);
    final pending = await db.select(db.syncOutbox).get();
    expect(pending, hasLength(2));
    expect(pending.every((row) => row.payload.contains('deletedAt')), isTrue);
  });

  test('manter remoto descarta atualização pendente comum', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt());
    final transport = FakeTransport((call, changes, since) => response());

    await engineFor(db, transport).replaceWithRemote();

    expect(await DriftPostItRepository(db).loadAll(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('servidor vence: aplica versão e cria cópia de conflito', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt(title: 'Local'));
    final pushed = await onlyOutbox(db);
    final serverVersion = localPostIt(
      title: 'Servidor',
      updatedAt: t0.add(const Duration(hours: 1)),
    );

    final transport = FakeTransport(
      (call, changes, since) => response(
        conflicts: [
          SyncConflict(
            entity: syncEntityPostIt,
            entityId: 'p1',
            server: remotePostIt(serverVersion, rev: 5),
          ),
        ],
        cursor: 3,
      ),
    );

    final report = await engineFor(db, transport).run();

    expect(report.conflicts, 1);
    expect(report.copies, 1);

    final postIts = await DriftPostItRepository(db).loadAll();
    expect(postIts.firstWhere((postIt) => postIt.id == 'p1').title, 'Servidor');
    expect(postIts.any((postIt) => postIt.title == '[Conflito] Local'), isTrue);

    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.changeId, isNot(pushed.changeId));
  });

  test('local vence: reenvia com baseRev do servidor', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt(title: 'Local'));
    final older = localPostIt(
      title: 'Servidor',
      updatedAt: t0.subtract(const Duration(hours: 1)),
    );
    final pushed = await onlyOutbox(db);

    final transport = FakeTransport((call, changes, since) {
      if (call == 1) {
        return response(
          conflicts: [
            SyncConflict(
              entity: syncEntityPostIt,
              entityId: 'p1',
              server: remotePostIt(older, rev: 2),
            ),
          ],
        );
      }
      return response(
        acks: [
          SyncAck(
            changeId: changes.single.changeId,
            entity: changes.single.entity,
            entityId: changes.single.entityId,
            rev: 3,
          ),
        ],
        cursor: 4,
      );
    });

    final report = await engineFor(db, transport).run();

    expect(transport.calls, 2);
    expect(transport.sent.last.single.baseRev, 2);
    expect(transport.sent.last.single.changeId, pushed.changeId);
    expect(report.pushed, 1);
    expect(report.cursor, 4);

    final postIts = await DriftPostItRepository(db).loadAll();
    expect(postIts.single.title, 'Local');
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('conteúdo igual não gera cópia', () async {
    final db = openDb();
    final local = localPostIt(title: 'Igual');
    await DriftPostItRepository(db).save(local);

    final transport = FakeTransport(
      (call, changes, since) => response(
        conflicts: [
          SyncConflict(
            entity: syncEntityPostIt,
            entityId: 'p1',
            server: remotePostIt(local, rev: 9),
          ),
        ],
        cursor: 2,
      ),
    );

    final report = await engineFor(db, transport).run();

    expect(report.copies, 0);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    final postIts = await DriftPostItRepository(db).loadAll();
    expect(postIts, hasLength(1));
    expect(postIts.single.title, 'Igual');
  });

  test('tombstone do servidor preserva conteúdo local como cópia', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt(title: 'Conteúdo'));
    final deleted = localPostIt(
      title: 'Conteúdo',
      updatedAt: t0.add(const Duration(hours: 2)),
    ).copyWith(deletedAt: t0.add(const Duration(hours: 2)));

    final transport = FakeTransport(
      (call, changes, since) => response(
        conflicts: [
          SyncConflict(
            entity: syncEntityPostIt,
            entityId: 'p1',
            server: remotePostIt(deleted, rev: 4),
          ),
        ],
        cursor: 5,
      ),
    );

    final report = await engineFor(db, transport).run();

    expect(report.copies, 1);
    final postIts = await DriftPostItRepository(db)
        .loadAll(includeDeleted: true);
    expect(postIts.firstWhere((postIt) => postIt.id == 'p1').isDeleted, isTrue);
    expect(
      postIts.where((postIt) => postIt.title == '[Conflito] Conteúdo'),
      hasLength(1),
    );
  });

  test('falha ao aplicar pull desfaz ack e cursor', () async {
    final db = openDb();
    await DriftPostItRepository(db).save(localPostIt());
    final pushed = await onlyOutbox(db);

    final transport = FakeTransport(
      (call, changes, since) => response(
        acks: [
          SyncAck(
            changeId: pushed.changeId,
            entity: pushed.entity,
            entityId: pushed.entityId,
            rev: 1,
          ),
        ],
        changes: [
          SyncRemoteChange(
            entity: 'settings',
            entityId: 'x',
            rev: 1,
            deleted: false,
            updatedAt: t0,
            payload: const {},
          ),
        ],
        cursor: 11,
      ),
    );

    await expectLater(
      engineFor(db, transport).run(),
      throwsA(isA<SyncException>()),
    );

    expect(await db.select(db.syncOutbox).get(), hasLength(1));
    expect(await SyncStateStore(db).cursor(), 0);
    expect(await db.select(db.syncRowStates).get(), isEmpty);
  });

  test('conflito de nota copia linhas com novos IDs', () async {
    final db = openDb();
    final notes = DriftNoteRepository(db);
    final local = Note(
      id: 'n1',
      title: 'Lista',
      type: NoteType.checklist,
      lines: const [NoteLine(id: 'l1', noteId: 'n1', position: 0, text: 'Pão')],
      createdAt: t0,
      updatedAt: t0,
    );
    await notes.save(local);

    final serverNote = Note(
      id: 'n1',
      title: 'Servidor',
      type: NoteType.checklist,
      lines: const [NoteLine(id: 'l1', noteId: 'n1', position: 0, text: 'Pão')],
      createdAt: t0,
      updatedAt: t0.add(const Duration(hours: 1)),
    );
    final transport = FakeTransport(
      (call, changes, since) => response(
        conflicts: [
          SyncConflict(
            entity: syncEntityNote,
            entityId: 'n1',
            server: SyncRemoteChange(
              entity: syncEntityNote,
              entityId: 'n1',
              rev: 2,
              deleted: false,
              updatedAt: serverNote.updatedAt,
              payload: notePayload(serverNote),
            ),
          ),
        ],
        cursor: 6,
      ),
    );

    await engineFor(db, transport).run();

    final notesAfter = await notes.loadAll();
    expect(notesAfter.firstWhere((note) => note.id == 'n1').title, 'Servidor');
    final copy = notesAfter.firstWhere(
      (note) => note.title == '[Conflito] Lista',
    );
    expect(copy.lines, hasLength(1));
    expect(copy.lines.single.id, isNot('l1'));
    expect(copy.lines.single.noteId, copy.id);
  });

  test('servidor antigo mantém rotinas na outbox sem quebrar o sync', () async {
    final db = openDb();
    await DriftRoutineRepository(db).save(
      Routine(
        id: 'r1',
        name: 'Manhã',
        weekdays: const {3},
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    final transport = FakeTransport(
      (call, changes, since) => response(cursor: 1),
    );
    final engine = SyncEngine(
      database: db,
      transport: transport,
      state: SyncStateStore(db),
      now: () => t0,
      supportsRoutines: false,
    );

    await engine.run();

    expect(transport.sent.single, isEmpty);
    expect((await db.select(db.syncOutbox).get()), hasLength(1));
    expect(
      (await db.select(db.syncOutbox).get()).single.entity,
      syncEntityRoutine,
    );
  });

  test('outbox não suportada não bloqueia entidades suportadas', () async {
    final db = openDb();
    final recorder = SyncOutboxRecorder(db);
    for (var index = 0; index < 11; index++) {
      await recorder.recordRoutineExecution(
        RoutineExecution(
          id: 'unsupported-$index',
          routineId: 'r1',
          date: DateOnly(2026, 11, 4),
          executedAt: t0,
          origin: RoutineExecutionOrigin.app,
          dedupeKey: 'unsupported|$index',
        ),
      );
    }
    await DriftPostItRepository(db).save(localPostIt());
    final transport = FakeTransport(
      (call, changes, since) => response(
        acks: [
          for (final change in changes)
            SyncAck(
              changeId: change.changeId,
              entity: change.entity,
              entityId: change.entityId,
              rev: 1,
            ),
        ],
        cursor: 1,
      ),
    );
    final engine = SyncEngine(
      database: db,
      transport: transport,
      state: SyncStateStore(db),
      now: () => t0,
      batchSize: 2,
      supportsRoutineExecutions: false,
    );

    final report = await engine.run();

    expect(report.pushed, 1);
    expect(transport.sent.single.single.entity, syncEntityPostIt);
    expect(await db.select(db.syncOutbox).get(), hasLength(11));
  });

  test('histórico órfão não bloqueia a aplicação de rotinas', () async {
    final db = openDb();
    final remoteRoutine = Routine(
      id: 'remote-routine',
      name: 'Remota',
      weekdays: const {3},
      createdAt: t0,
      updatedAt: t0,
    );
    final transport = FakeTransport(
      (call, changes, since) => response(
        changes: [
          SyncRemoteChange(
            entity: syncEntityHistory,
            entityId: 'orphan-history',
            rev: 1,
            deleted: false,
            updatedAt: t0,
            payload: historyPayload(
              PostItHistoryEntry(
                id: 'orphan-history',
                postItId: 'missing-post-it',
                action: PostItHistoryAction.deleted,
                createdAt: t0,
              ),
            ),
          ),
          SyncRemoteChange(
            entity: syncEntityRoutine,
            entityId: remoteRoutine.id,
            rev: 1,
            deleted: false,
            updatedAt: t0,
            payload: routinePayload(remoteRoutine),
          ),
        ],
        cursor: 2,
      ),
    );

    await engineFor(db, transport).run();

    expect(await DriftRoutineRepository(db).loadAll(), hasLength(1));
    expect(await db.select(db.postItHistoryEntries).get(), isEmpty);
  });

  test('rotina criada antes da 0.6 entra na outbox sem duplicar', () async {
    final db = openDb();
    await db
        .into(db.routines)
        .insert(
          RoutinesCompanion.insert(
            id: 'legacy-routine',
            name: 'Rotina antiga',
            createdAt: dateTimeToStorage(t0),
            updatedAt: dateTimeToStorage(t0),
          ),
        );
    final outbox = SyncOutboxRecorder(db);

    expect(await outbox.queueUnsyncedRoutines(), 1);
    final queued = await db.select(db.syncOutbox).get();
    expect(queued, hasLength(1));
    expect(queued.single.entity, syncEntityRoutine);
    expect(queued.single.entityId, 'legacy-routine');

    expect(await outbox.queueUnsyncedRoutines(), 0);
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
  });
}

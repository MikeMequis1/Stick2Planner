import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/data/backup/backup_service.dart';
import 'package:stick2planner/data/db/app_database.dart';
import 'package:stick2planner/data/repositories/drift_routine_repository.dart';
import 'package:stick2planner/data/sync/sync_engine.dart';
import 'package:stick2planner/data/sync/sync_models.dart';
import 'package:stick2planner/data/sync/sync_outbox.dart';
import 'package:stick2planner/data/sync/sync_state_store.dart';
import 'package:stick2planner/data/sync/sync_transport.dart';
import 'package:stick2planner/domain/entities/routine.dart';

const _adminToken = 'integration-admin';
const _serverPath = '../stick2server';

final class _TestClient {
  _TestClient(this.db, this.token, this.baseUrl, {this.path})
    : transport = HttpSyncTransport(baseUrl: baseUrl, token: token);

  final AppDatabase db;
  final String token;
  final Uri baseUrl;
  final String? path;
  final HttpSyncTransport transport;

  SyncEngine engine({SyncTransport? overrideTransport, int batchSize = 200}) =>
      SyncEngine(
        database: db,
        transport: overrideTransport ?? transport,
        state: SyncStateStore(db),
        now: () => DateTime.utc(2026, 11, 4, 12),
        batchSize: batchSize,
      );

  Future<void> sync() => engine().run();

  Future<void> close() => db.close();
}

final class _CountingTransport implements SyncTransport {
  _CountingTransport(this.delegate);

  final SyncTransport delegate;
  int calls = 0;
  final List<int> batchSizes = [];

  @override
  Future<SyncResponse> sync({
    required String deviceId,
    required int since,
    required List<SyncChange> changes,
    int limit = 200,
  }) {
    calls++;
    batchSizes.add(changes.length);
    return delegate.sync(
      deviceId: deviceId,
      since: since,
      changes: changes,
      limit: limit,
    );
  }

  @override
  Future<ServerHealth> health() => delegate.health();

  @override
  Future<PairResult> pair({
    required String pairingToken,
    required String deviceId,
    required String deviceName,
  }) => delegate.pair(
    pairingToken: pairingToken,
    deviceId: deviceId,
    deviceName: deviceName,
  );

  @override
  Future<SyncCounts> stats() => delegate.stats();

  @override
  Future<RemoteSyncSnapshot> snapshot() => delegate.snapshot();

  @override
  Future<SyncReplaceResult> replace({
    required String deviceId,
    required List<SyncSnapshotEntity> entities,
  }) => delegate.replace(deviceId: deviceId, entities: entities);
}

void main() {
  final serverAvailable = Directory(_serverPath).existsSync();
  late Directory tempDir;
  Process? server;
  late Uri baseUrl;
  var nextClient = 0;
  final allClients = <_TestClient>[];

  setUpAll(() async {
    if (!serverAvailable) return;
    tempDir = await Directory.systemTemp.createTemp('s2p_http_');
    final port = await _freePort();
    baseUrl = Uri.parse('http://127.0.0.1:$port');
    server = await Process.start(
      _dartExecutable(),
      ['run', 'bin/server.dart'],
      workingDirectory: Directory(_serverPath).absolute.path,
      environment: {
        'ADMIN_TOKEN': _adminToken,
        'DB_PATH': p.join(tempDir.path, 'server.sqlite'),
        'PORT': '$port',
      },
    );
    server!.stdout.drain<void>();
    server!.stderr.drain<void>();
    await _waitForHealth(baseUrl);
  });

  tearDownAll(() async {
    for (final client in allClients) {
      try {
        await client.close();
      } on Object {
        // Banco já fechado pelo próprio teste.
      }
    }
    server?.kill();
    await server?.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () => -1,
    );
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Arquivo ainda em uso no Windows; o diretório temporário é descartável.
      }
    }
  });

  Future<String> pairDevice(String deviceId) async {
    final created = await http.post(
      baseUrl.replace(path: '/v1/admin/pairing-tokens'),
      headers: {
        'authorization': 'Bearer $_adminToken',
        'content-type': 'application/json',
      },
      body: '{}',
    );
    final pairingToken =
        (jsonDecode(created.body) as Map<String, Object?>)['pairingToken']
            as String;
    final paired = await http.post(
      baseUrl.replace(path: '/v1/pair'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'pairingToken': pairingToken,
        'deviceId': deviceId,
        'deviceName': deviceId,
      }),
    );
    return (jsonDecode(paired.body) as Map<String, Object?>)['token'] as String;
  }

  Future<_TestClient> newClient(String label) async {
    final index = nextClient++;
    final path = p.join(tempDir.path, '$label-$index.sqlite');
    final db = AppDatabase(NativeDatabase(File(path)));
    final deviceId = await SyncStateStore(db).ensureDeviceId();
    final token = await pairDevice(deviceId);
    final client = _TestClient(db, token, baseUrl, path: path);
    allClients.add(client);
    return client;
  }

  BackupService backupFor(AppDatabase db) => BackupService(
    database: db,
    backupDirectory: () async => tempDir,
    now: () => DateTime.utc(2026, 11, 4, 12),
  );

  Future<void> seedRoutine(
    DriftRoutineRepository repository, {
    required String routineId,
    required String executionId,
  }) async {
    final createdAt = DateTime.utc(2026, 11, 4, 12);
    await repository.save(
      Routine(
        id: routineId,
        name: 'Rotina $routineId',
        weekdays: const {3},
        items: [
          RoutineItem(
            id: 'item-$routineId',
            routineId: routineId,
            title: 'Tarefa $routineId',
            position: 0,
          ),
        ],
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: executionId,
        routineId: routineId,
        itemId: 'item-$routineId',
        date: DateOnly(2026, 11, 4),
        executedAt: createdAt,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|item-$routineId|2026-11-04|manual',
      ),
    );
  }

  test(
    'HTTP real: exclusão online, offline/reinício, atraso, manter e lote',
    () async {
      // A — exclusão online.
      final onlineA = await newClient('online-a');
      final onlineB = await newClient('online-b');
      final repoOnlineA = DriftRoutineRepository(onlineA.db);
      final repoOnlineB = DriftRoutineRepository(onlineB.db);
      await seedRoutine(
        repoOnlineA,
        routineId: 'r-online',
        executionId: 'exec-online',
      );
      await onlineA.sync();
      await onlineB.sync();
      expect(await repoOnlineB.loadExecutions(), hasLength(1));
      final oldBackup = await backupFor(onlineA.db).exportToJson();

      await repoOnlineA.delete('r-online', keepHistory: false);
      await onlineA.sync();
      await onlineB.sync();
      expect(await repoOnlineA.loadAll(), isEmpty);
      expect(await repoOnlineA.loadExecutions(), isEmpty);
      expect(await repoOnlineB.loadAll(), isEmpty);
      expect(await repoOnlineB.loadExecutions(), isEmpty);

      // Restaurar um backup anterior à exclusão não ressuscita o histórico.
      await backupFor(onlineA.db).importJson(oldBackup);
      await onlineA.sync();
      await onlineB.sync();
      expect(await repoOnlineA.loadAll(), isEmpty);
      expect(await repoOnlineA.loadExecutions(), isEmpty);
      expect(await repoOnlineB.loadExecutions(), isEmpty);
      await onlineA.close();
      await onlineB.close();

      // B — exclusão offline, reinício e reconexão.
      final offlineA = await newClient('offline-a');
      final offlineB = await newClient('offline-b');
      final repoOfflineA = DriftRoutineRepository(offlineA.db);
      final repoOfflineB = DriftRoutineRepository(offlineB.db);
      await seedRoutine(
        repoOfflineA,
        routineId: 'r-offline',
        executionId: 'exec-offline',
      );
      await offlineA.sync();
      await offlineB.sync();
      final offlineBackup = await backupFor(offlineA.db).exportToJson();
      final offlineToken = offlineA.token;
      await repoOfflineA.delete('r-offline', keepHistory: false);

      // Backup antigo importado ainda offline: tombstones prevalecem.
      await backupFor(offlineA.db).importJson(offlineBackup);
      expect(await repoOfflineA.loadAll(), isEmpty);
      expect(await repoOfflineA.loadExecutions(), isEmpty);
      expect(
        await offlineA.db.select(offlineA.db.syncOutbox).get(),
        hasLength(2),
      );
      await offlineA.close();

      final reopened = AppDatabase(NativeDatabase(File(offlineA.path!)));
      final reopenedClient = _TestClient(reopened, offlineToken, baseUrl);
      expect(await reopened.select(reopened.syncOutbox).get(), hasLength(2));
      await reopenedClient.sync();
      await offlineB.sync();
      expect(await repoOfflineB.loadExecutions(), isEmpty);
      expect(await repoOfflineB.loadAll(), isEmpty);
      await reopenedClient.close();
      await offlineB.close();

      // C — atualização atrasada não ressuscita.
      final staleA = await newClient('stale-a');
      final staleB = await newClient('stale-b');
      final repoStaleA = DriftRoutineRepository(staleA.db);
      final repoStaleB = DriftRoutineRepository(staleB.db);
      await seedRoutine(
        repoStaleA,
        routineId: 'r-stale',
        executionId: 'exec-stale',
      );
      await staleA.sync();
      await staleB.sync();
      final staleExecution = (await repoStaleB.loadExecutions()).single;
      await SyncOutboxRecorder(staleB.db).recordRoutineExecution(
        staleExecution.copyWith(executedAt: DateTime.utc(2026, 11, 5, 12)),
      );
      await repoStaleA.delete('r-stale', keepHistory: false);
      await staleA.sync();
      await staleB.sync();
      expect(await repoStaleB.loadExecutions(), isEmpty);
      final snapshot = await http.get(
        baseUrl.replace(path: '/v1/sync/snapshot'),
        headers: {'authorization': 'Bearer ${staleB.token}'},
      );
      final entities =
          (jsonDecode(snapshot.body) as Map<String, Object?>)['entities']
              as List;
      expect(
        entities.cast<Map<String, Object?>>().where(
          (entity) => entity['entityId'] == 'exec-stale',
        ),
        isEmpty,
      );
      await staleA.close();
      await staleB.close();

      // D — manter histórico.
      final keepA = await newClient('keep-a');
      final keepB = await newClient('keep-b');
      final repoKeepA = DriftRoutineRepository(keepA.db);
      final repoKeepB = DriftRoutineRepository(keepB.db);
      await seedRoutine(
        repoKeepA,
        routineId: 'r-keep',
        executionId: 'exec-keep',
      );
      await keepA.sync();
      await keepB.sync();
      await repoKeepA.delete('r-keep', keepHistory: true);
      await keepA.sync();
      await keepB.sync();
      expect(await repoKeepB.loadAll(), isEmpty);
      final kept = await repoKeepB.loadExecutions();
      expect(kept, hasLength(1));
      expect(kept.single.routineName, 'Rotina r-keep');
      expect(kept.single.targetTitle, 'Tarefa r-keep');
      await keepA.close();
      await keepB.close();

      // E — manter remoto com tombstone pendente.
      final replaceA = await newClient('replace-a');
      final replaceB = await newClient('replace-b');
      final repoReplaceA = DriftRoutineRepository(replaceA.db);
      final repoReplaceB = DriftRoutineRepository(replaceB.db);
      await seedRoutine(
        repoReplaceA,
        routineId: 'r-replace',
        executionId: 'exec-replace',
      );
      await replaceA.sync();
      await replaceB.sync();
      await repoReplaceA.delete('r-replace', keepHistory: false);
      await replaceA.engine().replaceWithRemote();
      expect(await repoReplaceA.loadAll(), isEmpty);
      expect(
        (await repoReplaceA.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-replace')),
      );
      expect(
        await replaceA.db.select(replaceA.db.syncOutbox).get(),
        hasLength(2),
      );
      await replaceA.sync();
      await replaceB.sync();
      expect(
        (await repoReplaceA.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-replace')),
      );
      expect(
        (await repoReplaceB.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-replace')),
      );
      await replaceA.close();
      await replaceB.close();

      // F — tombstones portados num backup entre bancos independentes.
      final portableA = await newClient('portable-a');
      final portableB = await newClient('portable-b');
      final repoPortableA = DriftRoutineRepository(portableA.db);
      final repoPortableB = DriftRoutineRepository(portableB.db);
      await seedRoutine(
        repoPortableA,
        routineId: 'r-portable',
        executionId: 'exec-portable',
      );
      await portableA.sync();
      await portableB.sync();
      await repoPortableA.delete('r-portable', keepHistory: false);
      final portableBackup = await backupFor(portableA.db).buildExport();
      expect(portableBackup.pendingTombstones, hasLength(2));

      final portableC = await newClient('portable-c');
      final repoPortableC = DriftRoutineRepository(portableC.db);
      final importResult = await backupFor(portableC.db)
          .importJson(portableBackup.toJsonString());
      expect(importResult.importedTombstones, 2);
      expect(importResult.preservedTombstones, 2);
      expect(await repoPortableC.loadAll(), isEmpty);
      expect(
        (await repoPortableC.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-portable')),
      );
      expect(
        await portableC.db.select(portableC.db.syncOutbox).get(),
        hasLength(2),
      );

      await portableC.sync();
      await portableB.sync();
      await portableA.sync();
      expect(
        (await repoPortableA.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-portable')),
      );
      expect(
        (await repoPortableB.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-portable')),
      );
      expect(
        (await repoPortableC.loadExecutions()).map((e) => e.id),
        isNot(contains('exec-portable')),
      );
      expect(await portableC.db.select(portableC.db.syncOutbox).get(), isEmpty);
      await portableA.close();
      await portableB.close();
      await portableC.close();

      // G — lote maior que 200 via HTTP real.
      final batch = await newClient('batch');
      final recorder = SyncOutboxRecorder(batch.db);
      final at = DateTime.utc(2026, 11, 20, 12);
      for (var index = 0; index < 450; index++) {
        await recorder.recordRoutineExecutionDeletion(
          RoutineExecution(
            id: 'bulk-$index',
            routineId: 'bulk-routine',
            date: DateOnly(2026, 11, 4),
            executedAt: at,
            origin: RoutineExecutionOrigin.app,
            dedupeKey: 'bulk|$index',
          ),
          deletedAt: at,
        );
      }
      final counting = _CountingTransport(batch.transport);
      final report = await batch
          .engine(overrideTransport: counting, batchSize: 200)
          .run();
      expect(report.pushed, 450);
      expect(counting.calls, 3);
      expect(counting.batchSizes, [200, 200, 50]);
      expect(await batch.db.select(batch.db.syncOutbox).get(), isEmpty);

      final deviceId = await SyncStateStore(batch.db).ensureDeviceId();
      final pulled = await http.post(
        baseUrl.replace(path: '/v1/sync'),
        headers: {
          'authorization': 'Bearer ${batch.token}',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'deviceId': deviceId,
          'since': 0,
          'limit': 500,
          'changes': [],
        }),
      );
      final stored =
          (jsonDecode(pulled.body) as Map<String, Object?>)['changes'] as List;
      final batchChanges = stored
          .cast<Map<String, Object?>>()
          .where(
            (change) =>
                change['entity'] == 'routineExecution' &&
                (change['entityId'] as String).startsWith('bulk-'),
          )
          .toList();
      expect(batchChanges, hasLength(450));
      expect(batchChanges.every((change) => change['deleted'] == true), isTrue);
      await batch.close();
    },
    skip: serverAvailable
        ? false
        : 'Stick2Server não encontrado em $_serverPath',
  );
}

String _dartExecutable() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) return 'dart';
  final executable = Platform.isWindows ? 'dart.exe' : 'dart';
  final candidate = p.join(root, 'bin', 'cache', 'dart-sdk', 'bin', executable);
  return File(candidate).existsSync() ? candidate : 'dart';
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _waitForHealth(Uri baseUrl) async {
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (DateTime.now().isBefore(deadline)) {
    try {
      final response = await http.get(baseUrl.replace(path: '/v1/health'));
      if (response.statusCode == 200) return;
    } on Object {
      // Servidor ainda inicializando.
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('Stick2Server não iniciou em 30 segundos');
}

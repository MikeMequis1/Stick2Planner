import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stick2planner/core/canonical_json.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/data/backup/backup_document.dart';
import 'package:stick2planner/data/backup/backup_service.dart';
import 'package:stick2planner/data/db/app_database.dart';
import 'package:stick2planner/data/repositories/drift_note_repository.dart';
import 'package:stick2planner/data/repositories/drift_post_it_repository.dart';
import 'package:stick2planner/data/repositories/drift_routine_repository.dart';
import 'package:stick2planner/data/repositories/drift_settings_repository.dart';
import 'package:stick2planner/data/sync/sync_state_store.dart';
import 'package:stick2planner/domain/entities/note.dart';
import 'package:stick2planner/domain/entities/post_it.dart';
import 'package:stick2planner/domain/entities/post_it_history.dart';
import 'package:stick2planner/domain/entities/routine.dart';

void main() {
  final exportedAt = DateTime.utc(2026, 11, 4, 12);

  AppDatabase openDb() {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    return db;
  }

  Future<Directory> tempDir() async {
    final dir = await Directory.systemTemp.createTemp('s2p_backup_');
    addTearDown(() => dir.delete(recursive: true));
    return dir;
  }

  BackupService serviceFor(
    AppDatabase db,
    Directory dir, {
    DateTime Function()? now,
  }) => BackupService(
    database: db,
    backupDirectory: () async => dir,
    now: now ?? () => exportedAt,
  );

  Future<void> seed(AppDatabase db) async {
    final notes = DriftNoteRepository(db);
    final postIts = DriftPostItRepository(db);
    final settings = DriftSettingsRepository(db);

    await notes.save(
      Note(
        id: 'n1',
        title: 'Lista de compras',
        type: NoteType.checklist,
        lines: const [
          NoteLine(
            id: 'l1',
            noteId: 'n1',
            position: 0,
            text: 'Pão',
            isChecked: true,
          ),
          NoteLine(id: 'l2', noteId: 'n1', position: 1, text: 'Café'),
        ],
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );

    await postIts.save(
      PostIt(
        id: 'p1',
        title: 'Comprar pão',
        type: PostItType.event,
        status: PostItStatus.active,
        isHighlight: true,
        details: 'Padaria da esquina',
        noteId: 'n1',
        noteExcerpt: 'Pão e café',
        sourceNoteId: 'n1',
        startDate: DateOnly(2026, 11, 4),
        endDate: DateOnly(2026, 11, 6),
        sortOrder: 2,
        lastRolloverAt: exportedAt,
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
      history: PostItHistoryEntry(
        id: 'h1',
        postItId: 'p1',
        action: PostItHistoryAction.created,
        toValue: 'Comprar pão',
        createdAt: exportedAt,
      ),
    );

    await postIts.save(
      PostIt(
        id: 'p2',
        title: 'Excluída',
        type: PostItType.task,
        status: PostItStatus.cancelled,
        createdAt: exportedAt,
        updatedAt: exportedAt,
        deletedAt: exportedAt,
      ),
    );

    await settings.write('planner.themeMode', 'dark');
    await settings.write('planner.sync.serverUrl', 'http://ignorado');
  }

  test('exporta tudo e omite credenciais de sync', () async {
    final db = openDb();
    await seed(db);
    final dir = await tempDir();
    final service = serviceFor(db, dir);

    final raw = await service.exportToJson();
    final document = BackupDocument.parse(raw);

    expect(document.counts.postIts, 1);
    expect(document.counts.notes, 1);
    expect(document.counts.noteLines, 2);
    expect(document.counts.history, 1);
    expect(document.checksum, startsWith('sha256:'));

    final settings = (document.data['settings'] as List)
        .cast<Map<String, Object?>>();
    expect(
      settings.map((entry) => entry['key']),
      contains('planner.themeMode'),
    );
    expect(
      settings.map((entry) => entry['key']),
      isNot(contains('planner.sync.serverUrl')),
    );
  });

  test(
    'contagens ignoram itens apagados, mas o backup preserva tombstones',
    () async {
      final db = openDb();
      await seed(db);
      final dir = await tempDir();
      final postIts = DriftPostItRepository(db);
      final notes = DriftNoteRepository(db);

      await postIts.softDelete(id: 'p1', deletedAt: exportedAt);
      await notes.softDelete(id: 'n1', deletedAt: exportedAt);

      final document = await serviceFor(db, dir).buildExport();

      expect(document.counts.postIts, 0);
      expect(document.counts.notes, 0);
      expect(document.counts.noteLines, 0);
      expect(document.counts.history, 0);
      expect(document.data['postIts'], hasLength(2));
      expect(document.data['notes'], hasLength(1));
    },
  );

  test(
    'exporta apenas tombstones pendentes, não atualizações comuns',
    () async {
      final db = openDb();
      await seed(db);
      final dir = await tempDir();
      final document = await serviceFor(db, dir).buildExport();

      expect(document.formatVersion, 2);
      expect(document.pendingTombstones, hasLength(1));
      final tombstone = document.pendingTombstones.single;
      expect(tombstone.entity, 'postIt');
      expect(tombstone.entityId, 'p2');
      expect(tombstone.changeId, isNotEmpty);
      expect(tombstone.payload['deletedAt'], isNotNull);
      expect(tombstone.baseRev, 0);
    },
  );

  test('backup v1 sem pendingTombstones continua importável', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final root = jsonDecode(
      await serviceFor(source, dir).exportToJson(),
    ) as Map<String, Object?>;
    root.remove('formatVersion');
    final data = Map<String, Object?>.from(root['data'] as Map);
    data.remove('pendingTombstones');
    root['data'] = data;
    root['checksum'] = 'sha256:${canonicalSha256(data)}';

    final target = openDb();
    await serviceFor(target, dir).importJson(jsonEncode(root));

    final postIts = await DriftPostItRepository(target)
        .loadAll(includeDeleted: true);
    expect(postIts.map((postIt) => postIt.id), containsAll(['p1', 'p2']));
    expect(await target.select(target.syncOutbox).get(), isEmpty);
  });

  test('tombstone inválido não altera o banco', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final root = jsonDecode(
      await serviceFor(source, dir).exportToJson(),
    ) as Map<String, Object?>;
    final data = Map<String, Object?>.from(root['data'] as Map);
    final tombstones = List<Object?>.from(data['pendingTombstones'] as List);
    final tombstone = Map<String, Object?>.from(tombstones.single as Map)
      ..['changeId'] = '';
    tombstones[0] = tombstone;
    data['pendingTombstones'] = tombstones;
    root['data'] = data;
    root['checksum'] = 'sha256:${canonicalSha256(data)}';

    final target = openDb();
    await DriftPostItRepository(target).save(
      PostIt(
        id: 'mantida',
        title: 'Mantida',
        type: PostItType.task,
        status: PostItStatus.active,
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );
    await expectLater(
      () => serviceFor(target, dir).importJson(jsonEncode(root)),
      throwsA(
        isA<BackupException>().having(
          (error) => error.code,
          'code',
          BackupErrorCode.invalidData,
        ),
      ),
    );
    expect((await DriftPostItRepository(target).loadAll()).map((p) => p.id), [
      'mantida',
    ]);
  });

  test('tombstones com campos obrigatórios inválidos são recusados', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final original = jsonDecode(
      await serviceFor(source, dir).exportToJson(),
    ) as Map<String, Object?>;

    Map<String, Object?> mutate(void Function(Map<String, Object?>) change) {
      final root = jsonDecode(jsonEncode(original)) as Map<String, Object?>;
      final data = Map<String, Object?>.from(root['data'] as Map);
      final tombstones = List<Object?>.from(data['pendingTombstones'] as List);
      final tombstone = Map<String, Object?>.from(tombstones.single as Map);
      change(tombstone);
      tombstones[0] = tombstone;
      data['pendingTombstones'] = tombstones;
      root['data'] = data;
      root['checksum'] = 'sha256:${canonicalSha256(data)}';
      return root;
    }

    final invalid = [
      mutate((row) => row['entityId'] = ''),
      mutate((row) => row['changeId'] = ''),
      mutate((row) => (row['payload'] as Map).remove('deletedAt')),
      mutate((row) => (row['payload'] as Map)['id'] = 'outro'),
      mutate((row) => row['entity'] = 'history'),
    ];

    for (final root in invalid) {
      expect(
        () => BackupDocument.parse(jsonEncode(root)),
        throwsA(
          isA<BackupException>().having(
            (error) => error.code,
            'code',
            BackupErrorCode.invalidData,
          ),
        ),
      );
    }
  });

  test('backup com o mesmo tombstone não duplica a operação', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final raw = await serviceFor(source, dir).exportToJson();
    final firstDocument = BackupDocument.parse(raw);
    final original = firstDocument.pendingTombstones.single;

    final target = openDb();
    final service = serviceFor(target, dir);
    await service.importJson(raw);
    await service.importJson(raw);

    final pending = await target.select(target.syncOutbox).get();
    expect(pending, hasLength(1));
    expect(pending.single.changeId, original.changeId);
    expect(pending.single.entityId, original.entityId);
  });

  test('tombstone local mais recente prevalece sobre o arquivo', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final raw = await serviceFor(source, dir).exportToJson();

    final target = openDb();
    final service = serviceFor(target, dir);
    await service.importJson(raw);
    final row = (await target.select(target.syncOutbox).get()).single;
    await (target.update(target.syncOutbox)..where(
          (table) =>
              table.entity.equals(row.entity) &
              table.entityId.equals(row.entityId),
        ))
        .write(
          SyncOutboxCompanion(
            baseRev: const Value(5),
            changeId: const Value('tombstone-local-mais-novo'),
            updatedAt: Value(row.updatedAt + 60000),
          ),
        );

    await service.importJson(raw);

    final pending = (await target.select(target.syncOutbox).get()).single;
    expect(pending.baseRev, 5);
    expect(pending.changeId, 'tombstone-local-mais-novo');
  });

  test('exporta e restaura rotinas simples e completas', () async {
    final source = openDb();
    await seed(source);
    final routines = DriftRoutineRepository(source);
    await routines.save(
      Routine(
        id: 'r-simple',
        name: 'Simples',
        weekdays: const {1},
        items: [
          RoutineItem(
            id: 'ri1',
            routineId: 'r-simple',
            title: 'Alongar',
            position: 0,
            completedDates: {DateOnly(2026, 11, 4)},
          ),
        ],
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );
    await routines.setCompletion(
      routineItemId: 'ri1',
      date: DateOnly(2026, 11, 4),
      completed: true,
      at: exportedAt,
    );
    await routines.save(
      Routine(
        id: 'r-complete',
        name: 'Completa',
        mode: RoutineMode.complete,
        weekdays: const {3},
        sections: [
          RoutineSection(
            id: 'rs1',
            routineId: 'r-complete',
            title: 'Manhã',
            position: 0,
            startMinutes: 480,
            endMinutes: 720,
            intervals: [
              RoutineInterval(
                id: 'rv1',
                sectionId: 'rs1',
                startMinutes: 480,
                endMinutes: 600,
                position: 0,
                title: 'Estudar',
                completedDates: {DateOnly(2026, 11, 4)},
              ),
              const RoutineInterval(
                id: 'rv2',
                sectionId: 'rs1',
                startMinutes: 600,
                endMinutes: 720,
                position: 1,
                title: 'Trabalhar',
              ),
            ],
          ),
        ],
        reminders: const [
          RoutineReminder(
            id: 'rr1',
            routineId: 'r-complete',
            intervalId: 'rv1',
            mode: RoutineReminderMode.frequency,
            timesPerDay: 2,
            startMinutes: 480,
            endMinutes: 600,
            weekdays: {3},
          ),
        ],
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );
    await routines.recordExecution(
      RoutineExecution(
        id: 'exec1',
        routineId: 'r-complete',
        routineName: 'Completa',
        targetTitle: 'Manhã — Estudar',
        intervalId: 'rv1',
        reminderId: 'rr1',
        date: DateOnly(2026, 11, 4),
        executedAt: exportedAt,
        origin: RoutineExecutionOrigin.notification,
        dedupeKey: 'interval|rv1|2026-11-04|reminder|rr1|480',
      ),
    );

    final dir = await tempDir();
    final raw = await serviceFor(source, dir).exportToJson();
    final document = BackupDocument.parse(raw);
    expect(document.counts.routines, 2);

    final target = openDb();
    final imported = await serviceFor(target, dir).importJson(raw);
    expect(imported.preservedTombstones, document.pendingTombstones.length);
    final restored = await DriftRoutineRepository(target).loadAll();
    expect(restored, hasLength(2));

    final simple = restored.singleWhere((item) => item.id == 'r-simple');
    expect(simple.mode, RoutineMode.simple);
    expect(simple.items.single.completedDates, {DateOnly(2026, 11, 4)});

    final complete = restored.singleWhere((item) => item.id == 'r-complete');
    expect(complete.mode, RoutineMode.complete);
    expect(complete.sections.single.title, 'Manhã');
    expect(complete.sections.single.startMinutes, 480);
    expect(complete.sections.single.endMinutes, 720);
    expect(complete.sections.single.intervals.map((item) => item.title), [
      'Estudar',
      'Trabalhar',
    ]);
    expect(complete.sections.single.intervals.first.completedDates, {
      DateOnly(2026, 11, 4),
    });
    expect(complete.reminders.single.intervalId, 'rv1');
    expect(complete.reminders.single.timesPerDay, 2);
    final executions = await DriftRoutineRepository(target).loadExecutions();
    expect(executions.single.origin, RoutineExecutionOrigin.notification);
    expect(executions.single.dedupeKey, contains('rr1'));
    expect(executions.single.routineName, 'Completa');
    expect(executions.single.targetTitle, 'Manhã — Estudar');
  });

  test('importação preserva tombstones pendentes após reiniciar', () async {
    final directory = await tempDir();
    final file = File(
      '${directory.path}${Platform.pathSeparator}planner.sqlite',
    );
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
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: 'exec-1',
        routineId: 'r1',
        itemId: 'water',
        date: DateOnly(2026, 11, 4),
        executedAt: exportedAt,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|water|2026-11-04|manual',
      ),
    );
    final backup = await serviceFor(db, directory).exportToJson();
    await repository.delete('r1', keepHistory: false);
    final before = {
      for (final row in await db.select(db.syncOutbox).get())
        '${row.entity}/${row.entityId}': row.changeId,
    };
    expect(before, hasLength(2));

    final result = await serviceFor(db, directory).importJson(backup);
    expect(result.preservedTombstones, 2);
    expect(await repository.loadAll(), isEmpty);
    expect(await repository.loadExecutions(), isEmpty);

    final after = await db.select(db.syncOutbox).get();
    expect(after, hasLength(2));
    for (final row in after) {
      expect(before['${row.entity}/${row.entityId}'], row.changeId);
      expect(row.payload, contains('deletedAt'));
    }
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await db.select(db.syncOutbox).get(), hasLength(2));
    expect(await DriftRoutineRepository(db).loadAll(), isEmpty);
    expect(await DriftRoutineRepository(db).loadExecutions(), isEmpty);
  });

  test('ida e volta reconstrói o mesmo estado', () async {
    final source = openDb();
    await seed(source);
    // Simula tombstones já confirmados: o round-trip de dados não deve
    // reaplicar exclusões pendentes.
    await source.delete(source.syncOutbox).go();
    final dir = await tempDir();
    final sourceJson = await serviceFor(source, dir).exportToJson();

    final target = openDb();
    final result = await serviceFor(target, dir).importJson(sourceJson);

    expect(result.counts.postIts, 1);
    expect(result.counts.notes, 1);
    expect(result.counts.noteLines, 2);
    expect(result.counts.history, 1);

    final restoredJson = await serviceFor(target, dir).exportToJson();
    expect(restoredJson, sourceJson);
  });

  test('checksum divergente é recusado sem escrever', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final raw = await serviceFor(source, dir).exportToJson();
    final tampered = raw.replaceFirst('Comprar pão', 'Comprar bolo');

    final target = openDb();
    await expectLater(
      () => serviceFor(target, dir).importJson(tampered),
      throwsA(
        isA<BackupException>().having(
          (error) => error.code,
          'code',
          BackupErrorCode.checksumMismatch,
        ),
      ),
    );

    final postIts = await DriftPostItRepository(target)
        .loadAll(includeDeleted: true);
    expect(postIts, isEmpty);
  });

  test('formatVersion e schemaVersion desconhecidos são recusados', () async {
    final db = openDb();
    await seed(db);
    final dir = await tempDir();
    final service = serviceFor(db, dir);
    final root = jsonDecode(await service.exportToJson()) as Map;

    root['formatVersion'] = 3;
    expect(
      () => BackupDocument.parse(jsonEncode(root)),
      throwsA(
        isA<BackupException>().having(
          (error) => error.code,
          'code',
          BackupErrorCode.unsupportedFormatVersion,
        ),
      ),
    );

    root['formatVersion'] = 1;
    root['schemaVersion'] = 15;
    expect(
      () => BackupDocument.parse(jsonEncode(root)),
      throwsA(
        isA<BackupException>().having(
          (error) => error.code,
          'code',
          BackupErrorCode.unsupportedSchemaVersion,
        ),
      ),
    );
  });

  test('referência inexistente não altera dados existentes', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final service = serviceFor(source, dir);
    final document = BackupDocument.parse(await service.exportToJson());

    final data = Map<String, Object?>.from(document.data);
    final postIts = [
      for (final entry
          in (data['postIts'] as List).cast<Map<String, Object?>>())
        {...entry},
    ];
    postIts.first['noteId'] = 'nota-inexistente';
    data['postIts'] = postIts;

    final broken = BackupDocument(
      schemaVersion: document.schemaVersion,
      appVersion: document.appVersion,
      exportedAt: document.exportedAt,
      data: data,
    ).toJsonString();

    final target = openDb();
    await DriftPostItRepository(target).save(
      PostIt(
        id: 'mantida',
        title: 'Mantida',
        type: PostItType.task,
        status: PostItStatus.active,
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );

    await expectLater(
      () => serviceFor(target, dir).importJson(broken),
      throwsA(isA<BackupException>()),
    );

    final postItsAfter = await DriftPostItRepository(target)
        .loadAll(includeDeleted: true);
    expect(postItsAfter.map((postIt) => postIt.id), ['mantida']);
  });

  test('importação limpa outbox, revisões e cursor de sync', () async {
    final source = openDb();
    await seed(source);
    final dir = await tempDir();
    final json = await serviceFor(source, dir).exportToJson();

    final target = openDb();
    await DriftPostItRepository(target).save(
      PostIt(
        id: 'antiga',
        title: 'Antiga',
        type: PostItType.task,
        status: PostItStatus.active,
        createdAt: exportedAt,
        updatedAt: exportedAt,
      ),
    );
    final state = SyncStateStore(target);
    await state.setCursor(9);

    await serviceFor(target, dir).importJson(json);

    final pending = await target.select(target.syncOutbox).get();
    expect(pending, hasLength(1));
    expect(pending.single.entityId, 'p2');
    expect(await target.select(target.syncRowStates).get(), isEmpty);
    expect(await target.select(target.syncBases).get(), isEmpty);
    expect(await state.cursor(), 0);
  });

  test('snapshot pré-importação é criado e limitado a cinco', () async {
    final db = openDb();
    await seed(db);
    final dir = await tempDir();
    var clock = exportedAt;
    final service = serviceFor(db, dir, now: () => clock);
    final firstJson = await service.exportToJson();

    for (var index = 0; index < 6; index++) {
      clock = exportedAt.add(Duration(minutes: index));
      final result = await service.importJson(firstJson);
      final snapshot = File(result.snapshot.path);
      expect(await snapshot.exists(), isTrue);
      final parsed = BackupDocument.parse(await snapshot.readAsString());
      expect(parsed.counts.postIts, 1);
    }

    final snapshots = await service.listSnapshots();
    expect(snapshots, hasLength(5));
  });
}

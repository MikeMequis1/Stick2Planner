import 'dart:io';

import 'package:drift/native.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/data/db/app_database.dart';
import 'package:stick2planner/data/repositories/drift_note_repository.dart';
import 'package:stick2planner/data/repositories/drift_post_it_repository.dart';
import 'package:stick2planner/data/repositories/drift_routine_repository.dart';
import 'package:stick2planner/data/repositories/drift_settings_repository.dart';
import 'package:stick2planner/domain/entities/note.dart';
import 'package:stick2planner/domain/entities/post_it.dart';
import 'package:stick2planner/domain/entities/routine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/entities.dart';

void main() {
  test('migra banco v1 preservando preferências e criando tabelas', () async {
    final tempDir = await Directory.systemTemp.createTemp('planner_migrate_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File(p.join(tempDir.path, 'planner.sqlite'));

    final legacy = sqlite3.open(file.path);
    legacy
      ..execute(
        'CREATE TABLE app_settings (key TEXT NOT NULL PRIMARY KEY, '
        'value TEXT NOT NULL) STRICT',
      )
      ..execute(
        "INSERT INTO app_settings (key, value) "
        "VALUES ('planner.selectedDate', '2026-10-31')",
      )
      ..execute('PRAGMA user_version = 1');
    legacy.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);

    final settings = await DriftSettingsRepository(db).loadAll();
    expect(settings['planner.selectedDate'], '2026-10-31');

    await DriftPostItRepository(db).save(
      buildPostIt(
        id: 'pos-migracao',
        type: PostItType.event,
        startDate: DateOnly(2026, 11, 2),
        endDate: DateOnly(2026, 11, 3),
      ),
    );

    final postIt = await DriftPostItRepository(db).findById('pos-migracao');
    expect(postIt?.endDate, DateOnly(2026, 11, 3));
  });

  test('migra v2 para v3 convertendo texto legado em Markdown', () async {
    final tempDir = await Directory.systemTemp.createTemp('planner_migrate_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File(p.join(tempDir.path, 'planner.sqlite'));

    // Cria o esquema atual e o rebaixa removendo a coluna nova, simulando v2.
    final legacyDb = AppDatabase(NativeDatabase(file));
    await legacyDb.customStatement('ALTER TABLE notes DROP COLUMN markdown');
    await legacyDb.customStatement(
      'ALTER TABLE post_its DROP COLUMN source_note_id',
    );
    await legacyDb.customStatement(
      'INSERT INTO notes (id, title, type, created_at, updated_at) '
      "VALUES ('nota-texto', 'Texto legado', 'text', 0, 0)",
    );
    await legacyDb.customStatement(
      'INSERT INTO notes (id, title, type, created_at, updated_at) '
      "VALUES ('nota-lista', 'Lista legada', 'checklist', 0, 0)",
    );
    await legacyDb.customStatement(
      'INSERT INTO note_lines (id, note_id, position, content) '
      r"VALUES ('l1', 'nota-texto', 0, '# Título'), "
      r"('l2', 'nota-texto', 1, 'Parágrafo do texto')",
    );
    await legacyDb.customStatement(
      'INSERT INTO note_lines (id, note_id, position, content, is_checked) '
      "VALUES ('c1', 'nota-lista', 0, 'Comprar pão', 0), "
      "('c2', 'nota-lista', 1, 'Levar água', 1)",
    );
    await legacyDb.customStatement('PRAGMA user_version = 2');
    await legacyDb.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);

    final notes = await DriftNoteRepository(db).loadAll();
    final textNote = notes.singleWhere((note) => note.id == 'nota-texto');
    expect(textNote.markdown, '# Título\nParágrafo do texto');
    expect(textNote.lines, isEmpty);

    final checklist = notes.singleWhere((note) => note.id == 'nota-lista');
    expect(checklist.markdown, isNull);
    expect(checklist.type, NoteType.checklist);
    expect(checklist.lines.map((line) => line.text), [
      'Comprar pão',
      'Levar água',
    ]);
    expect(checklist.lines[1].isChecked, isTrue);
  });

  test('migra v3 para v4 preservando snapshots existentes', () async {
    final tempDir = await Directory.systemTemp.createTemp('planner_migrate_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File(p.join(tempDir.path, 'planner.sqlite'));

    final legacyDb = AppDatabase(NativeDatabase(file));
    await DriftPostItRepository(legacyDb).save(
      buildPostIt(
        id: 'snapshot-legado',
        title: 'Trecho',
        noteExcerpt: 'Conteúdo do trecho',
      ),
    );
    await legacyDb.customStatement(
      'ALTER TABLE post_its DROP COLUMN source_note_id',
    );
    await legacyDb.customStatement('PRAGMA user_version = 3');
    await legacyDb.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);

    final snapshot = await DriftPostItRepository(db)
        .findById('snapshot-legado');
    expect(snapshot, isNotNull);
    expect(snapshot!.noteExcerpt, 'Conteúdo do trecho');
    expect(snapshot.sourceNoteId, isNull);
  });

  test('migra v13 para v14 sem perder execuções existentes', () async {
    final tempDir = await Directory.systemTemp.createTemp('planner_migrate_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File(p.join(tempDir.path, 'planner.sqlite'));

    final current = AppDatabase(NativeDatabase(file));
    final repository = DriftRoutineRepository(current);
    final createdAt = DateTime.utc(2026, 11, 9, 8);
    await repository.save(
      Routine(
        id: 'routine-1',
        name: 'Hidratação',
        weekdays: const {1},
        items: const [
          RoutineItem(
            id: 'item-1',
            routineId: 'routine-1',
            title: 'Beber água',
            position: 0,
          ),
        ],
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await repository.recordExecution(
      RoutineExecution(
        id: 'exec-1',
        routineId: 'routine-1',
        itemId: 'item-1',
        date: DateOnly(2026, 11, 9),
        executedAt: createdAt,
        origin: RoutineExecutionOrigin.app,
        dedupeKey: 'item|item-1|2026-11-09|manual',
      ),
    );
    await current.close();

    final legacy = sqlite3.open(file.path);
    legacy
      ..execute('ALTER TABLE routine_executions DROP COLUMN routine_name')
      ..execute('ALTER TABLE routine_executions DROP COLUMN target_title')
      ..execute('PRAGMA user_version = 13');
    legacy.close();

    final migrated = AppDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    final executions = await DriftRoutineRepository(migrated).loadExecutions();

    expect(executions, hasLength(1));
    expect(executions.single.id, 'exec-1');
    expect(executions.single.routineName, isNull);
    expect(executions.single.targetTitle, isNull);
  });
}

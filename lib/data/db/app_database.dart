import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../../core/date_only.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/post_it_history.dart';
import '../../domain/entities/routine.dart';
import '../../domain/entities/tag.dart';
import 'converters.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Banco local do aplicativo.
///
/// Esquema v14: preferências, post-its, notas (texto Markdown ou linhas),
/// histórico, rotinas/execuções, fila de sincronização e revisões por entidade.
@DriftDatabase(
  tables: [
    AppSettings,
    Notes,
    NoteLines,
    PostIts,
    PostItHistoryEntries,
    Tags,
    Routines,
    RoutineItems,
    RoutineCompletions,
    RoutineSections,
    RoutineIntervals,
    RoutineIntervalCompletions,
    RoutineReminders,
    RoutineExecutions,
    SyncOutbox,
    SyncRowStates,
    SyncBases,
    SyncStates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 14;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        // v1 tinha apenas app_settings; as tabelas de domínio entram aqui.
        await migrator.createTable(notes);
        await migrator.createTable(noteLines);
        await migrator.createTable(postIts);
        await migrator.createTable(postItHistoryEntries);
      }
      if (from < 3) {
        // Em bancos v1 a tabela acabou de ser criada já no formato v3.
        if (from >= 2) {
          await migrator.addColumn(notes, notes.markdown);
          // Converte notas de texto legadas (linhas) para um único Markdown.
          await customStatement('''
            UPDATE notes SET markdown = (
              SELECT group_concat(content, char(10))
              FROM (
                SELECT content
                FROM note_lines
                WHERE note_id = notes.id
                ORDER BY position ASC
              )
            )
            WHERE type = 'text'
          ''');
          await customStatement('''
            DELETE FROM note_lines
            WHERE note_id IN (SELECT id FROM notes WHERE type = 'text')
          ''');
        }
      }
      if (from < 4 && from >= 2) {
        // Proveniência de snapshots; bancos v1 já criam a tabela atual.
        await migrator.addColumn(postIts, postIts.sourceNoteId);
      }
      if (from < 5) {
        // Fundação de sincronização; nenhuma tabela de domínio muda.
        await migrator.createTable(syncOutbox);
        await migrator.createTable(syncRowStates);
        await migrator.createTable(syncStates);
      }
      if (from < 6) {
        if (!await _hasColumn('post_its', 'recurrence')) {
          await migrator.addColumn(postIts, postIts.recurrence);
        }
        if (!await _hasColumn('post_its', 'recurrence_interval')) {
          await migrator.addColumn(postIts, postIts.recurrenceInterval);
        }
      }
      if (from < 7) {
        if (!await _hasColumn('post_its', 'time_minutes')) {
          await migrator.addColumn(postIts, postIts.timeMinutes);
        }
        if (!await _hasColumn('post_its', 'tag_ids')) {
          await migrator.addColumn(postIts, postIts.tagIds);
        }
        if (!await _hasTable('tags')) {
          await migrator.createTable(tags);
        }
      }
      if (from < 8) {
        if (await _hasTable('tags')) {
          // O tom terciário suave deixou de existir; preserva a matiz original.
          await customStatement(
            "UPDATE tags SET tone = 'tertiary' WHERE tone = 'tertiarySoft'",
          );
        }
      }
      if (from < 9) {
        if (await _hasTable('post_its') &&
            !await _hasColumn('post_its', 'reminder_minutes')) {
          await migrator.addColumn(postIts, postIts.reminderMinutes);
        }
        if (!await _hasTable('routines')) {
          await migrator.createTable(routines);
        }
        if (!await _hasTable('routine_items')) {
          await migrator.createTable(routineItems);
        }
        if (!await _hasTable('routine_completions')) {
          await migrator.createTable(routineCompletions);
        }
      }
      if (from < 10) {
        if (await _hasTable('post_its') &&
            !await _hasColumn('post_its', 'recurrence_end_date')) {
          await migrator.addColumn(postIts, postIts.recurrenceEndDate);
        }
        if (await _hasTable('post_its') &&
            !await _hasColumn('post_its', 'occurrence_statuses')) {
          await migrator.addColumn(postIts, postIts.occurrenceStatuses);
        }
      }
      if (from < 11) {
        if (await _hasTable('routines') &&
            !await _hasColumn('routines', 'mode')) {
          await migrator.addColumn(routines, routines.mode);
        }
        if (!await _hasTable('routine_sections')) {
          await migrator.createTable(routineSections);
        }
        if (!await _hasTable('routine_intervals')) {
          await migrator.createTable(routineIntervals);
        }
        if (!await _hasTable('routine_interval_completions')) {
          await migrator.createTable(routineIntervalCompletions);
        }
      }
      if (from < 12) {
        if (!await _hasTable('sync_bases')) {
          await migrator.createTable(syncBases);
        }
      }
      if (from < 13) {
        if (await _hasTable('post_its') &&
            !await _hasColumn('post_its', 'series_id')) {
          await migrator.addColumn(postIts, postIts.seriesId);
        }
        if (!await _hasTable('routine_reminders')) {
          await migrator.createTable(routineReminders);
        }
        if (!await _hasTable('routine_executions')) {
          await migrator.createTable(routineExecutions);
          if (await _hasTable('routine_completions')) {
            await customStatement('''
              INSERT OR IGNORE INTO routine_executions
                (id, routine_id, item_id, interval_id, reminder_id, date,
                 executed_at, origin, dedupe_key)
              SELECT lower(hex(randomblob(16))), ri.routine_id, rc.routine_item_id,
                     NULL, NULL, rc.date, rc.completed_at, 'legacy',
                     'item|' || rc.routine_item_id || '|' || rc.date || '|legacy'
              FROM routine_completions rc
              JOIN routine_items ri ON ri.id = rc.routine_item_id
            ''');
          }
          if (await _hasTable('routine_interval_completions')) {
            await customStatement('''
              INSERT OR IGNORE INTO routine_executions
                (id, routine_id, item_id, interval_id, reminder_id, date,
                 executed_at, origin, dedupe_key)
              SELECT lower(hex(randomblob(16))), rs.routine_id, NULL,
                     ric.interval_id, NULL, ric.date, ric.completed_at, 'legacy',
                     'interval|' || ric.interval_id || '|' || ric.date || '|legacy'
              FROM routine_interval_completions ric
              JOIN routine_intervals ri ON ri.id = ric.interval_id
              JOIN routine_sections rs ON rs.id = ri.section_id
            ''');
          }
        }
      }
      if (from < 14) {
        if (await _hasTable('routine_executions') &&
            !await _hasColumn('routine_executions', 'routine_name')) {
          await migrator.addColumn(
            routineExecutions,
            routineExecutions.routineName,
          );
        }
        if (await _hasTable('routine_executions') &&
            !await _hasColumn('routine_executions', 'target_title')) {
          await migrator.addColumn(
            routineExecutions,
            routineExecutions.targetTitle,
          );
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((row) => row.data['name'] == column);
  }

  Future<bool> _hasTable(String table) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable<String>(table)],
    ).get();
    return rows.isNotEmpty;
  }

  /// Ajustes aplicados a toda conexão em arquivo (app e WorkManager).
  static void configureConnection(Database database) {
    // O WorkManager abre outra conexão no isolate de background. WAL + espera
    // por lock evitam falhas de "database is locked" quando o sync automático
    // coincide com uma escrita/abertura no foreground.
    database.execute('PRAGMA journal_mode = WAL');
    database.execute('PRAGMA busy_timeout = 5000');
    database.execute('PRAGMA synchronous = NORMAL');
  }

  /// Conexão em arquivo dentro do diretório de dados do aplicativo.  ///
  /// O caminho depende de `path_provider`, por isso é resolvido de forma
  /// preguiçosa; testes injetam um executor próprio.
  static QueryExecutor openConnection({String fileName = 'planner.sqlite'}) {
    return LazyDatabase(() async {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      final file = File(p.join(directory.path, fileName));
      return NativeDatabase.createInBackground(
        file,
        setup: configureConnection,
      );
    });
  }

  /// Instância pronta para o aplicativo.
  static AppDatabase open() => AppDatabase(openConnection());
}

import 'package:drift/drift.dart';

import '../../domain/entities/note.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/post_it_history.dart';
import '../../domain/entities/routine.dart';
import '../../domain/entities/tag.dart';
import 'converters.dart';

/// Preferências de visualização e estado leve do aplicativo.
///
/// Chave/valor mantém a tabela estável: novas preferências não exigem
/// migração de esquema.
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Notas privadas.
@DataClassName('NoteRow')
class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get type => textEnum<NoteType>()();
  TextColumn get markdown => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Linhas de uma nota ou itens de checklist, em ordem.
@DataClassName('NoteLineRow')
@TableIndex(name: 'idx_note_lines_note_id', columns: {#noteId})
class NoteLines extends Table {
  TextColumn get id => text()();
  TextColumn get noteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get content => text()();
  BoolColumn get isChecked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tags compartilhadas por eventos e tarefas.
@DataClassName('TagRow')
@TableIndex(name: 'idx_tags_name', columns: {#name})
class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get tone => textEnum<TagTone>()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Post-its da agenda.
@DataClassName('PostItRow')
@TableIndex(name: 'idx_post_its_start_date', columns: {#startDate})
@TableIndex(name: 'idx_post_its_status', columns: {#status})
@TableIndex(name: 'idx_post_its_note_id', columns: {#noteId})
class PostIts extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get type => textEnum<PostItType>()();
  TextColumn get status => textEnum<PostItStatus>()();
  BoolColumn get isHighlight => boolean().withDefault(const Constant(false))();
  TextColumn get details => text().nullable()();
  TextColumn get noteId =>
      text().nullable().references(Notes, #id, onDelete: KeyAction.setNull)();
  TextColumn get noteExcerpt => text().nullable()();
  TextColumn get sourceNoteId => text().nullable()();
  TextColumn get startDate =>
      text().map(const DateOnlyConverter()).nullable()();
  TextColumn get endDate => text().map(const DateOnlyConverter()).nullable()();
  TextColumn get recurrence =>
      textEnum<EventRecurrence>().withDefault(const Constant('none'))();
  IntColumn get recurrenceInterval =>
      integer().withDefault(const Constant(1))();
  TextColumn get recurrenceEndDate =>
      text().map(const DateOnlyConverter()).nullable()();
  TextColumn get seriesId => text().nullable()();
  TextColumn get occurrenceStatuses => text()
      .map(const OccurrenceStatusesConverter())
      .withDefault(const Constant('{}'))();
  IntColumn get timeMinutes => integer().nullable()();
  IntColumn get reminderMinutes => integer().nullable()();
  TextColumn get tagIds =>
      text().map(const TagIdsConverter()).withDefault(const Constant('[]'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get lastRolloverAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Histórico de alterações de post-its.
@DataClassName('PostItHistoryRow')
@TableIndex(name: 'idx_post_it_history_post_it_id', columns: {#postItId})
class PostItHistoryEntries extends Table {
  TextColumn get id => text()();
  TextColumn get postItId =>
      text().references(PostIts, #id, onDelete: KeyAction.cascade)();
  TextColumn get action => textEnum<PostItHistoryAction>()();
  TextColumn get fromValue => text().nullable()();
  TextColumn get toValue => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Rotinas semanais, locais ao dispositivo.
@DataClassName('RoutineRow')
class Routines extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get details => text().nullable()();
  TextColumn get mode =>
      textEnum<RoutineMode>().withDefault(const Constant('simple'))();
  IntColumn get weekdays => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Atividades de uma rotina, em ordem.
@DataClassName('RoutineItemRow')
@TableIndex(name: 'idx_routine_items_routine_id', columns: {#routineId})
class RoutineItems extends Table {
  TextColumn get id => text()();
  TextColumn get routineId =>
      text().references(Routines, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get details => text().nullable()();
  IntColumn get position => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Conclusão de uma atividade em uma data específica.
@DataClassName('RoutineCompletionRow')
@TableIndex(name: 'idx_routine_completions_item', columns: {#routineItemId})
class RoutineCompletions extends Table {
  TextColumn get routineItemId =>
      text().references(RoutineItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get date => text().map(const DateOnlyConverter())();
  IntColumn get completedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {routineItemId, date};
}

/// Cards de uma rotina completa.
@DataClassName('RoutineSectionRow')
@TableIndex(name: 'idx_routine_sections_routine_id', columns: {#routineId})
class RoutineSections extends Table {
  TextColumn get id => text()();
  TextColumn get routineId =>
      text().references(Routines, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  IntColumn get position => integer()();
  IntColumn get startMinutes => integer().nullable()();
  IntColumn get endMinutes => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Intervalos (e tarefas) de um card.
@DataClassName('RoutineIntervalRow')
@TableIndex(name: 'idx_routine_intervals_section_id', columns: {#sectionId})
class RoutineIntervals extends Table {
  TextColumn get id => text()();
  TextColumn get sectionId =>
      text().references(RoutineSections, #id, onDelete: KeyAction.cascade)();
  IntColumn get startMinutes => integer()();
  IntColumn get endMinutes => integer()();
  IntColumn get position => integer()();
  TextColumn get taskTitle => text().nullable()();
  TextColumn get taskDetails => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Conclusão de uma tarefa de intervalo em uma data.
@DataClassName('RoutineIntervalCompletionRow')
@TableIndex(
  name: 'idx_routine_interval_completions_interval',
  columns: {#intervalId},
)
class RoutineIntervalCompletions extends Table {
  TextColumn get intervalId =>
      text().references(RoutineIntervals, #id, onDelete: KeyAction.cascade)();
  TextColumn get date => text().map(const DateOnlyConverter())();
  IntColumn get completedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {intervalId, date};
}

/// Lembretes configurados para rotinas ou atividades.
@DataClassName('RoutineReminderRow')
@TableIndex(name: 'idx_routine_reminders_routine', columns: {#routineId})
class RoutineReminders extends Table {
  TextColumn get id => text()();
  TextColumn get routineId => text()();
  TextColumn get itemId => text().nullable()();
  TextColumn get intervalId => text().nullable()();
  TextColumn get mode => textEnum<RoutineReminderMode>()();
  IntColumn get timesPerDay => integer().withDefault(const Constant(1))();
  IntColumn get startMinutes => integer().withDefault(const Constant(480))();
  IntColumn get endMinutes => integer().withDefault(const Constant(1200))();
  TextColumn get times => text()
      .map(const MinutesListConverter())
      .withDefault(const Constant('[]'))();
  IntColumn get weekdays => integer().withDefault(const Constant(0))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get paused => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Histórico imutável de execuções de atividades de rotina.
///
/// Não usa FK para rotina/atividade: excluir uma rotina não pode apagar o
/// histórico já registrado.
@DataClassName('RoutineExecutionRow')
@TableIndex(name: 'idx_routine_executions_date', columns: {#date})
@TableIndex(name: 'idx_routine_executions_routine', columns: {#routineId})
@TableIndex(
  name: 'idx_routine_executions_dedupe',
  columns: {#dedupeKey},
  unique: true,
)
class RoutineExecutions extends Table {
  TextColumn get id => text()();
  TextColumn get routineId => text()();

  /// Snapshot do nome da rotina, gravado ao excluir mantendo o histórico.
  TextColumn get routineName => text().nullable()();

  /// Snapshot da atividade/intervalo na mesma operação.
  TextColumn get targetTitle => text().nullable()();
  TextColumn get itemId => text().nullable()();
  TextColumn get intervalId => text().nullable()();
  TextColumn get reminderId => text().nullable()();
  TextColumn get date => text().map(const DateOnlyConverter())();
  IntColumn get executedAt => integer()();
  TextColumn get origin => textEnum<RoutineExecutionOrigin>()();
  TextColumn get dedupeKey => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Fila local de alterações pendentes de envio ao servidor.
/// O payload é o estado completo da entidade em JSON canônico; edições
/// sucessivas coalescem em uma única linha por `(entity, entityId)`.
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get payload => text()();
  IntColumn get baseRev => integer().withDefault(const Constant(0))();
  TextColumn get changeId => text()();
  IntColumn get updatedAt => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {entity, entityId};
}

/// Último payload aceito pelo servidor para cada entidade.
///
/// Usado como base para mesclar conflitos de rotinas sem perder alterações
/// feitas em elementos diferentes.
@DataClassName('SyncBaseRow')
class SyncBases extends Table {
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get payload => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {entity, entityId};
}

/// Revisão do servidor já aplicada localmente, por entidade.
@DataClassName('SyncRowStateRow')
class SyncRowStates extends Table {
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  IntColumn get serverRev => integer()();
  IntColumn get lastSyncedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {entity, entityId};
}

/// Estado global da sincronização (deviceId, cursor, servidor, erros).
@DataClassName('SyncStateRow')
class SyncStates extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

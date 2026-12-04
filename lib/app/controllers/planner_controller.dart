import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

// Parâmetros nomeados não podem usar campos privados como initializing formals.
// ignore_for_file: prefer_initializing_formals

import 'package:uuid/uuid.dart';

import '../../core/clock.dart';
import '../../core/date_only.dart';
import '../../domain/calendar/calendar_period.dart';
import '../../domain/calendar/event_recurrence.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/post_it_history.dart';
import '../../domain/repositories/post_it_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/usecases/ensure_event_completion.dart';
import '../../domain/usecases/ensure_recurring_rollover.dart';
import '../../domain/usecases/validate_post_it.dart';
import '../planner_view_mode.dart';
import '../settings_keys.dart';

/// Estado e ações da agenda e das preferências de visualização.
final class PlannerController extends ChangeNotifier {
  PlannerController({
    required PostItRepository postItRepository,
    required SettingsRepository settingsRepository,
    required Clock clock,
    ValidatePostIt validatePostIt = const ValidatePostIt(),
  }) : _postItRepository = postItRepository,
       _settingsRepository = settingsRepository,
       _clock = clock,
       _validatePostIt = validatePostIt,
       _selectedDate = DateOnly.fromDateTime(clock.now());

  final PostItRepository _postItRepository;
  final SettingsRepository _settingsRepository;
  final Clock _clock;
  final ValidatePostIt _validatePostIt;

  DateOnly _selectedDate;
  AgendaViewMode _portraitMode = AgendaViewMode.day;
  AgendaViewMode _landscapeMode = AgendaViewMode.week;

  /// Inícios transitórios das janelas ancoradas de 4 dias e 2 semanas.
  ///
  /// Ficam no controlador para que atalhos de teclado e a barra da agenda
  /// naveguem pela mesma janela visível, sem saltar semanas.
  DateOnly? _fourDayStart;
  DateOnly? _twoWeekStart;
  List<PostIt> _postIts = const [];
  bool _isLoading = true;
  bool _initialized = false;
  String? _error;

  /// Serializa mutações para evitar conflitos em arrastes/edições rápidos.
  Future<void> _mutationQueue = Future<void>.value();

  DateOnly get selectedDate => _selectedDate;
  DateOnly? get fourDayStart => _fourDayStart;
  DateOnly? get twoWeekStart => _twoWeekStart;

  void setFourDayStart(DateOnly? value) => _fourDayStart = value;
  void setTwoWeekStart(DateOnly? value) => _twoWeekStart = value;

  DateOnly get today => DateOnly.fromDateTime(_clock.now());
  AgendaViewMode get portraitMode => _portraitMode;
  AgendaViewMode get landscapeMode => _landscapeMode;
  List<PostIt> get postIts => List.unmodifiable(_postIts);
  bool get isLoading => _isLoading;
  String? get error => _error;

  AgendaViewMode modeFor(Orientation orientation) =>
      orientation == Orientation.landscape ? _landscapeMode : _portraitMode;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final settings = await _settingsRepository.loadAll();
      _selectedDate = _parseDate(settings[SettingsKeys.selectedDate]) ?? today;
      _portraitMode = _parseMode(
        settings[SettingsKeys.portraitMode],
        AgendaViewMode.day,
      );
      _landscapeMode = _parseMode(
        settings[SettingsKeys.landscapeMode],
        AgendaViewMode.week,
      );
      _postIts = await _postItRepository.loadAll();
      await _applyDailyMaintenance();
      _error = null;
    } on Object {
      _error = 'load_failed';
    } finally {
      _initialized = true;
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    try {
      _postIts = await _postItRepository.loadAll();
      await _applyDailyMaintenance();
      _error = null;
    } on Object {
      _error = 'load_failed';
    }
    notifyListeners();
  }

  Future<void> selectDate(DateOnly date) async {
    if (date == _selectedDate) return;
    _selectedDate = date;
    notifyListeners();
    await _settingsRepository.write(
      SettingsKeys.selectedDate,
      date.toIso8601String(),
    );
  }

  Future<void> goToToday() => selectDate(today);

  /// Avança um período relativo ao modo visível, mantendo a janela ancorada.
  Future<void> nextPeriod(AgendaViewMode mode) => _shiftPeriod(mode, 1);

  Future<void> previousPeriod(AgendaViewMode mode) => _shiftPeriod(mode, -1);

  Future<void> _shiftPeriod(AgendaViewMode mode, int direction) {
    switch (mode) {
      case AgendaViewMode.fourDays:
        final start = _fourDayStart ?? _selectedDate;
        _fourDayStart = start.addDays(4 * direction);
        return selectDate(_selectedDate.addDays(4 * direction));
      case AgendaViewMode.twoWeeks:
        final start = _twoWeekStart ?? _selectedDate.startOfWeek;
        _twoWeekStart = start.addDays(14 * direction);
        return selectDate(_selectedDate.addDays(14 * direction));
      case AgendaViewMode.day:
      case AgendaViewMode.week:
      case AgendaViewMode.month:
        return selectDate(shiftSelectedDate(_selectedDate, mode, direction));
    }
  }

  bool canDecreaseMode(Orientation orientation) {
    final modes = plannerModesFor(orientation);
    return modes.indexOf(modeFor(orientation)) > 0;
  }

  bool canIncreaseMode(Orientation orientation) {
    final modes = plannerModesFor(orientation);
    return modes.indexOf(modeFor(orientation)) < modes.length - 1;
  }

  /// Ajusta a quantidade de dias visíveis dentro dos modos da orientação.
  Future<void> cycleMode(int delta, Orientation orientation) async {
    final modes = plannerModesFor(orientation);
    final currentIndex = modes.indexOf(modeFor(orientation));
    final nextIndex = (currentIndex + delta).clamp(0, modes.length - 1);
    if (nextIndex == currentIndex) return;
    await setMode(modes[nextIndex], orientation);
  }

  Future<void> setMode(AgendaViewMode mode, Orientation orientation) async {
    if (orientation == Orientation.landscape) {
      if (_landscapeMode == mode) return;
      _landscapeMode = mode;
      _fourDayStart = null;
      _twoWeekStart = null;
      notifyListeners();
      await _settingsRepository.write(SettingsKeys.landscapeMode, mode.name);
    } else {
      if (_portraitMode == mode) return;
      _portraitMode = mode;
      _fourDayStart = null;
      _twoWeekStart = null;
      notifyListeners();
      await _settingsRepository.write(SettingsKeys.portraitMode, mode.name);
    }
  }

  /// Post-its ativos que cobrem [date] (eventos multi-dia e recorrências).
  List<PostIt> postItsOn(DateOnly date) {
    final occurrences = expandEventOccurrences(_postIts, from: date, to: date);
    return [
      for (final postIt in occurrences)
        if (_coversDate(postIt, date)) postIt,
    ];
  }

  List<PostIt> get undatedPostIts => [
    for (final postIt in _postIts)
      if (postIt.startDate == null) postIt,
  ];

  int countByStatus(PostItStatus status) =>
      _postIts.where((postIt) => postIt.status == status).length;

  /// TO-DO recorrente pendente adiado para uma data futura.
  bool isPostponed(PostIt postIt) => postIt.isPostponedOn(today);

  /// Avança TO-DOs recorrentes pendentes conforme a data local atual.
  ///
  /// Idempotente; chamado na inicialização, no retorno do app e antes de
  /// operações relevantes. Não depende de timers.
  Future<void> ensureRecurringRollover() {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      notifyListeners();
    });
  }

  /// Hook do ciclo de vida (`AppLifecycleState.resumed`).
  Future<void> handleAppResumed() => ensureRecurringRollover();

  Future<void> setPostItStatus(
    PostIt postIt,
    PostItStatus status, {
    bool clearOccurrenceStatuses = false,
  }) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(postIt.id);
      if (current == null || current.status == status) return;
      if (current.isHighlight) {
        throw StateError('Feito não pode ser concluído ou cancelado.');
      }

      final now = _clock.now().toUtc();
      var updated = current.copyWith(
        status: status,
        updatedAt: now,
        occurrenceStatuses: clearOccurrenceStatuses
            ? const {}
            : current.occurrenceStatuses,
      );
      if (current.type == PostItType.recurringTodo &&
          status == PostItStatus.active) {
        final start = current.startDate;
        if (start == null || start.isBefore(today)) {
          updated = updated.copyWith(startDate: today, lastRolloverAt: now);
        }
      }

      await _postItRepository.save(
        updated,
        history: _history(
          updated.id,
          PostItHistoryAction.statusChanged,
          now,
          fromValue: current.status.name,
          toValue: status.name,
        ),
      );
      await _reload();
    });
  }

  /// Conclui/cancela apenas uma ocorrência de um evento recorrente.
  Future<void> setEventOccurrenceStatus(
    PostIt postIt,
    DateOnly occurrenceStart,
    PostItStatus status,
  ) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(postIt.id);
      if (current == null ||
          !current.isRecurringSeries ||
          current.isHighlight) {
        return;
      }
      final previous = current.statusOn(occurrenceStart);
      if (previous == status) return;

      final statuses = Map<DateOnly, PostItStatus>.from(
        current.occurrenceStatuses,
      );
      if (status == PostItStatus.active) {
        statuses.remove(occurrenceStart);
      } else {
        statuses[occurrenceStart] = status;
      }
      final now = _clock.now().toUtc();
      final updated = current.copyWith(
        occurrenceStatuses: statuses,
        updatedAt: now,
      );
      await _postItRepository.save(
        updated,
        history: _history(
          current.id,
          PostItHistoryAction.statusChanged,
          now,
          fromValue: '$previous@${occurrenceStart.toIso8601String()}',
          toValue: '$status@${occurrenceStart.toIso8601String()}',
        ),
      );
      await _reload();
    });
  }

  /// Vincula uma nota completa (referência viva) ao post-it.
  Future<void> linkNote(PostIt postIt, Note note) {
    return _exclusive(() async {
      final current = _findCurrent(postIt.id);
      if (current == null) return;
      final now = _clock.now().toUtc();
      final updated = current.copyWith(
        noteId: note.id,
        noteExcerpt: null,
        updatedAt: now,
      );
      await _postItRepository.save(
        updated,
        history: _history(
          updated.id,
          PostItHistoryAction.noteLinked,
          now,
          fromValue: current.noteId,
          toValue: note.id,
        ),
      );
      await _reload();
    });
  }

  /// Remove o vínculo vivo; um snapshot eventual é preservado.
  Future<void> unlinkNote(PostIt postIt) {
    return _exclusive(() async {
      final current = _findCurrent(postIt.id);
      if (current == null || current.noteId == null) return;
      final now = _clock.now().toUtc();
      final updated = current.copyWith(noteId: null, updatedAt: now);
      await _postItRepository.save(
        updated,
        history: _history(
          updated.id,
          PostItHistoryAction.noteUnlinked,
          now,
          fromValue: current.noteId,
        ),
      );
      await _reload();
    });
  }

  /// Atualiza somente as tags associadas, preservando os demais campos.
  Future<void> setPostItTags(PostIt postIt, List<String> tagIds) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(postIt.id) ?? postIt;
      final normalized = _normalizeTagIds(tagIds);
      if (listEquals(current.tagIds, normalized)) return;
      final updated = current.copyWith(
        tagIds: normalized,
        updatedAt: _clock.now().toUtc(),
      );
      await _postItRepository.save(updated);
      await _reload();
    });
  }

  /// Valida e persiste a criação/edição de um post-it já montado.
  Future<void> savePostIt(PostIt postIt) => _exclusive(() async {
    _validatePostIt(postIt);
    await _postItRepository.save(
      postIt,
      history: _history(
        postIt.id,
        PostItHistoryAction.created,
        postIt.updatedAt,
      ),
    );
    await _reload();
  });

  /// Cria tarefa, evento ou recorrente, com validação e ordem no fim do dia.
  Future<PostIt> createPostIt({
    required String title,
    required PostItType type,
    bool isHighlight = false,
    String? details,
    DateOnly? startDate,
    DateOnly? endDate,
    EventRecurrence recurrence = EventRecurrence.none,
    int recurrenceInterval = 1,
    DateOnly? recurrenceEndDate,
    int? timeMinutes,
    int? reminderMinutes,
    List<String> tagIds = const [],
    String? noteId,
    String? noteExcerpt,
    String? sourceNoteId,
  }) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final now = _clock.now().toUtc();
      final highlight = type == PostItType.event && isHighlight;
      final resolvedStart = type == PostItType.recurringTodo
          ? _initialRecurringDate(startDate)
          : (highlight ? (startDate ?? today) : startDate);
      final effectiveRecurrence = type == PostItType.recurringTodo || highlight
          ? EventRecurrence.none
          : recurrence;
      final normalizedTime = type == PostItType.recurringTodo
          ? null
          : _normalizeTime(timeMinutes);
      final postIt = PostIt(
        id: const Uuid().v4(),
        title: title.trim(),
        type: type,
        status: PostItStatus.active,
        isHighlight: highlight,
        details: _normalizeDetails(details),
        noteId: noteId,
        noteExcerpt: noteId == null ? _normalizeDetails(noteExcerpt) : null,
        sourceNoteId: noteId == null ? sourceNoteId : null,
        startDate: resolvedStart,
        endDate: highlight
            ? null
            : _normalizeEndDate(type, resolvedStart, endDate),
        recurrence: effectiveRecurrence,
        recurrenceInterval: _normalizeRecurrenceInterval(
          effectiveRecurrence,
          recurrenceInterval,
        ),
        recurrenceEndDate: highlight
            ? null
            : _normalizeRecurrenceEnd(
                effectiveRecurrence,
                resolvedStart,
                recurrenceEndDate,
              ),
        timeMinutes: normalizedTime,
        reminderMinutes: normalizedTime == null
            ? null
            : _normalizeReminder(reminderMinutes),
        tagIds: highlight ? const [] : _normalizeTagIds(tagIds),
        sortOrder: _nextOrderFor(resolvedStart),
        lastRolloverAt: type == PostItType.recurringTodo ? now : null,
        createdAt: now,
        updatedAt: now,
      );
      _validatePostIt(postIt);
      await _postItRepository.save(
        postIt,
        history: _history(postIt.id, PostItHistoryAction.created, now),
      );
      await _reload();
      return postIt;
    });
  }

  /// Atualiza campos editáveis preservando id, estado, nota e histórico.
  Future<void> updatePostIt(
    PostIt existing, {
    required String title,
    required PostItType type,
    bool isHighlight = false,
    String? details,
    DateOnly? startDate,
    DateOnly? endDate,
    EventRecurrence recurrence = EventRecurrence.none,
    int recurrenceInterval = 1,
    DateOnly? recurrenceEndDate,
    int? timeMinutes,
    int? reminderMinutes,
    List<String> tagIds = const [],
  }) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(existing.id) ?? existing;
      final effectiveType = current.isRecurring ? current.type : type;
      final highlight = effectiveType == PostItType.event && isHighlight;
      final effectiveStart = current.isRecurring
          ? current.startDate
          : (highlight ? (current.startDate ?? startDate ?? today) : startDate);
      final effectiveRecurrence =
          effectiveType == PostItType.recurringTodo || highlight
          ? EventRecurrence.none
          : recurrence;
      final dateChanged =
          current.startDate?.toIso8601String() !=
          effectiveStart?.toIso8601String();
      final normalizedTime = effectiveType == PostItType.recurringTodo
          ? current.timeMinutes
          : _normalizeTime(timeMinutes);
      final now = _clock.now().toUtc();
      final updated = current.copyWith(
        title: title.trim(),
        type: effectiveType,
        status: highlight ? PostItStatus.active : current.status,
        isHighlight: highlight,
        details: _normalizeDetails(details),
        startDate: effectiveStart,
        endDate: highlight
            ? null
            : _normalizeEndDate(effectiveType, effectiveStart, endDate),
        recurrence: effectiveRecurrence,
        recurrenceInterval: _normalizeRecurrenceInterval(
          effectiveRecurrence,
          recurrenceInterval,
        ),
        recurrenceEndDate: highlight
            ? null
            : _normalizeRecurrenceEnd(
                effectiveRecurrence,
                effectiveStart,
                recurrenceEndDate,
              ),
        timeMinutes: normalizedTime,
        reminderMinutes: effectiveType == PostItType.recurringTodo
            ? current.reminderMinutes
            : (normalizedTime == null
                  ? null
                  : _normalizeReminder(reminderMinutes)),
        tagIds: highlight ? const [] : _normalizeTagIds(tagIds),
        sortOrder: dateChanged && effectiveType != PostItType.event
            ? _nextOrderFor(effectiveStart)
            : current.sortOrder,
        updatedAt: now,
      );

      _validatePostIt(updated);
      await _postItRepository.save(
        updated,
        history: _history(
          updated.id,
          PostItHistoryAction.updated,
          now,
          fromValue: current.title,
          toValue: updated.title,
        ),
      );
      await _reload();
    });
  }

  /// Exclusão definitiva lógica: apaga da agenda, preserva registro e histórico.
  Future<void> deletePostIt(PostIt postIt) {
    return _exclusive(() async {
      final now = _clock.now().toUtc();
      await _postItRepository.softDelete(
        id: postIt.id,
        deletedAt: now,
        history: _history(postIt.id, PostItHistoryAction.deleted, now),
      );
      await _reload();
    });
  }

  /// Desfaz uma exclusão lógica restaurando o registro e registrando histórico.
  Future<void> restorePostIt(PostIt postIt) {
    return _exclusive(() async {
      final now = _clock.now().toUtc();
      final restored = postIt.copyWith(deletedAt: null, updatedAt: now);
      await _postItRepository.save(
        restored,
        history: _history(restored.id, PostItHistoryAction.restored, now),
      );
      await _reload();
    });
  }

  /// Move um post-it para [targetDate]; eventos mantêm a duração.
  Future<void> movePostIt(
    PostIt postIt,
    DateOnly targetDate, {
    int? targetIndex,
  }) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(postIt.id);
      if (current == null) return;

      final today = this.today;
      var target = targetDate;
      var postponed = false;
      if (current.isRecurring) {
        if (target.isBefore(today)) target = today;
        postponed = target.isAfter(today);
      }

      final sourceDate = current.startDate;
      if (current.isEvent) {
        if (sourceDate != null && sourceDate.isSameDay(target)) return;
      } else if (sourceDate != null &&
          sourceDate.isSameDay(target) &&
          targetIndex == null) {
        return;
      }

      final now = _clock.now().toUtc();
      final moved = _movedCopy(current, target, now);
      final updates = <PostIt>[];
      final history = <PostItHistoryEntry>[
        _history(
          current.id,
          postponed
              ? PostItHistoryAction.manualPostponed
              : PostItHistoryAction.moved,
          now,
          fromValue: sourceDate?.toIso8601String(),
          toValue: target.toIso8601String(),
        ),
      ];

      if (current.isEvent) {
        updates.add(moved);
      } else {
        final targetItems = _sortedDayItems(target)
            .where((item) => item.id != current.id)
            .toList();
        final insertion = (targetIndex ?? targetItems.length).clamp(
          0,
          targetItems.length,
        );
        targetItems.insert(insertion, moved);
        updates.addAll(_reindex(targetItems, now));

        if (sourceDate != null && !sourceDate.isSameDay(target)) {
          final sourceItems = _sortedDayItems(sourceDate)
              .where((item) => item.id != current.id)
              .toList();
          updates.addAll(_reindex(sourceItems, now));
        }
      }

      // Atualiza a UI antes da persistência para o cartão não voltar à posição
      // antiga por alguns milissegundos após soltar o arraste.
      final previous = _postIts;
      _postIts = _withUpdates(updates);
      notifyListeners();
      try {
        await _postItRepository.saveBatch(updates, history: history);
      } on Object {
        _postIts = previous;
        notifyListeners();
        rethrow;
      }
      await _reload();
    });
  }

  /// Move uma ocorrência e corta a série a partir dela.
  ///
  /// A série original termina no dia anterior à ocorrência escolhida; um novo
  /// segmento começa em [newStart] e mantém o mesmo [PostIt.seriesId], regra de
  /// recorrência, término e estados futuros remapeados por índice.
  Future<PostIt?> splitRecurringEvent(PostIt occurrence, DateOnly newStart) {
    return _exclusive(() async {
      await _applyDailyMaintenance();
      final current = _findCurrent(occurrence.id);
      final occurrenceStart = occurrence.startDate;
      if (current == null ||
          occurrenceStart == null ||
          !current.isRecurringSeries ||
          current.isHighlight ||
          current.status != PostItStatus.active) {
        return null;
      }
      if (newStart.isSameDay(occurrenceStart)) return current;
      if (newStart.isBefore(occurrenceStart)) return null;
      final recurrenceEnd = current.recurrenceEndDate;
      if (recurrenceEnd != null && newStart.isAfter(recurrenceEnd)) {
        return null;
      }

      final now = _clock.now().toUtc();
      final rootId = current.effectiveSeriesId;
      final duration = current.durationInDays.clamp(1, 3660);
      final newEndDate = duration > 1 ? newStart.addDays(duration - 1) : null;

      if (current.startDate != null &&
          occurrenceStart.isSameDay(current.startDate!)) {
        final statuses = _remapStatuses(
          current,
          fromBase: current.startDate!,
          toBase: newStart,
        );
        final moved = current.copyWith(
          startDate: newStart,
          endDate: newEndDate,
          seriesId: current.seriesId,
          occurrenceStatuses: statuses,
          updatedAt: now,
        );
        await _postItRepository.save(
          moved,
          history: _history(
            current.id,
            PostItHistoryAction.moved,
            now,
            fromValue: current.startDate?.toIso8601String(),
            toValue: newStart.toIso8601String(),
          ),
        );
        await _reload();
        await selectDate(newStart);
        return moved;
      }

      final oldStatuses = <DateOnly, PostItStatus>{
        for (final entry in current.occurrenceStatuses.entries)
          if (entry.key.isBefore(occurrenceStart)) entry.key: entry.value,
      };
      final futureStatuses = <DateOnly, PostItStatus>{};
      for (final entry in current.occurrenceStatuses.entries) {
        if (entry.key.isBefore(occurrenceStart)) continue;
        final index = occurrenceIndexFor(
          current.recurrence,
          current.startDate!,
          entry.key,
          current.safeRecurrenceInterval,
        );
        final mapped = occurrenceStartFor(
          current.recurrence,
          newStart,
          current.safeRecurrenceInterval,
          index,
        );
        if (recurrenceEnd != null && mapped.isAfter(recurrenceEnd)) continue;
        futureStatuses[mapped] = entry.value;
      }

      final head = current.copyWith(
        recurrenceEndDate: occurrenceStart.addDays(-1),
        seriesId: rootId,
        occurrenceStatuses: oldStatuses,
        updatedAt: now,
      );
      final segment = PostIt(
        id: const Uuid().v4(),
        title: current.title,
        type: current.type,
        status: current.status,
        isHighlight: current.isHighlight,
        details: current.details,
        noteId: current.noteId,
        noteExcerpt: current.noteExcerpt,
        sourceNoteId: current.sourceNoteId,
        startDate: newStart,
        endDate: newEndDate,
        recurrence: current.recurrence,
        recurrenceInterval: current.recurrenceInterval,
        recurrenceEndDate: current.recurrenceEndDate,
        seriesId: rootId,
        occurrenceStatuses: futureStatuses,
        timeMinutes: current.timeMinutes,
        reminderMinutes: current.reminderMinutes,
        tagIds: current.tagIds,
        sortOrder: current.sortOrder,
        createdAt: now,
        updatedAt: now,
      );

      final previous = _postIts;
      _postIts = [..._postIts, segment];
      notifyListeners();
      try {
        await _postItRepository.saveBatch(
          [head, segment],
          history: [
            _history(
              current.id,
              PostItHistoryAction.seriesSplit,
              now,
              fromValue: occurrenceStart.toIso8601String(),
              toValue: '${segment.id}@${newStart.toIso8601String()}',
            ),
            _history(
              segment.id,
              PostItHistoryAction.seriesSplit,
              now,
              fromValue: '${current.id}@${occurrenceStart.toIso8601String()}',
              toValue: newStart.toIso8601String(),
            ),
          ],
        );
      } on Object {
        _postIts = previous;
        notifyListeners();
        rethrow;
      }
      await _reload();
      await selectDate(newStart);
      return segment;
    });
  }

  Map<DateOnly, PostItStatus> _remapStatuses(
    PostIt series, {
    required DateOnly fromBase,
    required DateOnly toBase,
  }) {
    final result = <DateOnly, PostItStatus>{};
    final recurrenceEnd = series.recurrenceEndDate;
    for (final entry in series.occurrenceStatuses.entries) {
      final index = occurrenceIndexFor(
        series.recurrence,
        fromBase,
        entry.key,
        series.safeRecurrenceInterval,
      );
      final mapped = occurrenceStartFor(
        series.recurrence,
        toBase,
        series.safeRecurrenceInterval,
        index,
      );
      if (recurrenceEnd != null && mapped.isAfter(recurrenceEnd)) continue;
      result[mapped] = entry.value;
    }
    return result;
  }

  /// Redimensiona um evento, ajustando início e/ou fim.
  Future<void> resizeEvent(
    PostIt postIt, {
    required DateOnly startDate,
    required DateOnly endDate,
  }) {
    return _exclusive(() async {
      final current = _findCurrent(postIt.id) ?? postIt;
      if (!current.isEvent) {
        throw ArgumentError('Somente eventos podem ser redimensionados.');
      }
      if (current.isHighlight) {
        throw StateError('Feito não pode ter duração alterada.');
      }
      final normalizedEnd = endDate.isBefore(startDate) ? startDate : endDate;
      final updated = current.copyWith(
        startDate: startDate,
        endDate: normalizedEnd.isSameDay(startDate) ? null : normalizedEnd,
        updatedAt: _clock.now().toUtc(),
      );

      _validatePostIt(updated);
      final previous = _postIts;
      _postIts = _withUpdates([updated]);
      notifyListeners();
      try {
        await _postItRepository.save(
          updated,
          history: _history(
            updated.id,
            PostItHistoryAction.resized,
            updated.updatedAt,
            fromValue: _rangeLabel(current),
            toValue: _rangeLabel(updated),
          ),
        );
      } on Object {
        _postIts = previous;
        notifyListeners();
        rethrow;
      }
      await _reload();
    });
  }

  /// Reposiciona um post-it dentro do dia (índice zero-based).
  Future<void> reorderPostIt(PostIt postIt, int newIndex) {
    return _exclusive(() async {
      final current = _findCurrent(postIt.id);
      final date = current?.startDate;
      if (current == null || current.isEvent || date == null) {
        return;
      }

      final items = _sortedDayItems(date);
      final from = items.indexWhere((item) => item.id == current.id);
      if (from < 0) return;
      final to = newIndex.clamp(0, items.length - 1);
      if (from == to) return;

      final moved = items.removeAt(from);
      items.insert(to, moved);
      await _postItRepository.saveBatch(
        _reindex(items, _clock.now().toUtc()),
        history: [
          _history(
            current.id,
            PostItHistoryAction.reordered,
            _clock.now().toUtc(),
            fromValue: '$from',
            toValue: '$to',
          ),
        ],
      );
      await _reload();
    });
  }

  Future<void> movePostItUp(PostIt postIt) =>
      reorderPostIt(postIt, _indexInDay(postIt) - 1);

  Future<void> movePostItDown(PostIt postIt) =>
      reorderPostIt(postIt, _indexInDay(postIt) + 1);

  bool canMovePostItUp(PostIt postIt) =>
      !postIt.isEvent && postIt.startDate != null && _indexInDay(postIt) > 0;

  bool canMovePostItDown(PostIt postIt) {
    if (postIt.isEvent || postIt.startDate == null) return false;
    final index = _indexInDay(postIt);
    return index >= 0 && index < _sortedDayItems(postIt.startDate!).length - 1;
  }

  List<PostIt> _withUpdates(List<PostIt> updates) {
    final byId = {for (final postIt in updates) postIt.id: postIt};
    return [for (final postIt in _postIts) byId[postIt.id] ?? postIt];
  }

  Future<void> _reload() async {
    _postIts = await _postItRepository.loadAll();
    _error = null;
    notifyListeners();
  }

  Future<void> _applyDailyMaintenance() async {
    final now = _clock.now().toUtc();
    final today = this.today;
    final rollover = const EnsureRecurringRollover()(
      postIts: _postIts,
      today: today,
      now: now,
      idGenerator: () => const Uuid().v4(),
    );
    final completion = const EnsureEventCompletion()(
      postIts: _postIts,
      today: today,
      now: now,
      idGenerator: () => const Uuid().v4(),
    );
    final updates = [...rollover.updates, ...completion.updates];
    if (updates.isEmpty) return;

    await _postItRepository.saveBatch(
      updates,
      history: [...rollover.history, ...completion.history],
    );
    _postIts = await _postItRepository.loadAll();
  }

  DateOnly _initialRecurringDate(DateOnly? startDate) {
    final today = this.today;
    if (startDate == null || startDate.isBefore(today)) return today;
    return startDate;
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _mutationQueue.then((_) => action());
    _mutationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  PostIt? _findCurrent(String id) {
    for (final postIt in _postIts) {
      if (postIt.id == id) return postIt;
    }
    return null;
  }

  /// Estado atual de um post-it pelo ID (para telas abertas).
  PostIt? postItById(String id) => _findCurrent(id);

  List<PostIt> _sortedDayItems(DateOnly date) {
    final items = [
      for (final postIt in _postIts)
        if (!postIt.isEvent &&
            postIt.startDate != null &&
            postIt.startDate!.isSameDay(date))
          postIt,
    ];
    items.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      final byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
    return items;
  }

  int _indexInDay(PostIt postIt) {
    final date = postIt.startDate;
    if (date == null) return -1;
    return _sortedDayItems(date).indexWhere((item) => item.id == postIt.id);
  }

  int _nextOrderFor(DateOnly? date) {
    if (date == null) {
      final undated = [
        for (final postIt in _postIts)
          if (postIt.startDate == null && !postIt.isEvent) postIt,
      ];
      if (undated.isEmpty) return 0;
      return undated
              .map((postIt) => postIt.sortOrder)
              .reduce((a, b) => a > b ? a : b) +
          1;
    }
    final items = _sortedDayItems(date);
    if (items.isEmpty) return 0;
    return items.last.sortOrder + 1;
  }

  List<PostIt> _reindex(List<PostIt> items, DateTime now) {
    return [
      for (var index = 0; index < items.length; index++)
        items[index].sortOrder == index
            ? items[index]
            : items[index].copyWith(sortOrder: index, updatedAt: now),
    ];
  }

  PostIt _movedCopy(PostIt postIt, DateOnly targetDate, DateTime now) {
    if (!postIt.isEvent) {
      return postIt.copyWith(
        startDate: targetDate,
        endDate: null,
        updatedAt: now,
      );
    }
    return postIt.copyWith(
      startDate: targetDate,
      endDate: postIt.endDate == null
          ? null
          : targetDate.addDays(postIt.durationInDays - 1),
      updatedAt: now,
    );
  }

  static DateOnly? _normalizeEndDate(
    PostItType type,
    DateOnly? startDate,
    DateOnly? endDate,
  ) {
    if (type != PostItType.event || endDate == null) return null;
    if (startDate == null) return endDate;
    return endDate.isSameDay(startDate) ? null : endDate;
  }

  static DateOnly? _normalizeRecurrenceEnd(
    EventRecurrence recurrence,
    DateOnly? startDate,
    DateOnly? endDate,
  ) {
    if (recurrence == EventRecurrence.none || endDate == null) return null;
    if (startDate != null && endDate.isBefore(startDate)) return startDate;
    return endDate;
  }

  static int _normalizeRecurrenceInterval(
    EventRecurrence recurrence,
    int value,
  ) {
    return switch (recurrence) {
      EventRecurrence.none ||
      EventRecurrence.daily ||
      EventRecurrence.yearly => 1,
      EventRecurrence.weekly => value.clamp(1, 52),
      EventRecurrence.monthly => value.clamp(1, 24),
    };
  }

  static int? _normalizeTime(int? value) {
    if (value == null || value < 0 || value >= 24 * 60) return null;
    return value;
  }

  static int? _normalizeReminder(int? value) {
    if (value == null || value < 0 || value > 7 * 24 * 60) return null;
    return value;
  }

  static List<String> _normalizeTagIds(List<String> values) {
    final seen = <String>{};
    return [
      for (final value in values)
        if (value.isNotEmpty && seen.add(value)) value,
    ];
  }

  /// Remove uma tag de todos os post-its ao excluí-la.
  Future<void> removeTagFromAll(String tagId) {
    return _exclusive(() async {
      final updates = <PostIt>[
        for (final postIt in _postIts)
          if (postIt.tagIds.contains(tagId))
            postIt.copyWith(
              tagIds: [
                for (final id in postIt.tagIds)
                  if (id != tagId) id,
              ],
              updatedAt: _clock.now().toUtc(),
            ),
      ];
      if (updates.isEmpty) return;
      await _postItRepository.saveBatch(updates);
      await _reload();
    });
  }

  static String? _normalizeDetails(String? details) {
    final trimmed = details?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static String _rangeLabel(PostIt postIt) {
    final start = postIt.startDate?.toIso8601String() ?? '';
    final end = postIt.effectiveEndDate?.toIso8601String() ?? '';
    return '$start|$end';
  }

  static PostItHistoryEntry _history(
    String postItId,
    PostItHistoryAction action,
    DateTime at, {
    String? fromValue,
    String? toValue,
  }) => PostItHistoryEntry(
    id: const Uuid().v4(),
    postItId: postItId,
    action: action,
    fromValue: fromValue,
    toValue: toValue,
    createdAt: at,
  );

  static bool _coversDate(PostIt postIt, DateOnly date) {
    final start = postIt.startDate;
    if (start == null) return false;
    final end = postIt.effectiveEndDate ?? start;
    return !date.isBefore(start) && !date.isAfter(end);
  }

  static DateOnly? _parseDate(String? value) {
    if (value == null) return null;
    try {
      return DateOnly.parse(value);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  static AgendaViewMode _parseMode(String? value, AgendaViewMode fallback) =>
      AgendaViewModeX.fromStorage(value) ?? fallback;
}

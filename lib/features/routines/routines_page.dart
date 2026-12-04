import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../app/app_strings.dart';
import '../../app/controllers/routines_controller.dart';
import '../../core/date_formatting.dart';
import '../../core/date_only.dart';
import '../../core/platform_support.dart';
import '../../domain/entities/routine.dart';
import '../shared/desktop_context_menu.dart';
import '../shared/empty_state.dart';
import '../shared/hold_to_delete_button.dart';
import '../shared/keyboard_navigation.dart';
import '../shared/reorder_helpers.dart';
import 'routine_dashboard_page.dart';
import 'routine_delete_dialog.dart';
import 'routine_editor_page.dart';
import 'routine_reminders_page.dart';

enum _RoutineContextAction { edit, reminders, delete }

enum _RoutineItemContextAction { toggle, delete }

class _RoutineTarget {
  const _RoutineTarget(this.routine, {this.item});

  final Routine routine;
  final RoutineItem? item;
}

/// Rotinas semanais com conclusão independente por data.
///
/// A tela usa a mesma linguagem da Agenda: barra temporal, dias em destaque e
/// cartões coloridos. A data selecionada pode ser trocada por gesto horizontal,
/// sem perder os controles visuais.
class RoutinesPage extends StatefulWidget {
  const RoutinesPage({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  State<RoutinesPage> createState() => _RoutinesPageState();
}

class _RoutinesPageState extends State<RoutinesPage> {
  DateOnly? _selectedDate;
  int _pageDirection = 1;
  final Set<String> _expandedRoutines = {};
  final ScrollController _listController = ScrollController();
  final GlobalKey _selectionKey = GlobalKey();
  String? _selectedRoutineId;
  String? _selectedItemId;

  @override
  void dispose() {
    _listController.dispose();
    super.dispose();
  }

  List<_RoutineTarget> _targets(RoutinesController controller, DateOnly date) {
    return [
      for (final routine in controller.routinesOn(date)) ...[
        _RoutineTarget(routine),
        if (_expandedRoutines.contains(routine.id))
          for (final item in routine.items) _RoutineTarget(routine, item: item),
      ],
    ];
  }

  int _targetIndex(List<_RoutineTarget> targets) {
    if (_selectedRoutineId == null) return -1;
    return targets.indexWhere(
      (target) =>
          target.routine.id == _selectedRoutineId &&
          target.item?.id == _selectedItemId,
    );
  }

  void _selectTarget(_RoutineTarget target) {
    setState(() {
      _selectedRoutineId = target.routine.id;
      _selectedItemId = target.item?.id;
    });
    revealSelection(_selectionKey);
  }

  KeyEventResult _handleKey(
    BuildContext context,
    KeyEvent event,
    List<_RoutineTarget> targets,
  ) {
    if (isTextEditingFocused) return KeyEventResult.ignored;
    final index = _targetIndex(targets);
    final selected = index >= 0 ? targets[index] : null;

    if (isMenuKey(event)) {
      if (targets.isEmpty) return KeyEventResult.ignored;
      final target = selected ?? targets.first;
      _selectTarget(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openMenuAtSelection(context, target);
      });
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final plain =
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
    if (plain &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight)) {
      setState(() {
        _selectedRoutineId = null;
        _selectedItemId = null;
      });
      _shiftDay(event.logicalKey == LogicalKeyboardKey.arrowLeft ? -1 : 1);
      return KeyEventResult.handled;
    }

    final delta = listMoveDelta(event);
    if (delta != null) {
      if (targets.isEmpty) return KeyEventResult.ignored;
      final next = index < 0
          ? (delta > 0 ? 0 : targets.length - 1)
          : (index + delta).clamp(0, targets.length - 1);
      _selectTarget(targets[next]);
      return KeyEventResult.handled;
    }

    if (plain && event.logicalKey == LogicalKeyboardKey.keyP) {
      _openDashboard();
      return KeyEventResult.handled;
    }
    if (plain && event.logicalKey == LogicalKeyboardKey.keyN) {
      _openEditor();
      return KeyEventResult.handled;
    }
    if (selected == null) return KeyEventResult.ignored;

    final controller = AppScope.of(context).routines;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() {
        if (_selectedItemId != null) {
          _selectedItemId = null;
        } else {
          _selectedRoutineId = null;
        }
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (selected.item == null) _toggleExpanded(selected.routine);
      return KeyEventResult.handled;
    }
    if (selected.item == null) {
      if (plain && event.logicalKey == LogicalKeyboardKey.keyE) {
        _openEditor(selected.routine);
        return KeyEventResult.handled;
      }
      if (plain && event.logicalKey == LogicalKeyboardKey.delete) {
        _deleteSelected(context, targets, index);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final item = selected.item!;
    if (plain && event.logicalKey == LogicalKeyboardKey.space) {
      controller.toggleCompletion(item, _date);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete) {
      controller.removeItem(selected.routine, item);
      setState(() => _selectedItemId = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _deleteSelected(
    BuildContext context,
    List<_RoutineTarget> targets,
    int index,
  ) async {
    await _delete(targets[index].routine);
    if (!mounted) return;
    setState(() {
      _selectedRoutineId = null;
      _selectedItemId = null;
    });
  }

  void _openMenuAtSelection(BuildContext context, _RoutineTarget target) {
    final box = _selectionKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final position = box.localToGlobal(box.size.center(Offset.zero));
    final item = target.item;
    if (item == null) {
      _showRoutineMenu(context, target.routine, position);
    } else {
      _showRoutineItemMenu(context, target.routine, item, position);
    }
  }

  Future<void> _showRoutineMenu(
    BuildContext context,
    Routine routine,
    Offset globalPosition,
  ) async {
    final action = await showDesktopContextMenu<_RoutineContextAction>(
      context,
      globalPosition: globalPosition,
      items: [
        PopupMenuItem(
          value: _RoutineContextAction.edit,
          child: Text(AppStrings.edit),
        ),
        PopupMenuItem(
          value: _RoutineContextAction.reminders,
          child: Text(AppStrings.reminders),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: _RoutineContextAction.delete,
          child: Text(AppStrings.delete),
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case _RoutineContextAction.edit:
        await _openEditor(routine);
      case _RoutineContextAction.reminders:
        await _openReminders(routine);
      case _RoutineContextAction.delete:
        await _delete(routine);
      case null:
        break;
    }
  }

  Future<void> _showRoutineItemMenu(
    BuildContext context,
    Routine routine,
    RoutineItem item,
    Offset globalPosition,
  ) async {
    final controller = AppScope.of(context).routines;
    final completed = item.isCompletedOn(_date);
    final action = await showDesktopContextMenu<_RoutineItemContextAction>(
      context,
      globalPosition: globalPosition,
      items: [
        PopupMenuItem(
          value: _RoutineItemContextAction.toggle,
          child: Text(
            completed
                ? AppStrings.statusReopenAction
                : AppStrings.statusDoneAction,
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _RoutineItemContextAction.delete,
          child: Text(AppStrings.delete),
        ),
      ],
    );
    switch (action) {
      case _RoutineItemContextAction.toggle:
        await controller.toggleCompletion(item, _date);
      case _RoutineItemContextAction.delete:
        await controller.removeItem(routine, item);
      case null:
        break;
    }
  }

  DateOnly get _date => _selectedDate ?? AppScope.of(context).planner.today;

  void _setDate(DateOnly date, int direction) {
    if (date == _date) return;
    setState(() {
      _pageDirection = direction;
      _selectedDate = date;
    });
  }

  void _shiftDay(int delta) {
    final next = _date.addDays(delta);
    _setDate(next, delta >= 0 ? 1 : -1);
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final dx = details.velocity.pixelsPerSecond.dx;
    if (dx.abs() < 220) return;
    _shiftDay(dx < 0 ? 1 : -1);
  }

  Future<void> _openEditor([Routine? routine]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RoutineEditorPage(existing: routine)),
    );
  }

  void _openDashboard() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const RoutineDashboardPage()),
    );
  }

  Future<void> _openReminders(Routine routine) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RoutineRemindersPage(routine: routine)),
    );
    if (mounted) await AppScope.of(context).routines.refresh();
  }

  Future<void> _delete(Routine routine) async {
    final controller = AppScope.of(context).routines;
    final keepHistory = await showRoutineDeleteDialog(
      context,
      historyCount: controller.executionCountFor(routine.id),
    );
    if (keepHistory == null || !mounted) return;
    await controller.deleteRoutine(routine, keepHistory: keepHistory);
  }

  void _toggleExpanded(Routine routine) {
    setState(() {
      if (!_expandedRoutines.add(routine.id)) {
        _expandedRoutines.remove(routine.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final routines = app.routines;
    final settings = app.settings;
    final today = app.planner.today;

    return ListenableBuilder(
      listenable: Listenable.merge([routines, settings]),
      builder: (context, _) {
        if (routines.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        final showHints = settings.showCalendarHints;
        final date = _selectedDate ?? today;
        final targets = _targets(routines, date);
        return Focus(
          focusNode: widget.focusNode,
          onKeyEvent: (_, event) => _handleKey(context, event, targets),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildToolbar(context, date, today),
              _buildWeekStrip(context, routines, date, today),
              const SizedBox(height: 4),
              Expanded(
                child: GestureDetector(
                  key: const Key('routine-swipe-area'),
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: _onHorizontalDragEnd,
                  child: AnimatedSwitcher(
                    duration:
                        settings.animationsEnabled &&
                            !MediaQuery.disableAnimationsOf(context)
                        ? const Duration(milliseconds: 260)
                        : Duration.zero,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final begin = Offset(0.055 * _pageDirection, 0);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: begin,
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey(date.toIso8601String()),
                      child: _buildDayBoard(
                        context,
                        routines,
                        date,
                        today,
                        showHints: showHints,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context, DateOnly date, DateOnly today) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Row(
        children: [
          IconButton(
            key: const Key('routine-previous-day'),
            tooltip: AppStrings.previousPeriod,
            onPressed: () => _shiftDay(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormats.fullDate(date),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  date == today
                      ? AppStrings.today
                      : DateFormats.monthYear(date),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('routine-next-day'),
            tooltip: AppStrings.nextPeriod,
            onPressed: () => _shiftDay(1),
            icon: const Icon(Icons.chevron_right),
          ),
          TextButton(
            key: const Key('routine-today'),
            onPressed: date == today
                ? null
                : () => _setDate(today, date.isAfter(today) ? -1 : 1),
            child: Text(AppStrings.today),
          ),
          IconButton(
            key: const Key('open-routine-dashboard'),
            tooltip: '${AppStrings.dashboard} (P)',
            onPressed: _openDashboard,
            icon: const Icon(Icons.insights_outlined),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStrip(
    BuildContext context,
    RoutinesController controller,
    DateOnly date,
    DateOnly today,
  ) {
    final start = date.startOfWeek;
    final days = [for (var i = 0; i < 7; i++) start.addDays(i)];
    return SizedBox(
      height: 84,
      child: Row(
        children: [
          for (final day in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _WeekDayCell(
                  key: Key('routine-day-${day.toIso8601String()}'),
                  date: day,
                  today: day == today,
                  selected: day == date,
                  total: _dayTotal(controller, day),
                  done: _dayDone(controller, day),
                  onTap: () => _setDate(day, day.isAfter(date) ? 1 : -1),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDayBoard(
    BuildContext context,
    RoutinesController controller,
    DateOnly date,
    DateOnly today, {
    required bool showHints,
  }) {
    final theme = Theme.of(context);
    final dayRoutines = controller.routinesOn(date);
    final total = _dayTotal(controller, date);
    final done = _dayDone(controller, date);

    return ListView(
      key: PageStorageKey<String>('routines-${date.toIso8601String()}'),
      controller: _listController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        Row(
          children: [
            Icon(
              date == today
                  ? Icons.today_outlined
                  : Icons.calendar_today_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppStrings.routineDaySummary(done, total),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (date == today)
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(AppStrings.today),
              ),
          ],
        ),
        if (showHints) ...[
          const SizedBox(height: 6),
          Text(
            AppStrings.routineSwipeHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AppStrings.keyboardHintRoutines,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (dayRoutines.isEmpty)
          EmptyState(
            icon: Icons.event_repeat_outlined,
            title: AppStrings.routineEmptyDay,
            message: AppStrings.routineEmpty,
          )
        else
          for (final routine in dayRoutines)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _RoutineCard(
                routine: routine,
                date: date,
                controller: controller,
                expanded: _expandedRoutines.contains(routine.id),
                showHints: showHints,
                selected: _selectedRoutineId == routine.id,
                selectedItemId: _selectedRoutineId == routine.id
                    ? _selectedItemId
                    : null,
                selectionKey: _selectionKey,
                onContextMenu: (position) =>
                    _showRoutineMenu(context, routine, position),
                onItemContextMenu: (item, position) =>
                    _showRoutineItemMenu(context, routine, item, position),
                onToggleExpanded: () => _toggleExpanded(routine),
                onEdit: () => _openEditor(routine),
                onReminders: () => _openReminders(routine),
                onDelete: () => _delete(routine),
              ),
            ),
      ],
    );
  }

  int _dayTotal(RoutinesController controller, DateOnly date) => controller
      .routinesOn(date)
      .fold(0, (total, routine) => total + routine.taskCount);

  int _dayDone(RoutinesController controller, DateOnly date) => controller
      .routinesOn(date)
      .fold(0, (total, routine) => total + routine.completedOn(date));
}

class _WeekDayCell extends StatelessWidget {
  const _WeekDayCell({
    super.key,
    required this.date,
    required this.today,
    required this.selected,
    required this.total,
    required this.done,
    required this.onTap,
  });

  final DateOnly date;
  final bool today;
  final bool selected;
  final int total;
  final int done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final complete = total > 0 && done == total;
    return Material(
      color: selected
          ? scheme.primaryContainer
          : scheme.surfaceContainerLow.withValues(alpha: 0.7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected
              ? scheme.primary
              : (today
                    ? scheme.primary.withValues(alpha: 0.55)
                    : scheme.outlineVariant.withValues(alpha: 0.5)),
          width: selected || today ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                AppStrings.weekdayShort(date.weekday),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${date.day}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? scheme.onPrimaryContainer : null,
                ),
              ),
              const SizedBox(height: 2),
              if (total == 0)
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    shape: BoxShape.circle,
                  ),
                )
              else
                Text(
                  complete ? '✓' : '$done/$total',
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: complete
                        ? scheme.primary
                        : (selected
                              ? scheme.onPrimaryContainer
                              : scheme.onSurfaceVariant),
                  ),
                ),
              if (today)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.routine,
    required this.date,
    required this.controller,
    required this.expanded,
    required this.showHints,
    required this.selected,
    required this.selectedItemId,
    required this.selectionKey,
    required this.onContextMenu,
    required this.onItemContextMenu,
    required this.onToggleExpanded,
    required this.onEdit,
    required this.onReminders,
    required this.onDelete,
  });

  final Routine routine;
  final DateOnly date;
  final RoutinesController controller;
  final bool expanded;
  final bool showHints;
  final bool selected;
  final String? selectedItemId;
  final GlobalKey selectionKey;
  final ValueChanged<Offset> onContextMenu;
  final void Function(RoutineItem item, Offset position) onItemContextMenu;
  final VoidCallback onToggleExpanded;
  final VoidCallback onEdit;
  final VoidCallback onReminders;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = routine.taskCount;
    final done = routine.completedOn(date);
    final progress = total == 0 ? 0.0 : done / total;
    final weekdays = [
      for (var day = 1; day <= 7; day++)
        if (routine.weekdays.contains(day)) AppStrings.weekdayShort(day),
    ].join(', ');
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return DesktopContextMenuRegion(
      key: selected && selectedItemId == null ? selectionKey : null,
      onOpen: onContextMenu,
      child: Material(
        color: scheme.secondaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? scheme.primary
                : scheme.onSecondaryContainer.withValues(alpha: 0.12),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('routine-${routine.id}'),
              onTap: onToggleExpanded,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 6, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.onSecondaryContainer.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.event_repeat_outlined,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            routine.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (weekdays.isNotEmpty) weekdays,
                              if (routine.details != null) routine.details!,
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSecondaryContainer.withValues(
                                alpha: 0.75,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4,
                                    backgroundColor: scheme.onSecondaryContainer
                                        .withValues(alpha: 0.18),
                                    color: scheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppStrings.routineProgress(done, total),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PopupMenuButton<String>(
                          key: Key('routine-menu-${routine.id}'),
                          tooltip: AppStrings.actions,
                          iconColor: scheme.onSecondaryContainer,
                          onSelected: (value) {
                            if (value == 'edit') onEdit();
                            if (value == 'reminders') onReminders();
                            if (value == 'delete') onDelete();
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(AppStrings.edit),
                            ),
                            PopupMenuItem(
                              value: 'reminders',
                              child: Text(AppStrings.reminders),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(AppStrings.delete),
                            ),
                          ],
                        ),
                        Icon(
                          expanded ? Icons.expand_less : Icons.expand_more,
                          color: scheme.onSecondaryContainer,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: motion,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(
                          height: 1,
                          color: scheme.onSecondaryContainer.withValues(
                            alpha: 0.18,
                          ),
                        ),
                        if (routine.mode == RoutineMode.simple) ...[
                          if (routine.items.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                AppStrings.routineNoItems,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            )
                          else
                            ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              proxyDecorator: reorderProxyDecorator,
                              itemCount: routine.items.length,
                              onReorderItem: (oldIndex, newIndex) => controller
                                  .reorderItems(routine, oldIndex, newIndex),
                              itemBuilder: (context, index) {
                                final item = routine.items[index];
                                return _RoutineItemRow(
                                  key: ValueKey(item.id),
                                  item: item,
                                  date: date,
                                  index: index,
                                  controller: controller,
                                  routine: routine,
                                  selected:
                                      selectedItemId != null &&
                                      selectedItemId == item.id,
                                  selectionKey: selectionKey,
                                  onContextMenu: (position) =>
                                      onItemContextMenu(item, position),
                                );
                              },
                            ),
                          if (showHints)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                              child: Text(
                                isDesktopTargetPlatform
                                    ? AppStrings.dragToReorderDesktop
                                    : AppStrings.dragToReorder,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSecondaryContainer.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                            ),
                        ] else if (routine.sections.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              AppStrings.routineNoItems,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final twoColumns = constraints.maxWidth >= 680;
                                final width = twoColumns
                                    ? (constraints.maxWidth - 10) / 2
                                    : constraints.maxWidth;
                                return Wrap(
                                  spacing: 10,
                                  children: [
                                    for (final section in routine.sections)
                                      SizedBox(
                                        width: width,
                                        child: _CompleteSectionView(
                                          key: ValueKey(section.id),
                                          routine: routine,
                                          section: section,
                                          date: date,
                                          controller: controller,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompleteSectionView extends StatelessWidget {
  const _CompleteSectionView({
    super.key,
    required this.routine,
    required this.section,
    required this.date,
    required this.controller,
  });

  final Routine routine;
  final RoutineSection section;
  final DateOnly date;
  final RoutinesController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final range = section.isConfigured
        ? '${DateFormats.clockTime(section.startMinutes!)} – '
              '${DateFormats.clockTime(section.endMinutes!)}'
        : AppStrings.routineSectionNoTime;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.view_agenda_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      section.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    range,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (section.intervals.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    AppStrings.routineSectionNoIntervals,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final interval in section.intervals)
                  _CompleteIntervalRow(
                    key: ValueKey(interval.id),
                    interval: interval,
                    date: date,
                    controller: controller,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompleteIntervalRow extends StatelessWidget {
  const _CompleteIntervalRow({
    super.key,
    required this.interval,
    required this.date,
    required this.controller,
  });

  final RoutineInterval interval;
  final DateOnly date;
  final RoutinesController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final completed = interval.isCompletedOn(date);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (interval.hasTask)
            Checkbox(
              key: Key(
                'routine-interval-${interval.id}-${date.toIso8601String()}',
              ),
              value: completed,
              onChanged: (_) =>
                  controller.toggleIntervalCompletion(interval, date),
            )
          else
            const SizedBox(width: 48),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${DateFormats.clockTime(interval.startMinutes)} – '
                    '${DateFormats.clockTime(interval.endMinutes)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    interval.hasTask
                        ? interval.title!
                        : AppStrings.routineNoTask,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: interval.hasTask
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: completed
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration: completed
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  if (interval.details != null)
                    Text(
                      interval.details!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutineItemRow extends StatelessWidget {
  const _RoutineItemRow({
    super.key,
    required this.item,
    required this.date,
    required this.index,
    required this.controller,
    required this.routine,
    required this.selected,
    required this.selectionKey,
    required this.onContextMenu,
  });

  final RoutineItem item;
  final DateOnly date;
  final int index;
  final RoutinesController controller;
  final Routine routine;
  final bool selected;
  final GlobalKey selectionKey;
  final ValueChanged<Offset> onContextMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final completed = item.isCompletedOn(date);
    return DesktopContextMenuRegion(
      key: selected ? selectionKey : null,
      onOpen: onContextMenu,
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.45)
            : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Checkbox(
              key: Key('routine-item-${item.id}-${date.toIso8601String()}'),
              value: completed,
              onChanged: (_) => controller.toggleCompletion(item, date),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: completed
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                        decoration: completed
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                    if (item.details != null)
                      Text(
                        item.details!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ReorderHandle(
              key: Key('routine-item-handle-${item.id}'),
              index: index,
            ),
            HoldToDeleteButton(
              key: Key('routine-item-delete-${item.id}'),
              semanticLabel: AppStrings.holdToDelete,
              onDelete: () => controller.removeItem(routine, item),
            ),
          ],
        ),
      ),
    );
  }
}

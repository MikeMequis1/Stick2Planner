import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../app/app_strings.dart';
import '../../app/controllers/planner_controller.dart';
import '../../core/date_formatting.dart';
import '../../domain/entities/post_it.dart';
import '../../domain/entities/tag.dart';
import '../../domain/usecases/inbox_items.dart';
import '../planner/widgets/post_it_context_menu.dart';
import '../planner/widgets/post_it_editor_sheet.dart';
import '../planner/widgets/post_it_navigation.dart';
import '../planner/widgets/post_it_presentation.dart';
import '../planner/widgets/post_it_tile.dart';
import '../shared/adaptive_modal.dart';
import '../shared/desktop_context_menu.dart';
import '../shared/desktop_dialog_shortcuts.dart';
import '../shared/empty_state.dart';
import '../shared/keyboard_navigation.dart';
import '../tags/tag_presentation.dart';
import '../tags/tags_page.dart';

enum _InboxFilter { all, active, done, cancelled, undated }

enum _InboxSort { date, updated, title }

enum _InboxMenuAction { openInAgenda, done, reopen, cancel }

enum _InboxContextAction { open, agenda, tags, done, reopen, cancel }

/// Repositório central de post-its, incluindo os sem data.
class InboxPage extends StatefulWidget {
  const InboxPage({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _listController = ScrollController();
  final GlobalKey _selectionKey = GlobalKey();

  _InboxFilter _filter = _InboxFilter.all;
  _InboxSort _sort = _InboxSort.date;
  String _query = '';
  bool _onlyHighlights = false;
  bool _onlyRecurring = false;
  final Set<String> _selectedTagIds = {};
  String? _selectedKey;

  @override
  void dispose() {
    _searchController.dispose();
    _listController.dispose();
    super.dispose();
  }

  String _itemKey(InboxItem item) => item.isOccurrence
      ? '${item.postIt.id}@${item.occurrenceDate!.toIso8601String()}'
      : item.postIt.id;

  int _selectedIndex(List<InboxItem> items) {
    final key = _selectedKey;
    if (key == null) return -1;
    return items.indexWhere((item) => _itemKey(item) == key);
  }

  void _moveSelection(List<InboxItem> items, int current, int delta) {
    if (items.isEmpty) return;
    final next = current < 0
        ? (delta > 0 ? 0 : items.length - 1)
        : (current + delta).clamp(0, items.length - 1);
    setState(() => _selectedKey = _itemKey(items[next]));
    revealSelection(_selectionKey);
  }

  KeyEventResult _handleKey(
    BuildContext context,
    KeyEvent event,
    List<InboxItem> items,
    PlannerController planner,
  ) {
    if (isTextEditingFocused) return KeyEventResult.ignored;
    final index = _selectedIndex(items);
    final selected = index >= 0 ? items[index] : null;

    if (isMenuKey(event)) {
      if (items.isEmpty) return KeyEventResult.ignored;
      final target = selected ?? items.first;
      setState(() => _selectedKey = _itemKey(target));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openMenuAtSelection(context, target);
      });
      return KeyEventResult.handled;
    }

    final delta = listMoveDelta(event);
    if (delta != null) {
      if (items.isEmpty) return KeyEventResult.ignored;
      _moveSelection(items, index, delta);
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent || selected == null) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final plain =
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _selectedKey = null);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _openDetails(context, planner, selected);
      return KeyEventResult.handled;
    }
    if (plain && key == LogicalKeyboardKey.keyE) {
      _editItem(context, planner, selected);
      return KeyEventResult.handled;
    }
    if (plain && key == LogicalKeyboardKey.space) {
      if (selected.postIt.isHighlight) return KeyEventResult.ignored;
      _setStatus(
        context,
        planner,
        selected,
        selected.postIt.status == PostItStatus.done
            ? PostItStatus.active
            : PostItStatus.done,
      );
      return KeyEventResult.handled;
    }
    if (plain && key == LogicalKeyboardKey.delete) {
      _deleteSelected(context, planner, items, index);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _editItem(
    BuildContext context,
    PlannerController planner,
    InboxItem item,
  ) {
    return showPostItEditorSheet(
      context,
      controller: planner,
      initialDate: item.postIt.startDate ?? planner.selectedDate,
      existing: item.postIt,
    );
  }

  Future<void> _deleteSelected(
    BuildContext context,
    PlannerController planner,
    List<InboxItem> items,
    int index,
  ) async {
    if (index < 0 || index >= items.length) return;
    final fallback = items.length > 1
        ? _itemKey(items[index == items.length - 1 ? index - 1 : index + 1])
        : null;
    final removed = await deletePostItWithConfirmation(
      context,
      planner,
      items[index].postIt,
    );
    if (!mounted || !removed) return;
    setState(() => _selectedKey = fallback);
  }

  void _openMenuAtSelection(BuildContext context, InboxItem item) {
    final box = _selectionKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _showItemMenu(
      context,
      item,
      box.localToGlobal(box.size.center(Offset.zero)),
    );
  }

  Future<void> _showItemMenu(
    BuildContext context,
    InboxItem item,
    Offset globalPosition,
  ) async {
    final planner = AppScope.of(context).planner;
    final postIt = item.postIt;
    final action = await showDesktopContextMenu<_InboxContextAction>(
      context,
      globalPosition: globalPosition,
      items: [
        PopupMenuItem(
          value: _InboxContextAction.open,
          key: const Key('inbox-context-open'),
          child: Text(AppStrings.showPostItDetails),
        ),
        if (!postIt.isHighlight)
          PopupMenuItem(
            value: _InboxContextAction.tags,
            key: const Key('inbox-context-tags'),
            child: Text(AppStrings.tagManage),
          ),
        if (postIt.startDate != null)
          PopupMenuItem(
            value: _InboxContextAction.agenda,
            key: const Key('inbox-context-agenda'),
            child: Text(AppStrings.openInAgenda),
          ),
        const PopupMenuDivider(),
        if (!postIt.isHighlight) ...[
          if (postIt.status == PostItStatus.active)
            PopupMenuItem(
              value: _InboxContextAction.done,
              key: const Key('inbox-context-done'),
              child: Text(AppStrings.statusDoneAction),
            )
          else
            PopupMenuItem(
              value: _InboxContextAction.reopen,
              key: const Key('inbox-context-reopen'),
              child: Text(AppStrings.statusReopenAction),
            ),
          if (postIt.status != PostItStatus.cancelled)
            PopupMenuItem(
              value: _InboxContextAction.cancel,
              key: const Key('inbox-context-cancel'),
              child: Text(AppStrings.statusCancelAction),
            ),
        ],
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case _InboxContextAction.open:
        _openDetails(context, planner, item);
      case _InboxContextAction.tags:
        _openTagSelector(context, planner, postIt);
      case _InboxContextAction.agenda:
        _openInAgenda(context, planner, item);
      case _InboxContextAction.done:
        _setStatus(context, planner, item, PostItStatus.done);
      case _InboxContextAction.reopen:
        _setStatus(context, planner, item, PostItStatus.active);
      case _InboxContextAction.cancel:
        _setStatus(context, planner, item, PostItStatus.cancelled);
      case null:
        break;
    }
  }

  List<InboxItem> _visibleItems(
    PlannerController planner,
    Set<String> selectedTagIds,
  ) {
    final query = _query.trim().toLowerCase();
    final items = inboxItems(postIts: planner.postIts, today: planner.today)
        .where((item) {
          final postIt = item.postIt;
          final matchesFilter = switch (_filter) {
            _InboxFilter.all => true,
            _InboxFilter.active => postIt.status == PostItStatus.active,
            _InboxFilter.done => postIt.status == PostItStatus.done,
            _InboxFilter.cancelled => postIt.status == PostItStatus.cancelled,
            _InboxFilter.undated => postIt.startDate == null,
          };
          if (!matchesFilter) return false;
          if (_onlyHighlights && !postIt.isHighlight) return false;
          if (_onlyRecurring &&
              !(item.isOccurrence ||
                  postIt.isRecurring ||
                  postIt.isRecurringSeries)) {
            return false;
          }
          if (selectedTagIds.isNotEmpty &&
              !postIt.tagIds.any(selectedTagIds.contains)) {
            return false;
          }
          if (query.isEmpty) return true;
          return postIt.title.toLowerCase().contains(query) ||
              (postIt.details?.toLowerCase().contains(query) ?? false) ||
              (postIt.noteExcerpt?.toLowerCase().contains(query) ?? false);
        })
        .toList();

    items.sort((a, b) {
      final first = a.postIt;
      final second = b.postIt;
      switch (_sort) {
        case _InboxSort.date:
          final aDate = first.startDate;
          final bDate = second.startDate;
          if (aDate == null && bDate == null) {
            return first.sortOrder.compareTo(second.sortOrder);
          }
          if (aDate == null) return 1;
          if (bDate == null) return -1;
          final byDate = aDate.compareTo(bDate);
          if (byDate != 0) return byDate;
          return first.sortOrder.compareTo(second.sortOrder);
        case _InboxSort.updated:
          return second.updatedAt.compareTo(first.updatedAt);
        case _InboxSort.title:
          return first.title.toLowerCase().compareTo(
            second.title.toLowerCase(),
          );
      }
    });
    return items;
  }

  Future<void> _setStatus(
    BuildContext context,
    PlannerController planner,
    InboxItem item,
    PostItStatus status,
  ) async {
    try {
      final base = planner.postItById(item.postIt.id) ?? item.postIt;
      final occurrenceDate = item.occurrenceDate;
      if (occurrenceDate != null &&
          base.isRecurringSeries &&
          base.status == PostItStatus.active) {
        await planner.setEventOccurrenceStatus(base, occurrenceDate, status);
      } else {
        await planner.setPostItStatus(
          base,
          status,
          clearOccurrenceStatuses:
              status == PostItStatus.active && base.isRecurringSeries,
        );
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.statusUpdatedMessage)));
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppStrings.errorSave)));
    }
  }

  void _openDetails(
    BuildContext context,
    PlannerController planner,
    InboxItem item,
  ) {
    openPostItDetailsById(
      context,
      postItId: item.postIt.id,
      goToAgenda: false,
      occurrence: item.isOccurrence ? item.postIt : null,
    );
  }

  void _openInAgenda(
    BuildContext context,
    PlannerController planner,
    InboxItem item,
  ) {
    final date = item.occurrenceDate ?? item.postIt.startDate;
    if (date != null) planner.selectDate(date);
    openPostItDetailsById(
      context,
      postItId: item.postIt.id,
      occurrence: item.isOccurrence ? item.postIt : null,
    );
  }

  Future<void> _openTags() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TagsPage()));
    if (!mounted) return;
    setState(() {
      final available = AppScope.of(context).tags.byIdMap.keys.toSet();
      _selectedTagIds.removeWhere((id) => !available.contains(id));
    });
  }

  Future<void> _openTagSelector(
    BuildContext context,
    PlannerController planner,
    PostIt postIt,
  ) async {
    if (postIt.isHighlight) return;
    final available = AppScope.of(context).tags.tags;
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.tagCreateFirst),
          action: SnackBarAction(
            label: AppStrings.tagNew,
            onPressed: _openTags,
          ),
        ),
      );
      return;
    }

    final selected = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: adaptiveSheetConstraints(context),
      builder: (sheetContext) =>
          _TagSelectorSheet(postIt: postIt, tags: available),
    );
    if (selected == null || !context.mounted) return;
    try {
      await planner.setPostItTags(postIt, selected);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppStrings.tagSaved)));
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppStrings.errorSave)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final planner = AppScope.of(context).planner;
    final tags = AppScope.of(context).tags;
    final settings = AppScope.of(context).settings;

    return ListenableBuilder(
      listenable: Listenable.merge([planner, tags, settings]),
      builder: (context, _) {
        if (planner.isLoading) {
          return Center(child: CircularProgressIndicator());
        }

        final availableTagIds = tags.byIdMap.keys.toSet();
        final selectedTagIds = _selectedTagIds.intersection(availableTagIds);
        final items = _visibleItems(planner, selectedTagIds);
        final shortHeight = MediaQuery.sizeOf(context).height < 520;
        final hasQuery = _query.trim().isNotEmpty;
        final hasTagFilter = selectedTagIds.isNotEmpty;
        final hasFilter =
            _filter != _InboxFilter.all ||
            _onlyHighlights ||
            _onlyRecurring ||
            hasTagFilter ||
            hasQuery;

        return Focus(
          focusNode: widget.focusNode,
          onKeyEvent: (_, event) => _handleKey(context, event, items, planner),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, shortHeight ? 4 : 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppStrings.tagFilter,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('inbox-manage-tags'),
                      onPressed: _openTags,
                      icon: Icon(
                        tags.tags.isEmpty ? Icons.add : Icons.sell_outlined,
                        size: 18,
                      ),
                      label: Text(
                        tags.tags.isEmpty
                            ? AppStrings.tagNew
                            : AppStrings.tagManage,
                      ),
                    ),
                  ],
                ),
                if (tags.tags.isEmpty)
                  Text(
                    AppStrings.tagFilterEmpty,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final tag in tags.tags) ...[
                          TagChip(
                            key: Key('inbox-tag-filter-${tag.id}'),
                            tag: tag,
                            selected: selectedTagIds.contains(tag.id),
                            onTap: () => setState(() {
                              if (!_selectedTagIds.remove(tag.id)) {
                                _selectedTagIds.add(tag.id);
                              }
                            }),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (hasTagFilter)
                          ActionChip(
                            key: const Key('inbox-tag-clear'),
                            avatar: const Icon(Icons.clear, size: 16),
                            label: Text(AppStrings.tagFilterClear),
                            onPressed: () => setState(_selectedTagIds.clear),
                          ),
                      ],
                    ),
                  ),
                SizedBox(height: shortHeight ? 6 : 10),
                TextField(
                  key: Key('inbox-search'),
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpar',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(Icons.clear),
                          ),
                    labelText: AppStrings.searchHint,
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                SizedBox(height: shortHeight ? 6 : 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        key: const Key('inbox-filter-highlights'),
                        label: Text(AppStrings.inboxFilterHighlights),
                        selected: _onlyHighlights,
                        onSelected: (value) =>
                            setState(() => _onlyHighlights = value),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        key: const Key('inbox-filter-recurring'),
                        label: Text(AppStrings.inboxFilterRecurring),
                        selected: _onlyRecurring,
                        onSelected: (value) =>
                            setState(() => _onlyRecurring = value),
                      ),
                      const SizedBox(width: 8),
                      for (final filter in _InboxFilter.values) ...[
                        _filterChip(filter, switch (filter) {
                          _InboxFilter.all => AppStrings.allFilter,
                          _InboxFilter.active => AppStrings.active,
                          _InboxFilter.done => AppStrings.done,
                          _InboxFilter.cancelled => AppStrings.cancelled,
                          _InboxFilter.undated => AppStrings.undated,
                        }),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: shortHeight ? 2 : 4),
                Row(
                  children: [
                    Text(
                      '${items.length} ${AppStrings.itemsCount}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Spacer(),
                    if (hasFilter)
                      IconButton(
                        key: const Key('inbox-filter-clear'),
                        tooltip: AppStrings.inboxFilterClear,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() {
                          _filter = _InboxFilter.all;
                          _onlyHighlights = false;
                          _onlyRecurring = false;
                          _selectedTagIds.clear();
                          _searchController.clear();
                          _query = '';
                        }),
                        icon: const Icon(
                          Icons.filter_alt_off_outlined,
                          size: 20,
                        ),
                      ),
                    DropdownButton<_InboxSort>(
                      value: _sort,
                      underline: SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(
                          value: _InboxSort.date,
                          child: Text(AppStrings.sortDate),
                        ),
                        DropdownMenuItem(
                          value: _InboxSort.updated,
                          child: Text(AppStrings.sortUpdated),
                        ),
                        DropdownMenuItem(
                          value: _InboxSort.title,
                          child: Text(AppStrings.sortTitle),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _sort = value);
                      },
                    ),
                  ],
                ),
                Divider(height: 1),
                if (AppScope.of(context).settings.showCalendarHints)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 2),
                    child: Text(
                      AppStrings.keyboardHintInbox,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(
                          icon: hasQuery
                              ? Icons.search_off
                              : hasTagFilter
                              ? Icons.sell_outlined
                              : hasFilter
                              ? Icons.filter_alt_off_outlined
                              : Icons.inbox_outlined,
                          title: hasQuery
                              ? AppStrings.noResults
                              : hasTagFilter
                              ? AppStrings.tagFilterNoMatches
                              : hasFilter
                              ? AppStrings.inboxFilterNoMatches
                              : AppStrings.emptyInbox,
                          message: hasQuery
                              ? AppStrings.noResultsBody
                              : hasTagFilter
                              ? AppStrings.tagFilterNoMatchesBody
                              : hasFilter
                              ? AppStrings.inboxFilterNoMatchesBody
                              : AppStrings.inboxPlaceholderBody,
                        )
                      : ListView.separated(
                          controller: _listController,
                          padding: EdgeInsets.symmetric(vertical: 12),
                          itemCount: items.length,
                          separatorBuilder: (context, index) =>
                              SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final selected = _itemKey(item) == _selectedKey;
                            return _InboxRow(
                              key: selected ? _selectionKey : null,
                              item: item,
                              planner: planner,
                              selected: selected,
                              onTap: () => _openDetails(context, planner, item),
                              onLongPress: () => _openTagSelector(
                                context,
                                planner,
                                item.postIt,
                              ),
                              onStatus: (status) =>
                                  _setStatus(context, planner, item, status),
                              onOpenAgenda: () =>
                                  _openInAgenda(context, planner, item),
                              onContextMenu: (position) =>
                                  _showItemMenu(context, item, position),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _filterChip(_InboxFilter filter, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == filter,
      onSelected: (_) => setState(() => _filter = filter),
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({
    super.key,
    required this.item,
    required this.planner,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onStatus,
    required this.onOpenAgenda,
    required this.onContextMenu,
  });

  final InboxItem item;
  final PlannerController planner;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<PostItStatus> onStatus;
  final VoidCallback onOpenAgenda;
  final ValueChanged<Offset> onContextMenu;

  PostIt get postIt => item.postIt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final postIt = item.postIt;
    final isPostponed = planner.isPostponed(postIt);
    final tagsById = AppScope.of(context).tags.byIdMap;
    final occurrenceSuffix = item.isOccurrence
        ? '-${item.occurrenceDate!.toIso8601String()}'
        : '';

    return DesktopContextMenuRegion(
      onOpen: onContextMenu,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: PostItTile(
                      key: Key('inbox-postit-${postIt.id}$occurrenceSuffix'),
                      postIt: postIt,
                      compact: false,
                      isPostponed: isPostponed,
                      onTap: onTap,
                      onLongPress: onLongPress,
                    ),
                  ),
                ),
                PopupMenuButton<_InboxMenuAction>(
                  key: Key('inbox-menu-${postIt.id}$occurrenceSuffix'),
                  tooltip: AppStrings.statusMenu,
                  onSelected: (action) {
                    switch (action) {
                      case _InboxMenuAction.openInAgenda:
                        onOpenAgenda();
                      case _InboxMenuAction.done:
                        onStatus(PostItStatus.done);
                      case _InboxMenuAction.reopen:
                        onStatus(PostItStatus.active);
                      case _InboxMenuAction.cancel:
                        onStatus(PostItStatus.cancelled);
                    }
                  },
                  itemBuilder: (context) => [
                    if (postIt.startDate != null)
                      PopupMenuItem(
                        value: _InboxMenuAction.openInAgenda,
                        child: Text(AppStrings.openInAgenda),
                      ),
                    if (!postIt.isHighlight) ...[
                      if (postIt.status == PostItStatus.active)
                        PopupMenuItem(
                          value: _InboxMenuAction.done,
                          child: Text(AppStrings.statusDoneAction),
                        )
                      else
                        PopupMenuItem(
                          value: _InboxMenuAction.reopen,
                          child: Text(AppStrings.statusReopenAction),
                        ),
                      if (postIt.status != PostItStatus.cancelled)
                        PopupMenuItem(
                          value: _InboxMenuAction.cancel,
                          child: Text(AppStrings.statusCancelAction),
                        ),
                    ],
                  ],
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.only(left: 8, top: 2),
              child: Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    postItDateLabel(postIt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '· ${postItTypeLabel(postIt)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (postIt.isRecurring &&
                      postIt.status == PostItStatus.active)
                    Text(
                      isPostponed && postIt.startDate != null
                          ? '· ${AppStrings.postponedUntil} '
                                '${DateFormats.shortDate(postIt.startDate!)}'
                          : '· ${AppStrings.advancesDaily}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  if (item.isOccurrence)
                    Text(
                      '↻ ${AppStrings.recurringLabel}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
            if (postIt.tagIds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tagId in postIt.tagIds)
                      if (tagsById[tagId] != null)
                        TagChip(tag: tagsById[tagId]!),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TagSelectorSheet extends StatefulWidget {
  const _TagSelectorSheet({required this.postIt, required this.tags});

  final PostIt postIt;
  final List<Tag> tags;

  @override
  State<_TagSelectorSheet> createState() => _TagSelectorSheetState();
}

class _TagSelectorSheetState extends State<_TagSelectorSheet> {
  late final Set<String> _selected = {
    for (final tag in widget.tags)
      if (widget.postIt.tagIds.contains(tag.id)) tag.id,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DesktopDialogShortcuts(
      onCancel: () => Navigator.of(context).pop(),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.tagSelectTitle,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                widget.postIt.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                AppStrings.tagSelectHelp,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    key: const Key('inbox-tag-selector'),
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in widget.tags)
                        TagChip(
                          key: Key('inbox-tag-select-${tag.id}'),
                          tag: tag,
                          selected: _selected.contains(tag.id),
                          onTap: () => setState(() {
                            if (!_selected.remove(tag.id)) {
                              _selected.add(tag.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(AppStrings.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('inbox-tag-save'),
                    onPressed: () => Navigator.of(context).pop([
                      for (final tag in widget.tags)
                        if (_selected.contains(tag.id)) tag.id,
                    ]),
                    child: Text(AppStrings.save),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

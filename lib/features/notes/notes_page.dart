import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../app/app_strings.dart';
import '../../core/date_formatting.dart';
import '../../core/date_only.dart';
import '../../domain/entities/note.dart';
import '../shared/desktop_context_menu.dart';
import '../shared/empty_state.dart';
import '../shared/keyboard_navigation.dart';
import 'note_detail_page.dart';
import 'note_editor_page.dart';

enum _NoteContextAction { open, edit, delete }

/// Caderno privado, independente dos post-its.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final ScrollController _listController = ScrollController();
  final GlobalKey _selectionKey = GlobalKey();
  String? _selectedId;

  @override
  void dispose() {
    _listController.dispose();
    super.dispose();
  }

  int _selectedIndex(List<Note> items) {
    final id = _selectedId;
    if (id == null) return -1;
    return items.indexWhere((note) => note.id == id);
  }

  void _moveSelection(List<Note> items, int current, int delta) {
    if (items.isEmpty) return;
    final next = current < 0
        ? (delta > 0 ? 0 : items.length - 1)
        : (current + delta).clamp(0, items.length - 1);
    setState(() => _selectedId = items[next].id);
    revealSelection(_selectionKey);
  }

  KeyEventResult _handleKey(
    BuildContext context,
    KeyEvent event,
    List<Note> items,
  ) {
    if (isTextEditingFocused) return KeyEventResult.ignored;
    final index = _selectedIndex(items);
    final selected = index >= 0 ? items[index] : null;

    if (isMenuKey(event)) {
      if (items.isEmpty) return KeyEventResult.ignored;
      final target = selected ?? items.first;
      setState(() => _selectedId = target.id);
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

    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final plain =
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
    if (plain && event.logicalKey == LogicalKeyboardKey.keyN) {
      _createNote(context);
      return KeyEventResult.handled;
    }
    if (selected == null) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _selectedId = null);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _openNote(context, selected);
      return KeyEventResult.handled;
    }
    if (plain && event.logicalKey == LogicalKeyboardKey.keyE) {
      _editNote(context, selected);
      return KeyEventResult.handled;
    }
    if (plain && event.logicalKey == LogicalKeyboardKey.delete) {
      _deleteSelected(context, items, index);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _createNote(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => NoteEditorPage()));
  }

  void _openNote(BuildContext context, Note note) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteDetailPage(noteId: note.id)),
    );
  }

  void _editNote(BuildContext context, Note note) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteEditorPage(existing: note)),
    );
  }

  Future<void> _deleteSelected(
    BuildContext context,
    List<Note> items,
    int index,
  ) async {
    if (index < 0 || index >= items.length) return;
    final fallback = items.length > 1
        ? items[index == items.length - 1 ? index - 1 : index + 1].id
        : null;
    final removed = await _delete(context, items[index]);
    if (!mounted || !removed) return;
    setState(() => _selectedId = fallback);
  }

  void _openMenuAtSelection(BuildContext context, Note note) {
    final box = _selectionKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _showContextMenu(
      context,
      note,
      box.localToGlobal(box.size.center(Offset.zero)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = AppScope.of(context).notes;
    final settings = AppScope.of(context).settings;

    return ListenableBuilder(
      listenable: Listenable.merge([notes, settings]),
      builder: (context, _) {
        if (notes.isLoading) {
          return Center(child: CircularProgressIndicator());
        }

        final items = [...notes.notes]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

        return Focus(
          focusNode: widget.focusNode,
          onKeyEvent: (_, event) => _handleKey(context, event, items),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      AppStrings.noteCount(items.length),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Spacer(),
                    FilledButton.icon(
                      key: Key('add-note'),
                      onPressed: () => _createNote(context),
                      icon: Icon(Icons.add),
                      label: Text(AppStrings.newNote),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                if (AppScope.of(context).settings.showCalendarHints)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      AppStrings.keyboardHintNotes,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(
                          icon: Icons.edit_note_outlined,
                          title: AppStrings.emptyNotes,
                          message: AppStrings.notesEmptyMessage,
                        )
                      : ListView.separated(
                          controller: _listController,
                          itemCount: items.length,
                          separatorBuilder: (context, index) =>
                              SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final note = items[index];
                            final selected = note.id == _selectedId;
                            return DesktopContextMenuRegion(
                              onOpen: (position) =>
                                  _showContextMenu(context, note, position),
                              child: Card(
                                key: selected ? _selectionKey : null,
                                margin: EdgeInsets.zero,
                                child: ListTile(
                                  key: Key('note-${note.id}'),
                                  selected: selected,
                                  leading: Icon(
                                    note.type == NoteType.checklist
                                        ? Icons.checklist
                                        : Icons.notes,
                                  ),
                                  title: Text(note.title),
                                  subtitle: Text(
                                    note.type == NoteType.text
                                        ? '${AppStrings.markdownLabel} · '
                                              '${DateFormats.shortDate(DateOnly.fromDateTime(note.updatedAt))}'
                                        : '${note.lines.length} ${AppStrings.noteLines} · '
                                              '${DateFormats.shortDate(DateOnly.fromDateTime(note.updatedAt))}',
                                  ),
                                  trailing: Icon(Icons.chevron_right),
                                  onTap: () => _openNote(context, note),
                                ),
                              ),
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

  Future<void> _showContextMenu(
    BuildContext context,
    Note note,
    Offset globalPosition,
  ) async {
    final action = await showDesktopContextMenu<_NoteContextAction>(
      context,
      globalPosition: globalPosition,
      items: [
        PopupMenuItem(
          value: _NoteContextAction.open,
          child: Text(AppStrings.openNote),
        ),
        PopupMenuItem(
          value: _NoteContextAction.edit,
          child: Text(AppStrings.edit),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: _NoteContextAction.delete,
          child: Text(AppStrings.delete),
        ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _NoteContextAction.open:
        _openNote(context, note);
      case _NoteContextAction.edit:
        _editNote(context, note);
      case _NoteContextAction.delete:
        await _delete(context, note);
    }
  }

  Future<bool> _delete(BuildContext context, Note note) async {
    final notes = AppScope.of(context).notes;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.deleteNoteQuestion),
        content: Text(AppStrings.deleteNoteExplanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppStrings.confirmDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return false;
    try {
      await notes.deleteNote(note);
      messenger.showSnackBar(
        SnackBar(content: Text(AppStrings.deletedMessage)),
      );
      return true;
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text(AppStrings.noteDeleteError)),
      );
      return false;
    }
  }
}

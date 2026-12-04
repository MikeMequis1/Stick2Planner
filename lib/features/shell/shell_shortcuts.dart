import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_strings.dart';
import '../../app/controllers/app_navigation_controller.dart';

/// Atalhos globais da casca principal.
///
/// Valem apenas enquanto a janela principal está em foco; rotas empilhadas
/// (editores, Configurações, diálogos) mantêm seus próprios campos e atalhos.
class ShellShortcutScope extends StatelessWidget {
  const ShellShortcutScope({
    super.key,
    required this.child,
    required this.onSection,
    required this.onNewItem,
    required this.onSettings,
    required this.onSyncSettings,
    required this.onPreviousPeriod,
    required this.onNextPeriod,
    required this.onToday,
    required this.onNextSection,
    required this.onPreviousSection,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onDecreaseMode,
    required this.onIncreaseMode,
  });

  final Widget child;
  final ValueChanged<AppSection> onSection;
  final VoidCallback onNewItem;
  final VoidCallback onSettings;
  final VoidCallback onSyncSettings;
  final VoidCallback onPreviousPeriod;
  final VoidCallback onNextPeriod;
  final VoidCallback onToday;
  final VoidCallback onNextSection;
  final VoidCallback onPreviousSection;
  final VoidCallback onPreviousDay;
  final VoidCallback onNextDay;
  final VoidCallback onDecreaseMode;
  final VoidCallback onIncreaseMode;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            onSection(AppSection.agenda),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            onSection(AppSection.inbox),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            onSection(AppSection.notes),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            onSection(AppSection.routines),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            onNewItem,
        const SingleActivator(LogicalKeyboardKey.comma, control: true):
            onSettings,
        const SingleActivator(
          LogicalKeyboardKey.keyS,
          control: true,
          shift: true,
        ): onSyncSettings,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            onPreviousPeriod,
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            onNextPeriod,
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): onToday,
        const SingleActivator(LogicalKeyboardKey.tab, control: true):
            onNextSection,
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): onPreviousSection,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            onPreviousDay,
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
            onNextDay,
        const SingleActivator(LogicalKeyboardKey.equal, control: true):
            onIncreaseMode,
        const SingleActivator(
          LogicalKeyboardKey.equal,
          control: true,
          shift: true,
        ): onIncreaseMode,
        const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
            onIncreaseMode,
        const SingleActivator(LogicalKeyboardKey.minus, control: true):
            onDecreaseMode,
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
            onDecreaseMode,
        const SingleActivator(LogicalKeyboardKey.f1): () =>
            showKeyboardShortcutsDialog(context),
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
            showKeyboardShortcutsDialog(context),
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}

Future<void> showKeyboardShortcutsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(AppStrings.keyboardShortcutsTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.keyboardShortcutsHelp,
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.shortcutSelectionHelp,
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            _ShortcutGroup(AppStrings.shortcutGroupGlobal),
            _ShortcutRow('Ctrl + 1…4', AppStrings.shortcutSections),
            _ShortcutRow('Ctrl + N', AppStrings.shortcutNewItem),
            _ShortcutRow('Ctrl + ,', AppStrings.shortcutSettings),
            _ShortcutRow('Ctrl + Shift + S', AppStrings.shortcutSync),
            _ShortcutRow('Ctrl + ← / →', AppStrings.shortcutPreviousPeriod),
            _ShortcutRow('Alt + ← / →', AppStrings.shortcutDayNavigation),
            _ShortcutRow(
              'Ctrl + Tab / Shift + Ctrl + Tab',
              AppStrings.shortcutNextSection,
            ),
            _ShortcutRow('Ctrl + + / -', AppStrings.shortcutMode),
            _ShortcutRow('Ctrl + T', AppStrings.shortcutToday),
            _ShortcutRow('F1 / Ctrl + /', AppStrings.shortcutHelp),
            _ShortcutGroup(AppStrings.shortcutGroupAgenda),
            _ShortcutRow('← / →', AppStrings.shortcutAgendaDayNavigation),
            _ShortcutRow('↑ / ↓', AppStrings.shortcutAgendaItemNavigation),
            _ShortcutRow('', AppStrings.shortcutAgendaMonthNavigation),
            _ShortcutRow('Enter', AppStrings.shortcutOpenItem),
            _ShortcutRow('E', AppStrings.shortcutEditItem),
            _ShortcutRow('N', AppStrings.shortcutNewTask),
            _ShortcutRow('Shift + N', AppStrings.shortcutNewEvent),
            _ShortcutRow('Space', AppStrings.shortcutToggleItem),
            _ShortcutRow('Delete', AppStrings.shortcutDeleteItem),
            _ShortcutRow('Esc', AppStrings.shortcutClearSelection),
            _ShortcutRow('', AppStrings.shortcutMenuKey),
            _ShortcutGroup(AppStrings.shortcutGroupInbox),
            _ShortcutRow('↑ / ↓', AppStrings.shortcutListNavigation),
            _ShortcutRow('Enter', AppStrings.shortcutOpenItem),
            _ShortcutRow('E', AppStrings.shortcutEditItem),
            _ShortcutRow('Space', AppStrings.shortcutToggleItem),
            _ShortcutRow('Delete', AppStrings.shortcutDeleteItem),
            _ShortcutRow('Esc', AppStrings.shortcutClearSelection),
            _ShortcutRow('', AppStrings.shortcutMenuKey),
            _ShortcutGroup(AppStrings.shortcutGroupNotes),
            _ShortcutRow('↑ / ↓', AppStrings.shortcutListNavigation),
            _ShortcutRow('Enter', AppStrings.shortcutOpenItem),
            _ShortcutRow('E', AppStrings.shortcutEditItem),
            _ShortcutRow('N', AppStrings.shortcutNewNote),
            _ShortcutRow('Delete', AppStrings.shortcutDeleteItem),
            _ShortcutRow('Esc', AppStrings.shortcutClearSelection),
            _ShortcutRow('', AppStrings.shortcutMenuKey),
            _ShortcutGroup(AppStrings.shortcutGroupRoutines),
            _ShortcutRow('← / →', AppStrings.shortcutAgendaDayNavigation),
            _ShortcutRow('↑ / ↓', AppStrings.shortcutListNavigation),
            _ShortcutRow('P', AppStrings.shortcutRoutineProgress),
            _ShortcutRow('Enter', AppStrings.shortcutExpandRoutine),
            _ShortcutRow('E', AppStrings.shortcutEditItem),
            _ShortcutRow('N', AppStrings.shortcutNewRoutine),
            _ShortcutRow('Space', AppStrings.shortcutToggleItem),
            _ShortcutRow('Delete', AppStrings.shortcutDeleteItem),
            _ShortcutRow(
              'Delete (atividade)',
              AppStrings.shortcutDeleteActivity,
            ),
            _ShortcutRow('Esc', AppStrings.shortcutClearSelection),
            _ShortcutRow('', AppStrings.shortcutMenuKey),
            _ShortcutGroup(AppStrings.shortcutGroupEditors),
            _ShortcutRow('Ctrl + S / Ctrl + Enter', AppStrings.shortcutSave),
            _ShortcutRow('Ctrl + B / I / K', AppStrings.shortcutMarkdown),
            _ShortcutRow('Ctrl + Shift + P', AppStrings.shortcutNotePreview),
            _ShortcutRow('Right-click', AppStrings.shortcutContextMenu),
            _ShortcutRow(
              'Ctrl+click / Shift+click',
              AppStrings.shortcutLineSelection,
            ),
            _ShortcutRow('Esc', AppStrings.close),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(AppStrings.close),
        ),
      ],
    ),
  );
}

class _ShortcutGroup extends StatelessWidget {
  const _ShortcutGroup(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow(this.keys, this.description);

  final String keys;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (keys.isNotEmpty)
            SizedBox(
              width: 150,
              child: Text(
                keys,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          Expanded(child: Text(description, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

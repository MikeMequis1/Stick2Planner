import 'package:flutter/material.dart';

import '../../app/app_strings.dart';

/// Confirma a exclusão de uma rotina.
///
/// Retorna `true` para manter o histórico, `false` para apagá-lo e `null` para
/// cancelar. Rotinas sem histórico usam a confirmação simples de antes.
Future<bool?> showRoutineDeleteDialog(
  BuildContext context, {
  required int historyCount,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        title: Text(
          historyCount == 0
              ? AppStrings.routineDeleteTitle
              : AppStrings.routineDeleteHistoryTitle,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                historyCount == 0
                    ? AppStrings.routineDeleteBody
                    : AppStrings.routineDeleteHistoryBody,
              ),
              if (historyCount > 0) ...[
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    key: const Key('routine-delete-keep-history'),
                    leading: const Icon(Icons.history_outlined),
                    title: Text(AppStrings.routineDeleteKeepHistory),
                    subtitle: Text(AppStrings.routineDeleteKeepHistoryHelp),
                    onTap: () => Navigator.of(dialogContext).pop(true),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  color: theme.colorScheme.errorContainer,
                  child: ListTile(
                    key: const Key('routine-delete-purge-history'),
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    title: Text(
                      AppStrings.routineDeleteWithHistory,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      AppStrings.routineDeleteWithHistoryHelp,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    onTap: () => Navigator.of(dialogContext).pop(false),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  AppStrings.routineDeleteHistoryWarning,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.cancel),
          ),
          if (historyCount == 0)
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(AppStrings.delete),
            ),
        ],
      );
    },
  );
}

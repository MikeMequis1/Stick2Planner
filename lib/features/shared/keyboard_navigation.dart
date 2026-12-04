import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// True when the primary focus belongs to a text field, Markdown editor or
/// any other [EditableText] descendant.
///
/// Contextual single-key shortcuts must not run while the user is typing.
bool get isTextEditingFocused {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  if (context.widget is EditableText) return true;
  return context.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Returns -1 for Up/Left, 1 for Down/Right and null when the event is not a
/// plain list-navigation key.
///
/// Modified arrows belong to the cursor, the global shell shortcuts or the
/// system, so they are ignored here.
int? listMoveDelta(KeyEvent event) {
  if (event is! KeyDownEvent) return null;
  final keyboard = HardwareKeyboard.instance;
  if (keyboard.isControlPressed ||
      keyboard.isAltPressed ||
      keyboard.isMetaPressed ||
      keyboard.isShiftPressed) {
    return null;
  }
  final key = event.logicalKey;
  if (key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowLeft) {
    return -1;
  }
  if (key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowRight) {
    return 1;
  }
  return null;
}

/// Shift+F10 and the dedicated context-menu key.
bool isMenuKey(KeyEvent event) {
  if (event is! KeyDownEvent) return false;
  final keyboard = HardwareKeyboard.instance;
  final key = event.logicalKey;
  if (key == LogicalKeyboardKey.contextMenu && !keyboard.isControlPressed) {
    return true;
  }
  return key == LogicalKeyboardKey.f10 &&
      keyboard.isShiftPressed &&
      !keyboard.isControlPressed &&
      !keyboard.isAltPressed;
}

/// Scrolls the widget behind [key] into view after the next frame.
Future<void> revealSelection(GlobalKey key) async {
  await WidgetsBinding.instance.endOfFrame;
  final context = key.currentContext;
  if (context == null || !context.mounted) return;
  await Scrollable.ensureVisible(
    context,
    alignment: 0.5,
    duration: const Duration(milliseconds: 120),
    curve: Curves.easeOut,
  );
}

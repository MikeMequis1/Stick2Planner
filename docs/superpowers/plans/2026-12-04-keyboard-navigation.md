# Keyboard Navigation Expansion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add safe single-key navigation/actions to Agenda, Inbox, Notes and Routines without breaking text fields, editors or existing global shortcuts.

**Architecture:** The shell owns one `FocusNode` per section and moves focus on section change. Each page keeps its own selection state, handles keys through `Focus.onKeyEvent`, reuses existing detail/editor/status/delete flows, and renders an explicit selection highlight with automatic scrolling. A shared helper guards editable focus and computes list movement.

**Tech Stack:** Flutter 3, Dart 3, widget tests (`flutter_test`).

**Spec:** `docs/superpowers/specs/2026-12-04-keyboard-navigation-design.md` (approved design in conversation).

## Global Constraints

- Do not remove or change existing global shortcuts or editor shortcuts.
- Never handle single-key shortcuts while an `EditableText` or dialog has focus.
- Do not duplicate domain rules; call existing controllers/flows.
- No new screens, command palette, shortcut configurator or navigation menus.
- Preserve all pre-existing uncommitted work; no commits or pushes.
- Dead keys: `Delete` must open the existing confirmation where one exists; where the existing action has no dialog, reuse that action unchanged.
- Desktop-only for the new contextual keys; global shortcuts stay cross-platform.

## Review Focus

- Typing `e`, `n`, space or Delete in Inbox search / Markdown editor must never trigger navigation actions.
- Selection must remain visible and on-screen after arrows, filtering and deletion.
- `Shift+F10` must open the same menu items as right-click, not a copy with different rules.
- Recurring items and occurrences must act on the same occurrence the row represents.
- Agenda month view must not attempt item-level navigation.

---

### Task 1: Shared keyboard helpers and strings

**Files:**
- Create: `lib/features/shared/keyboard_navigation.dart`
- Modify: `lib/app/app_strings.dart`

**Interfaces:**
- Produces: `bool get isTextEditingFocused`, `int? listMoveDelta(KeyEvent event)`, `bool isMenuKey(KeyEvent event)`, `Future<void> revealSelection(GlobalKey key)`; strings `shortcutListNavigation`, `shortcutOpenItem`, `shortcutEditItem`, `shortcutToggleItem`, `shortcutDeleteItem`, `shortcutClearSelection`, `shortcutContextMenu`, `shortcutNewTask`, `shortcutNewEvent`, `shortcutNewNote`, `shortcutNewRoutine`, `shortcutAgendaItems`, `shortcutInbox`, `shortcutNotes`, `shortcutRoutines`, `shortcutEditors`.

- [ ] Write helper; guard editables via `FocusManager.instance.primaryFocus?.context` ancestor `EditableText`.
- [ ] `listMoveDelta` maps Up/Left → -1, Down/Right → +1, else null; ignore when Ctrl/Alt/Meta/Shift pressed.
- [ ] `isMenuKey` matches `F10+Shift` and `LogicalKeyboardKey.contextMenu`.
- [ ] Add concise PT/EN strings for help sections and hint lines.

### Task 2: Section focus plumbing

**Files:**
- Modify: `lib/features/shell/home_shell.dart`
- Modify: `lib/features/planner/agenda_page.dart`, `inbox_page.dart`, `notes_page.dart`, `routines_page.dart` (constructor `FocusNode focusNode`)

**Interfaces:**
- Produces: pages accept `required FocusNode focusNode` and wrap their body in `Focus(focusNode: focusNode, onKeyEvent: ...)` (Task 3–6 replace the stub).
- Consumes: `AppSection`, `AppNavigationController`.

- [ ] Create/dispose four nodes; build pages as instance list.
- [ ] On section change (build diff) request the node after frame; keep initial agenda focus.

### Task 3: Inbox keyboard navigation

**Files:**
- Modify: `lib/features/inbox/inbox_page.dart`
- Modify: `lib/features/planner/widgets/post_it_context_menu.dart` (extract reusable confirm+delete)
- Test: `test/app/desktop_ui_test.dart`

**Interfaces:**
- Produces: `Future<bool> confirmPostItDeletion(BuildContext)` and `Future<void> deletePostItWithConfirmation(BuildContext, PlannerController, PostIt)` shared with Agenda.
- Page state: `String? _selectedKey`, `ScrollController`, `GlobalKey _selectionKey`.
- Keys: Up/Down select, Enter details, E editor, Space done/reopen, Delete confirm+delete, Esc clear, Shift+F10/Menu opens existing item menu (page-level method moved from `_InboxRow`).
- Selection highlight via new `selected` parameter on `_InboxRow`.
- After delete select next row at same index or clear.

- [ ] Tests: arrows/Enter/E/Space plus editable guard; Delete confirm/cancel; Esc; menu key.
- [ ] Implement.

### Task 4: Notes list navigation

**Files:**
- Modify: `lib/features/notes/notes_page.dart`
- Test: `test/app/desktop_ui_test.dart`

**Interfaces:**
- Convert to `StatefulWidget`; keys Up/Down, Enter, E, N, Delete, Esc, Shift+F10/Menu.
- `ListTile(selected: ...)`, controller for `Scrollable.ensureVisible`.
- After delete keep index clamped.

- [ ] Tests: open/edit/create/delete/clear and editor guard (`Ctrl+B` still works, typing not intercepted).
- [ ] Implement.

### Task 5: Routines cards and activities

**Files:**
- Modify: `lib/features/routines/routines_page.dart`
- Test: `test/app/desktop_ui_test.dart`

**Interfaces:**
- State adds `_selectedRoutineId`, `_selectedItemId`; flattened visible order = cards + items of expanded cards.
- Up/Down move; Enter toggles card or no-op item; E edits card; N new routine; Delete card uses existing dialog, item uses existing `removeItem`; Space toggles item; Esc clears item then card; menu key uses existing menus (moved to page-level methods).
- Highlight card border and item row tint.

- [ ] Tests: card nav, expand, item nav/toggle/delete, context guard.
- [ ] Implement.

### Task 6: Agenda day/item navigation

**Files:**
- Modify: `lib/features/planner/agenda_page.dart`
- Modify: `lib/features/planner/widgets/calendar_grid.dart` only if an anchor key is needed
- Test: `test/app/desktop_ui_test.dart`

**Interfaces:**
- State adds `String? _keyboardPostItId`; effective focus = keyboard selection ?? `navigation.focusedPostItId`.
- Left/Right change day; Up/Down select item in week/two-week/four-day, week step in month; Esc clears item then opens nothing.
- Enter opens item or day sheet; E editor; N/Shift+N quick-create task/event; Space toggles task status; Delete shared confirm+delete; Shift+F10 opens post-it menu anchored to calendar.
- Day change clears item.

- [ ] Tests: day arrows, item select/Enter/edit/toggle/delete, month arrows change weeks, Ctrl+arrows still period.
- [ ] Implement.

### Task 7: Help dialog and visible hints

**Files:**
- Modify: `lib/features/shell/shell_shortcuts.dart`
- Modify: `lib/features/inbox/inbox_page.dart`, `notes_page.dart`, `routines_page.dart`, `agenda_page.dart`
- Modify: `lib/features/settings/settings_page.dart` (labels only if needed)
- Test: `test/app/desktop_ui_test.dart`

- [ ] Group help into Global, Agenda, Inbox, Notes, Routines, Editors; add `Ctrl+Shift+P`, contextual keys, selection/focus note; remove unconditional `Delete` claim and list it per section with confirmation.
- [ ] Add one compact hint line per screen (respect `showCalendarHints` where available); add tooltips with shortcuts on create buttons.
- [ ] Test help contains new rows and no unimplemented claims.

### Task 8: Regression suite and docs

**Files:**
- Modify: `docs/ARCHITECTURE.md`, `docs/QUALITY.md`
- Test: full suite

- [ ] Run `flutter analyze`, targeted tests, then `flutter test`.
- [ ] Update architecture shortcut section and test count.
- [ ] Build APK and Windows release.

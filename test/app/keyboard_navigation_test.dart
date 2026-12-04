import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stick2planner/app/app.dart';
import 'package:stick2planner/app/app_strings.dart';
import 'package:stick2planner/app/controllers/notes_controller.dart';
import 'package:stick2planner/app/controllers/routines_controller.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/domain/entities/note.dart';
import 'package:stick2planner/domain/entities/post_it.dart';

import '../helpers/entities.dart';
import '../helpers/test_dependencies.dart';

Future<void> _openSection(WidgetTester tester, LogicalKeyboardKey digit) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(digit);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('dicas contextuais seguem a configuração em todas as seções', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    await _openSection(tester, LogicalKeyboardKey.digit2);
    expect(find.text(AppStrings.keyboardHintInbox), findsOneWidget);
    await dependencies.settings.setShowCalendarHints(false);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.keyboardHintInbox), findsNothing);

    await _openSection(tester, LogicalKeyboardKey.digit3);
    expect(find.text(AppStrings.keyboardHintNotes), findsNothing);
    await dependencies.settings.setShowCalendarHints(true);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.keyboardHintNotes), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Ajuda lista atalhos globais, contextuais e de editores', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.keyboardShortcutsTitle), findsOneWidget);
    expect(find.text(AppStrings.shortcutGroupGlobal), findsOneWidget);
    expect(find.text(AppStrings.shortcutGroupAgenda), findsWidgets);
    expect(find.text(AppStrings.shortcutGroupInbox), findsWidgets);
    expect(find.text(AppStrings.shortcutGroupNotes), findsWidgets);
    expect(find.text(AppStrings.shortcutGroupRoutines), findsWidgets);
    expect(find.text(AppStrings.shortcutGroupEditors), findsOneWidget);
    expect(find.text('Ctrl + Shift + P'), findsOneWidget);
    expect(find.text(AppStrings.shortcutSelectionHelp), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Agenda navega dia/item e executa ações contextuais', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await dependencies.planner.savePostIt(
      buildPostIt(
        id: 'alpha',
        title: 'Alpha',
        startDate: DateOnly(2026, 11, 3),
      ),
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(dependencies.planner.postItById('alpha')!.status, PostItStatus.done);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('postit-menu-open')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.deleting), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(dependencies.planner.postItById('alpha'), isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(dependencies.planner.selectedDate, DateOnly(2026, 11, 2));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editor-title')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Caixinha navega, abre e altera status pelo teclado', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await dependencies.planner.savePostIt(
      buildPostIt(
        id: 'alpha',
        title: 'Alpha',
        startDate: DateOnly(2026, 11, 3),
      ),
    );
    await dependencies.planner.savePostIt(
      buildPostIt(id: 'beta', title: 'Beta', startDate: DateOnly(2026, 11, 4)),
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    await _openSection(tester, LogicalKeyboardKey.digit2);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('details-edit')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('details-edit')), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(dependencies.planner.postItById('alpha')!.status, PostItStatus.done);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Caixinha abre menu de contexto e exclui com confirmação', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await dependencies.planner.savePostIt(
      buildPostIt(
        id: 'alpha',
        title: 'Alpha',
        startDate: DateOnly(2026, 11, 3),
      ),
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    await _openSection(tester, LogicalKeyboardKey.digit2);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inbox-context-open')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.deleting), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(dependencies.planner.postItById('alpha'), isNotNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Caixinha não interpreta teclas no campo de busca', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await dependencies.planner.savePostIt(
      buildPostIt(
        id: 'alpha',
        title: 'Alpha',
        startDate: DateOnly(2026, 11, 3),
      ),
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    await _openSection(tester, LogicalKeyboardKey.digit2);

    await tester.tap(find.byKey(const Key('inbox-search')));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.deleting), findsNothing);
    expect(find.byKey(const Key('editor-title')), findsNothing);
    expect(dependencies.planner.postItById('alpha'), isNotNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Notas navega, abre, edita, cria e exclui pelo teclado', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    await dependencies.notes.createNote(
      title: 'Primeira',
      type: NoteType.checklist,
      lines: const [NoteLineInput(text: 'Item')],
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    await _openSection(tester, LogicalKeyboardKey.digit3);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-edit')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.deleteNoteQuestion), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(dependencies.notes.notes, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Rotinas navega card, expande, conclui e remove atividade', (
    tester,
  ) async {
    final dependencies = testDependencies(now: DateTime(2026, 11, 3, 9));
    await dependencies.initialize();
    addTearDown(dependencies.dispose);
    final routine = await dependencies.routines.saveRoutine(
      name: 'Rotina teclado',
      weekdays: {2},
      items: const [RoutineItemInput(title: 'Atividade')],
    );
    await tester.pumpWidget(PlannerApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    await _openSection(tester, LogicalKeyboardKey.digit4);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();

    final item = dependencies.routines.routines.single.items.single;
    expect(item.isCompletedOn(dependencies.planner.today), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(dependencies.routines.routines.single.items, isEmpty);
    expect(dependencies.routines.routines.single.id, routine.id);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(Key('routine-${routine.id}')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(Key('routine-${routine.id}')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.dashboard), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}

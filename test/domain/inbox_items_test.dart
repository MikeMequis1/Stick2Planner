import 'package:flutter_test/flutter_test.dart';
import 'package:stick2planner/core/date_only.dart';
import 'package:stick2planner/domain/entities/post_it.dart';
import 'package:stick2planner/domain/usecases/inbox_items.dart';

import '../helpers/entities.dart';

void main() {
  final today = DateOnly(2026, 11, 4);

  test('tarefa comum permanece como um único item mestre', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'task',
          title: 'Comprar pão',
          startDate: DateOnly(2026, 11, 4),
        ),
      ],
      today: today,
    );

    expect(items.single.postIt.id, 'task');
    expect(items.single.occurrenceDate, isNull);
  });

  test('série sem ocorrências resolvidas mostra a próxima pendente', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          startDate: DateOnly(2026, 11, 2),
          recurrence: EventRecurrence.daily,
          recurrenceEndDate: DateOnly(2026, 11, 6),
        ),
      ],
      today: today,
    );

    expect(items, hasLength(1));
    expect(items.single.occurrenceDate, DateOnly(2026, 11, 4));
    expect(items.single.postIt.status, PostItStatus.active);
  });

  test('ocorrência concluída mantém as demais pendentes', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          startDate: DateOnly(2026, 11, 2),
          recurrence: EventRecurrence.daily,
          recurrenceEndDate: DateOnly(2026, 11, 6),
          occurrenceStatuses: {DateOnly(2026, 11, 3): PostItStatus.done},
        ),
      ],
      today: today,
    );

    expect(items, hasLength(2));
    final done = items.singleWhere(
      (item) => item.occurrenceDate == DateOnly(2026, 11, 3),
    );
    final pending = items.singleWhere(
      (item) => item.occurrenceDate == DateOnly(2026, 11, 4),
    );
    expect(done.postIt.status, PostItStatus.done);
    expect(pending.postIt.status, PostItStatus.active);
  });

  test('ocorrências alternadas são exibidas com estados independentes', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          startDate: DateOnly(2026, 11, 2),
          recurrence: EventRecurrence.daily,
          recurrenceEndDate: DateOnly(2026, 11, 6),
          occurrenceStatuses: {
            DateOnly(2026, 11, 2): PostItStatus.done,
            DateOnly(2026, 11, 4): PostItStatus.cancelled,
          },
        ),
      ],
      today: today,
    );

    expect(items.map((item) => item.occurrenceDate).toList(), [
      DateOnly(2026, 11, 2),
      DateOnly(2026, 11, 4),
      DateOnly(2026, 11, 5),
    ]);
    expect(items[0].postIt.status, PostItStatus.done);
    expect(items[1].postIt.status, PostItStatus.cancelled);
    expect(items[2].postIt.status, PostItStatus.active);
  });

  test('série resolvida por inteiro mantém um único registro mestre', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          status: PostItStatus.done,
          startDate: DateOnly(2026, 11, 2),
          recurrence: EventRecurrence.daily,
          recurrenceEndDate: DateOnly(2026, 11, 6),
          occurrenceStatuses: {DateOnly(2026, 11, 3): PostItStatus.done},
        ),
      ],
      today: today,
    );

    expect(items, hasLength(1));
    expect(items.single.occurrenceDate, isNull);
    expect(items.single.postIt.status, PostItStatus.done);
  });

  test('TO-DO recorrente continua sendo o próprio registro', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'todo',
          title: 'Beber água',
          type: PostItType.recurringTodo,
          startDate: today,
        ),
      ],
      today: today,
    );

    expect(items.single.postIt.id, 'todo');
    expect(items.single.occurrenceDate, isNull);
  });

  test('status fora da data final da série não reaparece', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          startDate: DateOnly(2026, 11, 2),
          recurrence: EventRecurrence.daily,
          recurrenceEndDate: DateOnly(2026, 11, 6),
          occurrenceStatuses: {DateOnly(2026, 11, 10): PostItStatus.done},
        ),
      ],
      today: today,
    );

    expect(
      items.map((item) => item.occurrenceDate),
      isNot(contains(DateOnly(2026, 11, 10))),
    );
  });

  test('série encerrada mostra a última ocorrência', () {
    final items = inboxItems(
      postIts: [
        buildPostIt(
          id: 'series',
          title: 'Revisar',
          startDate: DateOnly(2026, 10, 1),
          recurrence: EventRecurrence.weekly,
          recurrenceEndDate: DateOnly(2026, 10, 20),
        ),
      ],
      today: today,
    );

    expect(items.single.occurrenceDate, DateOnly(2026, 10, 15));
  });
}

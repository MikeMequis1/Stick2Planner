import '../../core/date_only.dart';
import '../calendar/event_recurrence.dart';
import '../entities/post_it.dart';

/// Item exibido na Caixinha.
///
/// Séries recorrentes não são expandidas indefinidamente: a Caixinha mostra as
/// ocorrências já resolvidas (concluídas/canceladas) e a próxima pendente.
/// [occurrenceDate] identifica a ocorrência; `null` representa o registro
/// mestre (tarefa comum, TO-DO recorrente ou série resolvida por inteiro).
final class InboxItem {
  const InboxItem({required this.postIt, this.occurrenceDate});

  final PostIt postIt;
  final DateOnly? occurrenceDate;

  bool get isOccurrence => occurrenceDate != null;
}

List<InboxItem> inboxItems({
  required List<PostIt> postIts,
  required DateOnly today,
}) {
  final result = <InboxItem>[];
  for (final postIt in postIts) {
    if (!postIt.isRecurringSeries || postIt.startDate == null) {
      result.add(InboxItem(postIt: postIt));
      continue;
    }
    if (postIt.status != PostItStatus.active) {
      result.add(InboxItem(postIt: postIt));
      continue;
    }

    final seen = <DateOnly>{};
    for (final entry in postIt.occurrenceStatuses.entries) {
      if (entry.value == PostItStatus.active ||
          !_isOccurrenceStart(postIt, entry.key)) {
        continue;
      }
      seen.add(entry.key);
      result.add(_occurrenceItem(postIt, entry.key));
    }

    final next = _nextPendingStart(postIt, today, seen);
    if (next != null && seen.add(next)) {
      result.add(_occurrenceItem(postIt, next));
    }
  }
  return result;
}

InboxItem _occurrenceItem(PostIt series, DateOnly start) {
  final duration = series.durationInDays.clamp(1, 3660);
  return InboxItem(
    occurrenceDate: start,
    postIt: series.copyWith(
      startDate: start,
      endDate: duration > 1 ? start.addDays(duration - 1) : null,
      status: series.statusOn(start),
    ),
  );
}

bool _isOccurrenceStart(PostIt series, DateOnly date) {
  final base = series.startDate;
  if (base == null) return false;
  final recurrenceEnd = series.recurrenceEndDate;
  if (recurrenceEnd != null && date.isAfter(recurrenceEnd)) return false;
  final index = occurrenceIndexFor(
    series.recurrence,
    base,
    date,
    series.safeRecurrenceInterval,
  );
  if (index < 0) return false;
  return occurrenceStartFor(
    series.recurrence,
    base,
    series.safeRecurrenceInterval,
    index,
  ).isSameDay(date);
}

/// Próxima ocorrência pendente a partir de [today].
///
/// Quando a série terminou, devolve a última ocorrência para que a Caixinha
/// ainda represente o registro, mesmo que já esteja resolvida.
DateOnly? _nextPendingStart(PostIt series, DateOnly today, Set<DateOnly> seen) {
  final base = series.startDate;
  if (base == null) return null;
  final end = series.recurrenceEndDate;
  final duration = series.durationInDays.clamp(1, 3660);
  final interval = series.safeRecurrenceInterval;
  var index = occurrenceIndexFor(series.recurrence, base, today, interval);
  if (index < 0) index = 0;

  // shortcut: limite evita varredura infinita em séries abertas antigas;
  // 10 mil ocorrências cobrem mais de 27 anos de uma série diária.
  for (var offset = 0; offset < 10000; offset++) {
    final start = occurrenceStartFor(
      series.recurrence,
      base,
      interval,
      index + offset,
    );
    if (end != null && start.isAfter(end)) break;
    final occurrenceEnd = start.addDays(duration - 1);
    if (occurrenceEnd.isBefore(today)) continue;
    if (seen.contains(start)) continue;
    if (series.statusOn(start) != PostItStatus.active) continue;
    return start;
  }

  final lastIndex = occurrenceIndexFor(
    series.recurrence,
    base,
    today,
    interval,
  );
  for (var offset = 0; offset < 100000; offset++) {
    final candidate = lastIndex - offset;
    if (candidate < 0) break;
    final start = occurrenceStartFor(
      series.recurrence,
      base,
      interval,
      candidate,
    );
    if (start.isAfter(today)) continue;
    if (end != null && start.isAfter(end)) continue;
    if (seen.contains(start)) continue;
    return start;
  }
  return null;
}

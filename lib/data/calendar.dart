import '../core/utils/dates.dart';
import 'models.dart';
import 'repositories/phase2_repository.dart';

enum CalendarItemKind { event, task, bill }

/// Something shown on a calendar day: an event, a task with a due date, or
/// a recurring bill on its due date.
class CalendarItem {
  const CalendarItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.done = false,
    this.amount,
  });

  final CalendarItemKind kind;
  final int id;
  final String title;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final bool done;

  /// Bills: positive VND.
  final int? amount;

  /// Minutes after midnight on [day] (clamped to the day).
  int startMinuteOn(DateTime day) => start.isBefore(day) ? 0 : start.hour * 60 + start.minute;
  int endMinuteOn(DateTime day) {
    final e = end ?? start.add(const Duration(minutes: 30));
    return !e.isBefore(addDays(day, 1)) ? 24 * 60 : e.hour * 60 + e.minute;
  }
}

abstract final class CalendarItems {
  /// Items on [day]: all-day ones first, then by start time.
  static List<CalendarItem> forDay(
    DateTime day, {
    List<CalendarEvent> events = const [],
    List<Task> tasks = const [],
    List<Recurring> recurrings = const [],
  }) {
    final d = dayOf(day);
    final out = <CalendarItem>[
      for (final e in events)
        if (e.on(d)) CalendarItem(kind: CalendarItemKind.event, id: e.id, title: e.title, start: e.start, end: e.end, allDay: e.allDay),
      for (final t in tasks)
        if (t.due != null && dayOf(t.due!) == d)
          CalendarItem(
            kind: CalendarItemKind.task,
            id: t.id,
            title: t.title,
            start: t.due!,
            end: t.hasTime ? t.due!.add(Duration(minutes: t.blockMinutes)) : null,
            allDay: !t.hasTime,
            done: t.done,
          ),
      for (final r in recurrings)
        if (r.active && !r.isIncome && dayOf(r.nextDue) == d)
          CalendarItem(kind: CalendarItemKind.bill, id: r.id, title: r.name, start: d, allDay: true, amount: r.amount.abs()),
    ];
    out.sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.start.compareTo(b.start);
    });
    return out;
  }

  /// Lays out timed items side by side when they overlap: returns, for each
  /// item, its (column, columns) in its overlap group.
  static List<(int, int)> columns(List<CalendarItem> timed, DateTime day) {
    final result = List<(int, int)>.filled(timed.length, (0, 1));
    var group = <int>[];
    var groupEnd = -1;
    final colEnds = <int>[];
    void flush() {
      final n = colEnds.length;
      for (final i in group) {
        result[i] = (result[i].$1, n);
      }
      group = [];
      colEnds.clear();
    }

    final order = List.generate(timed.length, (i) => i)
      ..sort((a, b) => timed[a].startMinuteOn(day).compareTo(timed[b].startMinuteOn(day)));
    for (final i in order) {
      final s = timed[i].startMinuteOn(day), e = timed[i].endMinuteOn(day);
      if (s >= groupEnd) flush();
      var col = colEnds.indexWhere((end) => end <= s);
      if (col < 0) {
        col = colEnds.length;
        colEnds.add(e);
      } else {
        colEnds[col] = e;
      }
      result[i] = (col, 0);
      group.add(i);
      if (e > groupEnd) groupEnd = e;
    }
    flush();
    return result;
  }
}

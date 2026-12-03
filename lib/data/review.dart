import '../core/utils/dates.dart';
import 'habit_stats.dart';
import 'insights.dart';
import 'models.dart';

enum ReviewKind { week, month }

/// A review period: Monday..Sunday or a calendar month. [end] is exclusive.
class ReviewPeriod {
  const ReviewPeriod(this.kind, this.start);

  /// The period containing [now].
  factory ReviewPeriod.containing(ReviewKind kind, DateTime now) =>
      ReviewPeriod(kind, kind == ReviewKind.week ? startOfWeek(now) : startOfMonth(now));

  final ReviewKind kind;
  final DateTime start;

  DateTime get end => kind == ReviewKind.week ? addDays(start, 7) : startOfNextMonth(start);
  ReviewPeriod get previous => ReviewPeriod(kind, kind == ReviewKind.week ? addDays(start, -7) : DateTime(start.year, start.month - 1));
  ReviewPeriod get next => ReviewPeriod(kind, end);

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  String get label => kind == ReviewKind.week
      ? 'Tuần ${start.day}/${start.month} – ${addDays(end, -1).day}/${addDays(end, -1).month}'
      : 'Tháng ${start.month}/${start.year}';

  @override
  bool operator ==(Object other) => other is ReviewPeriod && other.kind == kind && other.start == start;
  @override
  int get hashCode => Object.hash(kind, start);
}

class HabitRate {
  const HabitRate(this.name, this.rate);
  final String name;
  final double rate;
}

/// Numbers for a review, computed from live data.
class ReviewSummary {
  const ReviewSummary({
    required this.period,
    required this.tasksDone,
    required this.tasksOpen,
    required this.habitRate,
    required this.habits,
    required this.spent,
    required this.spentPrevious,
    required this.moodAvg,
    required this.energyAvg,
    required this.moodDays,
  });

  final ReviewPeriod period;
  final int tasksDone;

  /// Still open tasks that were due in the period.
  final int tasksOpen;

  /// Average completion of active habits (null without habits).
  final double? habitRate;
  final List<HabitRate> habits;
  final int spent;
  final int spentPrevious;
  final double? moodAvg;
  final double? energyAvg;
  final int moodDays;

  static ReviewSummary build({
    required ReviewPeriod period,
    required DateTime now,
    required List<Task> tasks,
    required List<Habit> habits,
    required List<DailyLog> logs,
    required Map<DateTime, int> spending,
  }) {
    var done = 0, open = 0;
    void visit(Task t) {
      if (t.done && period.contains(t.completedAt!)) done++;
      if (!t.done && t.due != null && period.contains(t.due!)) open++;
      t.subtasks.forEach(visit);
    }

    tasks.forEach(visit);

    // Habits: rate over the part of the period that has happened.
    final lastDay = addDays(period.end, -1).isAfter(dayOf(now)) ? dayOf(now) : addDays(period.end, -1);
    final days = lastDay.difference(period.start).inDays + 1;
    final rates = <HabitRate>[];
    if (days > 0) {
      for (final h in habits.where((h) => !h.archived && !dayOf(h.createdAt).isAfter(lastDay))) {
        rates.add(HabitRate(h.name, HabitStats.rate(h.logs, h.target, h.createdAt, lastDay, days: days, schedule: h.schedule)));
      }
    }
    rates.sort((a, b) => b.rate.compareTo(a.rate));

    int sum(ReviewPeriod p) => spending.entries.where((e) => p.contains(e.key)).fold(0, (s, e) => s + e.value);
    final inPeriod = logs.where((l) => period.contains(l.day));
    return ReviewSummary(
      period: period,
      tasksDone: done,
      tasksOpen: open,
      habitRate: rates.isEmpty ? null : rates.fold<double>(0, (s, r) => s + r.rate) / rates.length,
      habits: rates,
      spent: sum(period),
      spentPrevious: sum(period.previous),
      moodAvg: Insights.average(inPeriod.where((l) => l.mood != null).map((l) => l.mood!)),
      energyAvg: Insights.average(inPeriod.where((l) => l.energy != null).map((l) => l.energy!)),
      moodDays: inPeriod.where((l) => l.mood != null).length,
    );
  }
}

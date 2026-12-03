import '../core/utils/dates.dart';
import 'habit_stats.dart';
import 'models.dart';

enum GoalKind { habit, task, money, manual }

enum HabitMeasure { days, sum }

class Goal {
  const Goal({
    required this.id,
    required this.title,
    required this.kind,
    required this.target,
    required this.startDate,
    this.why,
    this.unit = '',
    this.deadline,
    this.habitId,
    this.habitMeasure = HabitMeasure.days,
    this.tag,
    this.accountId,
    this.manualValue = 0,
    this.archived = false,
  });

  final int id;
  final String title;
  final String? why;
  final GoalKind kind;
  final int target;
  final String unit;
  final DateTime startDate;
  final DateTime? deadline;
  final int? habitId;
  final HabitMeasure habitMeasure;
  final String? tag;
  final int? accountId;
  final int manualValue;
  final bool archived;
}

/// Progress of a goal at [now], compared with a straight line from the
/// start date to the deadline.
class GoalProgress {
  const GoalProgress({
    required this.goal,
    required this.current,
    this.expected,
    this.daysLeft,
    this.perDay,
    this.perWeek,
    this.missingSource = false,
  });

  final Goal goal;
  final int current;

  /// Where a linear pace would be today; null without a deadline.
  final double? expected;

  /// Days until the deadline (0 = today, negative = passed).
  final int? daysLeft;

  /// Pace still needed to finish on time.
  final double? perDay;
  final double? perWeek;

  /// The linked habit / account was deleted.
  final bool missingSource;

  double get ratio => goal.target <= 0 ? 0 : (current / goal.target).clamp(0.0, 1.0);
  bool get done => current >= goal.target;

  /// Positive = ahead of the expected pace, in goal units.
  double? get delta => expected == null ? null : current - expected!;

  /// Behind by more than 5% of the target (small gaps are noise).
  bool get behind => !done && delta != null && delta! < -0.05 * goal.target;
  bool get ahead => !done && delta != null && delta! > 0.05 * goal.target;
  bool get overdue => !done && daysLeft != null && daysLeft! < 0;

  static GoalProgress of(
    Goal g, {
    required DateTime now,
    List<Habit> habits = const [],
    List<Task> tasks = const [],
    List<Account> accounts = const [],
  }) {
    var missing = false;
    final start = dayOf(g.startDate);
    final current = switch (g.kind) {
      GoalKind.manual => g.manualValue,
      GoalKind.habit => () {
          final h = habits.where((h) => h.id == g.habitId).firstOrNull;
          if (h == null) {
            missing = true;
            return 0;
          }
          final logs = h.logs.entries.where((e) => !e.key.isBefore(start) && !e.value.skipped);
          return g.habitMeasure == HabitMeasure.sum
              ? logs.fold<int>(0, (s, e) => s + e.value.value)
              : logs.where((e) => HabitStats.isDone(e.value, h.target)).length;
        }(),
      GoalKind.task => () {
          final tag = g.tag?.trim().toLowerCase();
          if (tag == null || tag.isEmpty) return 0;
          var n = 0;
          void visit(Task t) {
            if (t.done && !t.completedAt!.isBefore(start) && t.tags.any((x) => x.toLowerCase() == tag)) n++;
            t.subtasks.forEach(visit);
          }

          tasks.forEach(visit);
          return n;
        }(),
      GoalKind.money => () {
          final a = accounts.where((a) => a.id == g.accountId).firstOrNull;
          if (a == null) missing = true;
          return a?.balance ?? 0;
        }(),
    };

    if (g.deadline == null) return GoalProgress(goal: g, current: current, missingSource: missing);
    final end = dayOf(g.deadline!);
    final today = dayOf(now);
    final total = end.difference(start).inDays + 1;
    final elapsed = (today.difference(start).inDays + 1).clamp(0, total);
    final daysLeft = end.difference(today).inDays;
    // Money goals start from the balance already there, so no linear line.
    final expected = g.kind == GoalKind.money || total <= 0 ? null : g.target * elapsed / total;
    final remaining = (g.target - current).clamp(0, g.target);
    final daysForPace = daysLeft + 1; // today still counts
    return GoalProgress(
      goal: g,
      current: current,
      expected: expected,
      daysLeft: daysLeft,
      perDay: daysForPace > 0 ? remaining / daysForPace : null,
      perWeek: daysForPace > 0 ? remaining * 7 / daysForPace : null,
      missingSource: missing,
    );
  }
}

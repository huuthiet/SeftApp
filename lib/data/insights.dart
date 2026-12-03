/// Simple, honest statistics across modules: averages split by a
/// condition, only reported when both sides have enough days.
library;

import '../core/utils/dates.dart';
import 'habit_stats.dart';
import 'models.dart';

class DailyLog {
  const DailyLog({required this.day, this.mood, this.energy, this.grateful, this.wentWell, this.improve, this.journal});
  final DateTime day;
  final int? mood;
  final int? energy;
  final String? grateful;
  final String? wentWell;
  final String? improve;
  final String? journal;

  bool get hasJournal => [grateful, wentWell, improve, journal].any((s) => s != null && s.trim().isNotEmpty);
}

/// Mood on days with vs without something.
class MoodSplit {
  const MoodSplit({required this.label, required this.withAvg, required this.withoutAvg, required this.withDays, required this.withoutDays});
  final String label;
  final double withAvg;
  final double withoutAvg;
  final int withDays;
  final int withoutDays;

  double get diff => withAvg - withoutAvg;
}

abstract final class Insights {
  /// Minimum days on each side before a comparison is shown.
  static const minDays = 5;

  static double? average(Iterable<int> xs) => xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

  /// Mood on days the habit was done vs scheduled days it wasn't.
  static List<MoodSplit> moodByHabit(List<DailyLog> logs, List<Habit> habits) {
    final out = <MoodSplit>[];
    for (final h in habits.where((h) => !h.archived)) {
      final yes = <int>[], no = <int>[];
      for (final l in logs) {
        if (l.mood == null || l.day.isBefore(dayOf(h.createdAt))) continue;
        if (HabitStats.isDone(h.logs[l.day], h.target)) {
          yes.add(l.mood!);
        } else if (h.schedule.isScheduled(l.day) || h.schedule.isWeekly) {
          if (h.logs[l.day]?.skipped ?? false) continue;
          no.add(l.mood!);
        }
      }
      if (yes.length >= minDays && no.length >= minDays) {
        out.add(MoodSplit(label: h.name, withAvg: average(yes)!, withoutAvg: average(no)!, withDays: yes.length, withoutDays: no.length));
      }
    }
    out.sort((a, b) => b.diff.abs().compareTo(a.diff.abs()));
    return out;
  }

  /// Mood on high-spending days (above the average daily spending) vs
  /// the other days. [spending]: positive VND per day.
  static MoodSplit? moodBySpending(List<DailyLog> logs, Map<DateTime, int> spending) {
    final days = logs.where((l) => l.mood != null).toList();
    if (days.length < minDays * 2) return null;
    final mean = days.fold<int>(0, (s, l) => s + (spending[l.day] ?? 0)) ~/ days.length;
    final high = <int>[], low = <int>[];
    for (final l in days) {
      ((spending[l.day] ?? 0) > mean ? high : low).add(l.mood!);
    }
    if (high.length < minDays || low.length < minDays) return null;
    return MoodSplit(
      label: 'Ngày chi nhiều (> ${mean ~/ 1000}k)',
      withAvg: average(high)!,
      withoutAvg: average(low)!,
      withDays: high.length,
      withoutDays: low.length,
    );
  }

  /// Average mood per weekday (1 = Mon … 7 = Sun), null where no data.
  static List<double?> moodByWeekday(List<DailyLog> logs) => [
        for (var wd = 1; wd <= 7; wd++) average(logs.where((l) => l.mood != null && l.day.weekday == wd).map((l) => l.mood!)),
      ];
}

/// "Năm của tôi": totals for a calendar year.
class YearSummary {
  const YearSummary({
    required this.year,
    required this.tasksDone,
    required this.habitDays,
    required this.bestStreak,
    required this.bestStreakHabit,
    required this.income,
    required this.expense,
    required this.topCategory,
    required this.moodAvg,
    required this.journalDays,
    required this.goalsDone,
  });

  final int year;
  final int tasksDone;
  final int habitDays;
  final int bestStreak;
  final String? bestStreakHabit;
  final int income;
  final int expense;
  final String? topCategory;
  final double? moodAvg;
  final int journalDays;
  final int goalsDone;

  static YearSummary build({
    required int year,
    required List<Task> tasks,
    required List<Habit> habits,
    required List<DailyLog> logs,
    required int income,
    required int expense,
    String? topCategory,
    int goalsDone = 0,
  }) {
    bool inYear(DateTime d) => d.year == year;
    var done = 0;
    void visit(Task t) {
      if (t.done && inYear(t.completedAt!)) done++;
      t.subtasks.forEach(visit);
    }

    tasks.forEach(visit);
    final best = habits.isEmpty ? null : (habits.toList()..sort((a, b) => b.bestStreak.compareTo(a.bestStreak))).first;
    final yearLogs = logs.where((l) => inYear(l.day));
    return YearSummary(
      year: year,
      tasksDone: done,
      habitDays: habits.fold(0, (s, h) => s + h.logs.entries.where((e) => inYear(e.key) && HabitStats.isDone(e.value, h.target)).length),
      bestStreak: best?.bestStreak ?? 0,
      bestStreakHabit: best == null || best.bestStreak == 0 ? null : best.name,
      income: income,
      expense: expense,
      topCategory: topCategory,
      moodAvg: Insights.average(yearLogs.where((l) => l.mood != null).map((l) => l.mood!)),
      journalDays: yearLogs.where((l) => l.hasJournal).length,
      goalsDone: goalsDone,
    );
  }
}

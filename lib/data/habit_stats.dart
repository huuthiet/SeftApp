import '../core/utils/dates.dart';
import 'models.dart';

/// Pure functions computing streaks / week state from habit logs.
///
/// Rules:
/// - A day is **done** when `value >= target` (and not skipped).
/// - A **skipped** day neither breaks nor extends a streak.
/// - Days the schedule doesn't require (e.g. Tue for a Mon/Wed/Fri habit) are
///   neutral; doing it anyway still counts.
/// - Today not yet done does not break the streak (it's still "pending").
/// - Days before the habit was created are ignored.
/// - "N times per week" habits count streaks in **weeks**: a week counts when
///   it has at least N done days; the current week never breaks the streak.
abstract final class HabitStats {
  static const _daily = HabitSchedule.daily();

  static bool isDone(HabitLogEntry? e, int target) => e != null && !e.skipped && e.value >= target;
  static bool _skipped(HabitLogEntry? e) => e != null && e.skipped;

  // ---------------------------------------------------------------- streaks

  static int currentStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now,
      {HabitSchedule schedule = _daily}) {
    if (schedule.isWeekly) return _currentWeekStreak(logs, target, createdAt, now, schedule.times);
    final start = dayOf(createdAt);
    var day = dayOf(now);
    if (!isDone(logs[day], target)) day = addDays(day, -1); // today still pending
    var streak = 0;
    while (!day.isBefore(start)) {
      final e = logs[day];
      if (isDone(e, target)) {
        streak++;
      } else if (!_skipped(e) && schedule.isScheduled(day)) {
        break;
      }
      day = addDays(day, -1);
    }
    return streak;
  }

  static int bestStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now,
      {HabitSchedule schedule = _daily}) {
    if (schedule.isWeekly) return _bestWeekStreak(logs, target, createdAt, now, schedule.times);
    if (logs.isEmpty) return 0;
    final first = logs.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    var day = dayOf(createdAt).isBefore(first) ? dayOf(createdAt) : first;
    final end = dayOf(now);
    var best = 0, run = 0;
    while (!day.isAfter(end)) {
      final e = logs[day];
      if (isDone(e, target)) {
        run++;
        if (run > best) best = run;
      } else if (!_skipped(e) && schedule.isScheduled(day) && day != end) {
        run = 0;
      }
      day = addDays(day, 1);
    }
    return best;
  }

  /// Done days in the week starting [monday].
  static int doneInWeek(Map<DateTime, HabitLogEntry> logs, int target, DateTime monday) {
    var n = 0;
    for (var i = 0; i < 7; i++) {
      if (isDone(logs[addDays(monday, i)], target)) n++;
    }
    return n;
  }

  static bool _weekMet(Map<DateTime, HabitLogEntry> logs, int target, DateTime monday, int times) {
    if (doneInWeek(logs, target, monday) >= times) return true;
    // A fully skipped week (e.g. paused) is neutral → treated as met.
    for (var i = 0; i < 7; i++) {
      if (!_skipped(logs[addDays(monday, i)])) return false;
    }
    return true;
  }

  static int _currentWeekStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now, int times) {
    final firstWeek = startOfWeek(createdAt);
    var week = startOfWeek(now);
    var streak = 0;
    if (_weekMet(logs, target, week, times)) streak++;
    week = addDays(week, -7);
    while (!week.isBefore(firstWeek)) {
      if (!_weekMet(logs, target, week, times)) break;
      streak++;
      week = addDays(week, -7);
    }
    return streak;
  }

  static int _bestWeekStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now, int times) {
    var week = startOfWeek(createdAt);
    final current = startOfWeek(now);
    var best = 0, run = 0;
    while (!week.isAfter(current)) {
      if (_weekMet(logs, target, week, times)) {
        run++;
        if (run > best) best = run;
      } else if (week != current) {
        run = 0;
      }
      week = addDays(week, 7);
    }
    return best;
  }

  // ------------------------------------------------------------------ views

  static HabitDay dayState(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now, DateTime d,
      {HabitSchedule schedule = _daily}) {
    final t = dayOf(now);
    final e = logs[d];
    if (isDone(e, target)) return HabitDay.done;
    if (_skipped(e)) return HabitDay.skipped;
    if (d.isAfter(t) || d.isBefore(dayOf(createdAt))) return HabitDay.future;
    if (d == t) return schedule.isScheduled(d) || schedule.isWeekly ? HabitDay.pending : HabitDay.off;
    if (!schedule.isScheduled(d)) return HabitDay.off;
    return HabitDay.missed;
  }

  static List<HabitDay> week(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now,
      {HabitSchedule schedule = _daily}) {
    final monday = startOfWeek(now);
    return List.generate(7, (i) => dayState(logs, target, createdAt, now, addDays(monday, i), schedule: schedule));
  }

  /// Daily/weekday habits: share of scheduled past days done or skipped
  /// (today only counts once done). Weekly habits: share of weeks met.
  static double rate(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now,
      {int days = 112, HabitSchedule schedule = _daily}) {
    final t = dayOf(now);
    var from = addDays(t, -(days - 1));
    if (from.isBefore(dayOf(createdAt))) from = dayOf(createdAt);

    if (schedule.isWeekly) {
      var total = 0, ok = 0;
      for (var w = startOfWeek(from); !w.isAfter(t); w = addDays(w, 7)) {
        final met = _weekMet(logs, target, w, schedule.times);
        if (w == startOfWeek(t) && !met) continue; // current week in progress
        total++;
        if (met) ok++;
      }
      return total == 0 ? 0 : ok / total;
    }

    var total = 0, ok = 0;
    for (var d = from; !d.isAfter(t); d = addDays(d, 1)) {
      final e = logs[d];
      final counted = isDone(e, target) || _skipped(e);
      if (!schedule.isScheduled(d) && !counted) continue;
      if (d == t && !counted) continue; // today pending
      total++;
      if (counted) ok++;
    }
    return total == 0 ? 0 : ok / total;
  }

  /// Total done days.
  static int totalDone(Map<DateTime, HabitLogEntry> logs, int target) => logs.values.where((e) => isDone(e, target)).length;
}

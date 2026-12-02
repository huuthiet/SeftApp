import '../core/utils/dates.dart';
import 'models.dart';

/// Pure functions computing streaks / week state from habit logs.
///
/// Rules:
/// - A day counts as **done** when `value >= target`.
/// - A **skipped** day neither breaks nor extends a streak.
/// - Today not yet done does not break the streak (it's still "pending").
/// - Days before the habit was created are ignored.
abstract final class HabitStats {
  static bool _done(HabitLogEntry? e, int target) => e != null && !e.skipped && e.value >= target;
  static bool _skipped(HabitLogEntry? e) => e != null && e.skipped;

  static int currentStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now) {
    final start = dayOf(createdAt);
    var day = dayOf(now);
    if (!_done(logs[day], target)) day = addDays(day, -1); // today still pending
    var streak = 0;
    while (!day.isBefore(start)) {
      final e = logs[day];
      if (_done(e, target)) {
        streak++;
      } else if (!_skipped(e)) {
        break;
      }
      day = addDays(day, -1);
    }
    return streak;
  }

  static int bestStreak(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now) {
    if (logs.isEmpty) return 0;
    final first = logs.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    var day = dayOf(createdAt).isBefore(first) ? dayOf(createdAt) : first;
    final end = dayOf(now);
    var best = 0, run = 0;
    while (!day.isAfter(end)) {
      final e = logs[day];
      if (_done(e, target)) {
        run++;
        if (run > best) best = run;
      } else if (!_skipped(e) && day != end) {
        run = 0;
      }
      day = addDays(day, 1);
    }
    return best;
  }

  static List<HabitDay> week(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now) {
    final monday = startOfWeek(now);
    final t = dayOf(now);
    final created = dayOf(createdAt);
    return List.generate(7, (i) {
      final d = addDays(monday, i);
      final e = logs[d];
      if (_done(e, target)) return HabitDay.done;
      if (_skipped(e)) return HabitDay.skipped;
      if (d.isAfter(t)) return HabitDay.future;
      if (d == t) return HabitDay.pending;
      if (d.isBefore(created)) return HabitDay.future; // didn't exist yet
      return HabitDay.missed;
    });
  }

  /// Share of scheduled past days (incl. today if done) that were done or skipped.
  static double rate(Map<DateTime, HabitLogEntry> logs, int target, DateTime createdAt, DateTime now, {int days = 112}) {
    final t = dayOf(now);
    var from = addDays(t, -(days - 1));
    if (from.isBefore(dayOf(createdAt))) from = dayOf(createdAt);
    var total = 0, ok = 0;
    for (var d = from; !d.isAfter(t); d = addDays(d, 1)) {
      final e = logs[d];
      if (d == t && !_done(e, target) && !_skipped(e)) continue; // today pending
      total++;
      if (_done(e, target) || _skipped(e)) ok++;
    }
    return total == 0 ? 0 : ok / total;
  }
}

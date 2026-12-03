/// Pure logic for phase 3: spaced repetition, gamification, bill
/// splitting, vehicle and gym stats, focus stats. No Flutter, no DB.
library;

import 'dart:math' as math;

import '../core/utils/dates.dart';
import 'habit_stats.dart';
import 'insights.dart';
import 'models.dart';

// ============================================================ flashcards

enum Grade { again, hard, good, easy }

/// Scheduling state of a card (SM-2, Anki-style grades).
class SrsState {
  const SrsState({this.ease = 2.5, this.intervalDays = 0, this.reps = 0, this.lapses = 0, required this.due});
  final double ease;
  final int intervalDays;
  final int reps;
  final int lapses;
  final DateTime due;

  /// New state after answering with [g] on [today].
  SrsState review(Grade g, DateTime today) {
    final t = dayOf(today);
    switch (g) {
      case Grade.again:
        // Forgotten: back to learning, shown again today.
        return SrsState(ease: math.max(1.3, ease - 0.2), intervalDays: 0, reps: 0, lapses: lapses + 1, due: t);
      case Grade.hard:
        final i = math.max(1, (math.max(intervalDays, 1) * 1.2).round());
        return SrsState(ease: math.max(1.3, ease - 0.15), intervalDays: i, reps: reps + 1, lapses: lapses, due: addDays(t, i));
      case Grade.good:
        final i = switch (reps) { 0 => 1, 1 => 3, _ => math.max(intervalDays + 1, (intervalDays * ease).round()) };
        return SrsState(ease: ease, intervalDays: i, reps: reps + 1, lapses: lapses, due: addDays(t, i));
      case Grade.easy:
        final i = reps == 0 ? 4 : math.max(intervalDays + 2, (intervalDays * ease * 1.3).round());
        return SrsState(ease: ease + 0.15, intervalDays: i, reps: reps + 1, lapses: lapses, due: addDays(t, i));
    }
  }

  /// Interval label shown on a grade button ("<1 ngày", "3 ngày", "2 th").
  static String intervalLabel(int days) => switch (days) {
        0 => 'Hôm nay',
        < 30 => '$days ngày',
        < 365 => '${(days / 30).round()} tháng',
        _ => '${(days / 365).toStringAsFixed(1).replaceAll('.', ',')} năm',
      };
}

// ============================================================ gamification

class FocusSession {
  const FocusSession({
    required this.id,
    required this.start,
    required this.minutes,
    required this.plannedMinutes,
    this.taskId,
    this.label = '',
    this.tags = const [],
    this.completed = true,
  });
  final int id;
  final int? taskId;
  final String label;
  final List<String> tags;
  final DateTime start;
  final int minutes;
  final int plannedMinutes;
  final bool completed;
}

class AchievementBadge {
  const AchievementBadge({required this.id, required this.title, required this.description, required this.current, required this.target, required this.tier});
  final String id;
  final String title;
  final String description;
  final int current;
  final int target;

  /// 0 = bronze … 3 = top tier (for the icon tint).
  final int tier;

  bool get earned => current >= target;
  double get ratio => (current / target).clamp(0.0, 1.0);
}

class XpSource {
  const XpSource(this.label, this.xp, this.count);
  final String label;
  final int xp;
  final int count;
}

class Progression {
  const Progression({required this.xp, required this.sources, required this.badges});
  final int xp;
  final List<XpSource> sources;
  final List<AchievementBadge> badges;

  /// Total XP needed to reach [level] (level 1 = 0, 2 = 100, 3 = 300 …).
  static int threshold(int level) => 50 * level * (level - 1);

  int get level {
    var l = 1;
    while (xp >= threshold(l + 1)) {
      l++;
    }
    return l;
  }

  int get levelStart => threshold(level);
  int get levelEnd => threshold(level + 1);
  double get levelRatio => (xp - levelStart) / (levelEnd - levelStart);

  static const taskXp = 10, subtaskXp = 2, habitXp = 5, journalXp = 3, goalXp = 50;

  /// 1 XP per 5 focused minutes.
  static int focusXp(int minutes) => minutes ~/ 5;

  static Progression build({
    List<Task> tasks = const [],
    List<Habit> habits = const [],
    List<FocusSession> focus = const [],
    List<DailyLog> logs = const [],
    int goalsDone = 0,
  }) {
    var done = 0, subDone = 0;
    for (final t in tasks) {
      if (t.done) done++;
      subDone += t.subtasks.where((s) => s.done).length;
    }
    final habitDays = habits.fold<int>(0, (s, h) => s + HabitStats.totalDone(h.logs, h.target));
    final focusMinutes = focus.fold<int>(0, (s, f) => s + f.minutes);
    final journalDays = logs.where((l) => l.mood != null || l.hasJournal).length;
    final sources = [
      XpSource('Việc hoàn thành', done * taskXp + subDone * subtaskXp, done + subDone),
      XpSource('Lần hoàn thành thói quen', habitDays * habitXp, habitDays),
      XpSource('Phút tập trung', focusXp(focusMinutes), focusMinutes),
      XpSource('Ngày ghi nhật ký / tâm trạng', journalDays * journalXp, journalDays),
      XpSource('Mục tiêu đạt', goalsDone * goalXp, goalsDone),
    ];
    final best = habits.fold<int>(0, (m, h) => math.max(m, h.bestStreak));
    final focusHours = focusMinutes ~/ 60;
    final badges = <AchievementBadge>[
      for (final (i, n) in [7, 30, 100, 365].indexed)
        AchievementBadge(id: 'streak-$n', title: 'Chuỗi $n', description: 'Giữ một thói quen $n ngày (tuần) liền', current: best, target: n, tier: i),
      for (final (i, n) in [10, 100, 500, 1000].indexed)
        AchievementBadge(id: 'tasks-$n', title: '$n việc', description: 'Hoàn thành $n việc', current: done, target: n, tier: i),
      for (final (i, n) in [1, 10, 50, 100].indexed)
        AchievementBadge(id: 'focus-$n', title: '$n giờ tập trung', description: 'Tổng $n giờ Pomodoro', current: focusHours, target: n, tier: i),
      for (final (i, n) in [7, 30, 100, 365].indexed)
        AchievementBadge(id: 'journal-$n', title: '$n ngày nhật ký', description: 'Chấm tâm trạng hoặc viết nhật ký $n ngày', current: journalDays, target: n, tier: i),
      AchievementBadge(id: 'goal-1', title: 'Về đích', description: 'Đạt mục tiêu đầu tiên', current: goalsDone, target: 1, tier: 1),
    ];
    return Progression(xp: sources.fold(0, (s, x) => s + x.xp), sources: sources, badges: badges);
  }
}

// ============================================================ focus stats

abstract final class FocusStats {
  /// Minutes per day for the [days] days ending [today] (oldest first).
  static List<int> perDay(List<FocusSession> s, DateTime today, {int days = 7}) {
    final t = dayOf(today);
    return [
      for (var i = days - 1; i >= 0; i--)
        s.where((x) => dayOf(x.start) == addDays(t, -i)).fold<int>(0, (a, x) => a + x.minutes),
    ];
  }

  /// Minutes per tag ("Không tag" for none) since [from], largest first.
  static List<(String, int)> perTag(List<FocusSession> s, DateTime from) {
    final m = <String, int>{};
    for (final x in s.where((x) => !x.start.isBefore(from))) {
      for (final tag in x.tags.isEmpty ? const ['Không tag'] : x.tags.map((t) => '#$t')) {
        m[tag] = (m[tag] ?? 0) + x.minutes;
      }
    }
    return m.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  }

  static int minutesForTask(List<FocusSession> s, int taskId) =>
      s.where((x) => x.taskId == taskId).fold(0, (a, x) => a + x.minutes);
}

// ============================================================ bill splitting

class SplitExpense {
  const SplitExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.payer,
    required this.participants,
    required this.day,
    this.settlement = false,
  });
  final int id;
  final String title;
  final int amount;
  final String payer;

  /// Shared equally; for a settlement, the single recipient.
  final List<String> participants;
  final DateTime day;
  final bool settlement;
}

class Transfer {
  const Transfer(this.from, this.to, this.amount);
  final String from;
  final String to;
  final int amount;

  @override
  bool operator ==(Object other) => other is Transfer && other.from == from && other.to == to && other.amount == amount;
  @override
  int get hashCode => Object.hash(from, to, amount);
  @override
  String toString() => '$from → $to: $amount';
}

abstract final class Splitter {
  /// Equal shares in whole đồng; the remainder goes to the first people.
  static Map<String, int> shares(int amount, List<String> people) {
    if (people.isEmpty) return const {};
    final base = amount ~/ people.length;
    var rest = amount - base * people.length;
    return {
      for (final p in people) p: base + (rest-- > 0 ? 1 : 0),
    };
  }

  /// Net per member: positive = should receive, negative = owes.
  static Map<String, int> balances(List<String> members, List<SplitExpense> expenses) {
    final b = {for (final m in members) m: 0};
    for (final e in expenses) {
      b[e.payer] = (b[e.payer] ?? 0) + e.amount;
      if (e.settlement) {
        final to = e.participants.first;
        b[to] = (b[to] ?? 0) - e.amount;
      } else {
        for (final s in shares(e.amount, e.participants).entries) {
          b[s.key] = (b[s.key] ?? 0) - s.value;
        }
      }
    }
    return b;
  }

  /// Fewest-ish transfers: largest debtor pays largest creditor, repeat.
  static List<Transfer> settle(Map<String, int> balances) {
    final debt = [for (final e in balances.entries) if (e.value < 0) MapEntry(e.key, -e.value)];
    final cred = [for (final e in balances.entries) if (e.value > 0) MapEntry(e.key, e.value)];
    final out = <Transfer>[];
    while (debt.isNotEmpty && cred.isNotEmpty) {
      debt.sort((a, b) => b.value.compareTo(a.value));
      cred.sort((a, b) => b.value.compareTo(a.value));
      final d = debt.removeAt(0), c = cred.removeAt(0);
      final x = math.min(d.value, c.value);
      out.add(Transfer(d.key, c.key, x));
      if (d.value > x) debt.add(MapEntry(d.key, d.value - x));
      if (c.value > x) cred.add(MapEntry(c.key, c.value - x));
    }
    return out;
  }
}

// ============================================================ vehicles

class FuelLog {
  const FuelLog({required this.day, required this.cost, this.odometer, this.liters});
  final DateTime day;
  final int? odometer;
  final double? liters;
  final int cost;
}

class FuelStats {
  const FuelStats({this.litersPer100km, this.costPerKm, this.km = 0});

  /// Full-tank method: fuel added after the first fill-up / distance.
  final double? litersPer100km;
  final double? costPerKm;
  final int km;

  static FuelStats of(List<FuelLog> fills) {
    final f = fills.where((x) => x.odometer != null).toList()..sort((a, b) => a.odometer!.compareTo(b.odometer!));
    if (f.length < 2) return const FuelStats();
    final km = f.last.odometer! - f.first.odometer!;
    if (km <= 0) return const FuelStats();
    final after = f.skip(1);
    final liters = after.every((x) => x.liters != null) ? after.fold<double>(0, (s, x) => s + x.liters!) : null;
    final cost = after.fold<int>(0, (s, x) => s + x.cost);
    return FuelStats(litersPer100km: liters == null ? null : liters * 100 / km, costPerKm: cost / km, km: km);
  }
}

// ============================================================ gym

class GymSet {
  const GymSet({required this.exercise, required this.reps, required this.weight, required this.day});
  final String exercise;
  final int reps;
  final double weight;
  final DateTime day;

  /// Epley estimate of the one-rep max.
  double get oneRepMax => reps <= 1 ? weight : weight * (1 + reps / 30);
}

class PersonalRecord {
  const PersonalRecord({required this.exercise, required this.bestWeight, required this.bestOneRepMax, required this.day, required this.sets});
  final String exercise;
  final double bestWeight;
  final double bestOneRepMax;

  /// Day of the best estimated 1RM.
  final DateTime day;
  final int sets;
}

abstract final class GymStats {
  /// One record per exercise (case-insensitive), most trained first.
  static List<PersonalRecord> records(List<GymSet> sets) {
    final by = <String, List<GymSet>>{};
    for (final s in sets) {
      by.putIfAbsent(s.exercise.trim().toLowerCase(), () => []).add(s);
    }
    final out = [
      for (final g in by.values)
        () {
          final best = g.reduce((a, b) => b.oneRepMax > a.oneRepMax ? b : a);
          return PersonalRecord(
            exercise: g.first.exercise.trim(),
            bestWeight: g.map((s) => s.weight).reduce(math.max),
            bestOneRepMax: best.oneRepMax,
            day: best.day,
            sets: g.length,
          );
        }(),
    ];
    out.sort((a, b) => b.sets.compareTo(a.sets));
    return out;
  }

  /// Whether [s] beats every earlier set of the same exercise (by 1RM).
  static bool isPr(GymSet s, List<GymSet> earlier) => earlier
      .where((e) => e.exercise.trim().toLowerCase() == s.exercise.trim().toLowerCase())
      .every((e) => s.oneRepMax > e.oneRepMax);
}

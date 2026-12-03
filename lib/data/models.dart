import 'package:material_ui/material_ui.dart';

import 'habit_schedule.dart';

export 'habit_schedule.dart';

/// UI-facing domain models. Repositories map DB rows into these.

enum Priority { none, p1, p2, p3 }

Priority priorityFromInt(int v) => switch (v) { 1 => Priority.p1, 2 => Priority.p2, 3 => Priority.p3, _ => Priority.none };

int priorityToInt(Priority p) => switch (p) { Priority.p1 => 1, Priority.p2 => 2, Priority.p3 => 3, Priority.none => 0 };

class Measure {
  const Measure({required this.current, required this.target, required this.unit});
  final int current;
  final int target;
  final String unit;

  double get progress => target == 0 ? 0 : (current / target).clamp(0, 1).toDouble();
}

class Task {
  const Task({
    required this.id,
    required this.title,
    this.note,
    this.due,
    this.hasTime = false,
    this.tags = const [],
    this.priority = Priority.none,
    this.completedAt,
    this.postponedCount = 0,
    this.measure,
    this.recurrence,
    this.parentId,
    this.subtasks = const [],
    this.createdAt,
  });

  final int id;
  final String title;
  final String? note;
  final DateTime? due;
  final bool hasTime;
  final List<String> tags;
  final Priority priority;
  final DateTime? completedAt;
  final int postponedCount;
  final Measure? measure;

  /// Raw rule; parse with `Recurrence.parse`.
  final String? recurrence;
  final int? parentId;

  /// Subtasks (only filled for top-level tasks), oldest first.
  final List<Task> subtasks;
  final DateTime? createdAt;

  bool get done => completedAt != null;
  bool get recurring => recurrence != null;
  int get subtasksDone => subtasks.where((s) => s.done).length;

  bool isOverdue(DateTime now) {
    if (done || due == null) return false;
    return due!.isBefore(DateTime(now.year, now.month, now.day));
  }
}

/// State of one day for a habit. [off] = not required by the schedule.
enum HabitDay { done, skipped, missed, pending, future, off }

/// How a habit is measured, derived from target & unit.
enum HabitKind { check, count, duration }

const habitDurationUnit = 'phút';

HabitKind habitKindOf(int target, String unit) {
  if (unit == habitDurationUnit) return HabitKind.duration;
  if (target <= 1 && unit.isEmpty) return HabitKind.check;
  return HabitKind.count;
}

class HabitLogEntry {
  const HabitLogEntry({required this.day, required this.value, this.skipped = false, this.note});
  final DateTime day;
  final int value;
  final bool skipped;
  final String? note;
}

class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.icon,
    required this.target,
    required this.unit,
    required this.createdAt,
    required this.logs,
    required this.value,
    required this.streak,
    required this.bestStreak,
    required this.week,
    required this.schedule,
    this.skipNote,
    this.pausedAt,
    this.archived = false,
    this.weekDone = 0,
    this.rate = 0,
    this.totalDone = 0,
  });

  final int id;
  final String name;
  final String iconKey;
  final IconData icon;
  final int target;
  final String unit;
  final DateTime createdAt;
  final HabitSchedule schedule;
  final DateTime? pausedAt;
  final bool archived;

  /// Done days this week (for "N times per week").
  final int weekDone;

  /// Completion rate over the last 30 days (0..1).
  final double rate;
  final int totalDone;

  HabitKind get kind => habitKindOf(target, unit);
  bool get paused => pausedAt != null;
  bool get active => !paused && !archived;

  /// "ngày" or "tuần" depending on the schedule.
  String get streakUnit => schedule.isWeekly ? 'tuần' : 'ngày';

  /// Logs keyed by local-midnight day.
  final Map<DateTime, HabitLogEntry> logs;

  /// Today's value.
  final int value;
  final int streak;
  final int bestStreak;

  /// Mon..Sun of the current week.
  final List<HabitDay> week;

  /// Most recent skip reason within this week, for the subtitle.
  final String? skipNote;

  bool get doneToday => value >= target;
}

class Account {
  const Account({required this.id, required this.name, required this.balance});
  final int id;
  final String name;
  final int balance;
}

class Category {
  const Category({required this.id, required this.name, required this.iconKey, required this.isIncome, this.monthlyBudget});
  final int id;
  final String name;
  final String iconKey;
  final bool isIncome;
  final int? monthlyBudget;
}

class Txn {
  const Txn({
    required this.id,
    required this.name,
    required this.amount,
    required this.account,
    required this.at,
    required this.icon,
    this.categoryId,
  });

  final int id;

  /// Note, or category name when the note is empty.
  final String name;

  /// Negative = expense, positive = income (VND).
  final int amount;
  final String account;
  final DateTime at;
  final IconData icon;
  final int? categoryId;

  bool get isIncome => amount > 0;
}

class Budget {
  const Budget({required this.categoryId, required this.name, required this.icon, required this.used, required this.limit});
  final int categoryId;
  final String name;
  final IconData icon;
  final int used;
  final int limit;
  double get ratio => limit == 0 ? 0 : used / limit;
}

class Bill {
  const Bill({required this.id, required this.name, required this.amount, required this.due, this.autoRenew = false});
  final int id;
  final String name;

  /// Positive VND amount to pay.
  final int amount;
  final DateTime due;
  final bool autoRenew;
}

class MonthSummary {
  const MonthSummary({required this.income, required this.expense});
  final int income;

  /// Negative.
  final int expense;
}

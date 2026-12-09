import 'package:material_ui/material_ui.dart';

import 'habit_schedule.dart';
import 'habit_slots.dart';
import 'icon_registry.dart';
import 'note_text.dart';

export 'habit_schedule.dart';
export 'habit_slots.dart';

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
    this.durationMinutes,
    this.cancelledAt,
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

  /// Calendar time-block length; null = 30 minutes.
  final int? durationMinutes;
  int get blockMinutes => durationMinutes ?? 30;

  /// When the task was cancelled ("Đã huỷ"); cancelled tasks are not in
  /// [tasksProvider], only in `cancelledTasksProvider`.
  final DateTime? cancelledAt;
  bool get cancelled => cancelledAt != null;

  bool get done => completedAt != null;
  bool get recurring => recurrence != null;
  bool get isSubtask => parentId != null;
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
    this.reminderMinutes,
    this.slots = const DaySlots.once(),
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

  /// Daily reminder, minutes after midnight; null = no reminder. Only used
  /// when [slots] is "once a day".
  final int? reminderMinutes;

  /// Times within the day (each slot = one time towards [target]).
  final DaySlots slots;

  /// Done days this week (for "N times per week").
  final int weekDone;

  /// Completion rate over the last 30 days (0..1).
  final double rate;
  final int totalDone;

  HabitKind get kind => habitKindOf(target, unit);
  bool get paused => pausedAt != null;
  bool get active => !paused && !archived;

  /// "ngày", "tuần" or "lần" (custom interval) depending on the schedule.
  String get streakUnit => schedule.isWeekly ? 'tuần' : (schedule.isInterval ? 'lần' : 'ngày');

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
  const Account({required this.id, required this.name, required this.balance, this.initialBalance = 0, this.archived = false});
  final int id;
  final String name;

  /// Initial balance + all transactions (incl. transfers).
  final int balance;
  final int initialBalance;
  final bool archived;
}

class TxnCategory {
  const TxnCategory({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.isIncome,
    this.monthlyBudget,
    this.colorIndex,
    this.keywords,
  });
  final int id;
  final String name;
  final String iconKey;
  final bool isIncome;
  final int? monthlyBudget;

  /// Slot in `AppColors.series`; null = default.
  final int? colorIndex;

  /// Comma-separated quick-add keywords.
  final String? keywords;

  IconData get icon => IconRegistry.of(iconKey);
}

class Txn {
  const Txn({
    required this.id,
    required this.name,
    required this.amount,
    required this.account,
    required this.at,
    required this.icon,
    this.accountId,
    this.categoryId,
    this.categoryName,
    this.colorIndex,
    this.note = '',
    this.transferId,
    this.recurringId,
  });

  final int id;

  /// Note, or category name when the note is empty.
  final String name;

  /// Negative = expense, positive = income (VND).
  final int amount;

  /// Account name.
  final String account;
  final DateTime at;
  final IconData icon;
  final int? accountId;
  final int? categoryId;
  final String? categoryName;
  final int? colorIndex;
  final String note;

  /// Set on both legs of a transfer between accounts.
  final int? transferId;
  final int? recurringId;

  bool get isIncome => amount > 0;
  bool get isTransfer => transferId != null;
}

/// Spending (or income) of one category in a period.
class CategoryTotal {
  const CategoryTotal({required this.categoryId, required this.name, required this.iconKey, required this.total, this.colorIndex});

  /// null = uncategorised.
  final int? categoryId;
  final String name;
  final String iconKey;

  /// Positive VND.
  final int total;
  final int? colorIndex;
}

class Budget {
  const Budget({required this.categoryId, required this.name, required this.iconKey, required this.used, required this.limit, this.colorIndex});
  final int categoryId;
  final String name;
  final String iconKey;
  IconData get icon => IconRegistry.of(iconKey);
  final int used;
  final int limit;
  final int? colorIndex;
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

enum RecurringFrequency { weekly, monthly, yearly }

/// A recurring bill or income (rent, Netflix, salary…).
class Recurring {
  const Recurring({
    required this.id,
    required this.name,
    required this.amount,
    required this.frequency,
    required this.nextDue,
    this.accountId,
    this.categoryId,
    this.autoRenew = false,
    this.active = true,
  });
  final int id;
  final String name;

  /// Negative = expense.
  final int amount;
  final RecurringFrequency frequency;
  final DateTime nextDue;
  final int? accountId;
  final int? categoryId;

  /// Recorded automatically when due (no "Pay" tap needed).
  final bool autoRenew;
  final bool active;

  bool get isIncome => amount > 0;
}

class MonthSummary {
  const MonthSummary({required this.income, required this.expense});
  final int income;

  /// Negative.
  final int expense;

  int get net => income + expense;
}

class Note {
  const Note({required this.id, required this.body, required this.createdAt, required this.updatedAt, this.pinned = false});
  final int id;
  final String body;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// First non-empty line, without Markdown marks.
  String get title => plainLine(body.split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => ''));

  /// Everything after the title line, as plain text.
  String get preview {
    final lines = body.trim().split('\n');
    return lines.length < 2 ? '' : lines.skip(1).map(plainLine).where((l) => l.isNotEmpty).join('\n').trim();
  }

  /// `#tags` in the body, lower-cased.
  List<String> get tags => noteTags(body);
}

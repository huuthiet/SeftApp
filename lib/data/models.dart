import 'package:material_ui/material_ui.dart';

enum Priority { none, p3, p2, p1 }

class Measure {
  const Measure({required this.current, required this.target, required this.unit});
  final int current;
  final int target;
  final String unit;

  double get progress => target == 0 ? 0 : (current / target).clamp(0, 1).toDouble();
  Measure copyWith({int? current}) => Measure(current: current ?? this.current, target: target, unit: unit);
}

class Task {
  const Task({
    required this.id,
    required this.title,
    this.due,
    this.hasTime = false,
    this.tags = const [],
    this.priority = Priority.none,
    this.done = false,
    this.postponedCount = 0,
    this.measure,
    this.recurring = false,
  });

  final String id;
  final String title;
  final DateTime? due;
  final bool hasTime;
  final List<String> tags;
  final Priority priority;
  final bool done;
  final int postponedCount;
  final Measure? measure;
  final bool recurring;

  bool isOverdue(DateTime now) {
    if (done || due == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    return due!.isBefore(today);
  }

  Task copyWith({bool? done, Measure? measure, DateTime? due, int? postponedCount}) => Task(
        id: id,
        title: title,
        due: due ?? this.due,
        hasTime: hasTime,
        tags: tags,
        priority: priority,
        done: done ?? this.done,
        postponedCount: postponedCount ?? this.postponedCount,
        measure: measure ?? this.measure,
        recurring: recurring,
      );
}

enum HabitDay { done, skipped, missed, pending, future }

class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.icon,
    required this.streak,
    required this.week,
    this.target = 1,
    this.value = 0,
    this.unit = '',
    this.skipNote,
  });

  final String id;
  final String name;
  final IconData icon;
  final int streak;

  /// Mon..Sun of the current week.
  final List<HabitDay> week;
  final int target;
  final int value;
  final String unit;
  final String? skipNote;

  bool get doneToday => value >= target;

  Habit copyWith({int? value, int? streak, List<HabitDay>? week}) => Habit(
        id: id,
        name: name,
        icon: icon,
        streak: streak ?? this.streak,
        week: week ?? this.week,
        target: target,
        value: value ?? this.value,
        unit: unit,
        skipNote: skipNote,
      );
}

class Txn {
  const Txn({
    required this.id,
    required this.name,
    required this.amount,
    required this.account,
    required this.at,
    required this.icon,
  });

  final String id;
  final String name;

  /// Negative = expense, positive = income (VND).
  final int amount;
  final String account;
  final DateTime at;
  final IconData icon;

  bool get isIncome => amount > 0;
}

class Budget {
  const Budget({required this.name, required this.icon, required this.used, required this.limit});
  final String name;
  final IconData icon;
  final int used;
  final int limit;
  double get ratio => limit == 0 ? 0 : used / limit;
}

class Bill {
  const Bill({required this.name, required this.amount, required this.due, this.autoRenew = false});
  final String name;
  final int amount;
  final DateTime due;
  final bool autoRenew;
}

class Account {
  const Account({required this.name, required this.balance});
  final String name;
  final int balance;
}

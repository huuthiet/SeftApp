import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'mock_data.dart';
import 'models.dart';

class TasksNotifier extends Notifier<List<Task>> {
  @override
  List<Task> build() => MockData.tasks();

  void toggle(String id) =>
      state = [for (final t in state) t.id == id ? t.copyWith(done: !t.done) : t];

  void step(String id, int delta) => state = [
        for (final t in state)
          if (t.id == id && t.measure != null)
            t.copyWith(
              measure: t.measure!.copyWith(
                current: (t.measure!.current + delta).clamp(0, t.measure!.target),
              ),
            )
          else
            t,
      ];

  void snooze(String id, Duration by) => state = [
        for (final t in state)
          if (t.id == id)
            t.copyWith(
              due: (t.due ?? DateTime.now()).add(by),
              postponedCount: t.postponedCount + 1,
            )
          else
            t,
      ];

  void add(Task task) => state = [...state, task];
}

final tasksProvider = NotifierProvider<TasksNotifier, List<Task>>(TasksNotifier.new);

class HabitsNotifier extends Notifier<List<Habit>> {
  @override
  List<Habit> build() => MockData.habits();

  /// Tap on the check button: completes the habit for today (or undoes it).
  void toggleToday(String id) {
    final idx = DateTime.now().weekday - 1;
    state = [
      for (final h in state)
        if (h.id == id)
          h.copyWith(
            value: h.doneToday ? 0 : h.target,
            streak: h.doneToday ? h.streak - 1 : h.streak + 1,
            week: [
              for (var i = 0; i < 7; i++)
                i == idx ? (h.doneToday ? HabitDay.pending : HabitDay.done) : h.week[i],
            ],
          )
        else
          h,
    ];
  }
}

final habitsProvider = NotifierProvider<HabitsNotifier, List<Habit>>(HabitsNotifier.new);

class TxnsNotifier extends Notifier<List<Txn>> {
  @override
  List<Txn> build() => MockData.transactions();

  void add(Txn t) => state = [t, ...state];
}

final txnsProvider = NotifierProvider<TxnsNotifier, List<Txn>>(TxnsNotifier.new);

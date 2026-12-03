import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/reminders/reminder_planner.dart';

// Wednesday 2 Dec 2026, 10:00
final now = DateTime(2026, 12, 2, 10);
final today = DateTime(2026, 12, 2);
const on = AppSettings(notificationsEnabled: true, dailyDigest: false, habitReminders: false, billReminders: false, reviewReminder: false);

Habit habit(
  int id,
  String name, {
  int? reminder = 20 * 60,
  HabitSchedule schedule = const HabitSchedule.daily(),
  Map<DateTime, HabitLogEntry> logs = const {},
  int value = 0,
  int target = 1,
  int weekDone = 0,
  DateTime? pausedAt,
}) =>
    Habit(
      id: id,
      name: name,
      iconKey: 'check',
      icon: Icons.check,
      target: target,
      unit: target > 1 ? 'ly' : '',
      createdAt: DateTime(2026, 1, 1),
      logs: logs,
      value: value,
      streak: 3,
      bestStreak: 3,
      week: const [],
      schedule: schedule,
      reminderMinutes: reminder,
      weekDone: weekDone,
      pausedAt: pausedAt,
    );

void main() {
  test('nothing when the master switch is off', () {
    final plan = ReminderPlanner.plan(
      now: now,
      settings: const AppSettings(),
      tasks: [Task(id: 1, title: 'Họp', due: DateTime(2026, 12, 2, 15), hasTime: true)],
    );
    expect(plan, isEmpty);
  });

  group('tasks', () {
    final tasks = [
      Task(id: 1, title: 'Họp', due: DateTime(2026, 12, 2, 15), hasTime: true),
      Task(id: 2, title: 'Đã qua', due: DateTime(2026, 12, 2, 9), hasTime: true),
      Task(id: 3, title: 'Xong rồi', due: DateTime(2026, 12, 2, 16), hasTime: true, completedAt: now),
      Task(id: 4, title: 'Quá xa', due: DateTime(2026, 12, 20, 9), hasTime: true),
      Task(id: 5, title: 'Đi chợ', due: today),
      Task(id: 6, title: 'Gọi mẹ', due: DateTime(2026, 12, 3, 17), hasTime: true),
    ];

    test('timed tasks at due time minus lead, future & open only', () {
      final plan = ReminderPlanner.plan(now: now, settings: on.copyWith(taskLeadMinutes: 15), tasks: tasks);
      expect(plan.map((p) => (p.at, p.title, p.route)), [
        (DateTime(2026, 12, 2, 14, 45), 'Họp', '/task/1'),
        (DateTime(2026, 12, 3, 16, 45), 'Gọi mẹ', '/task/6'),
      ]);
      expect(plan.first.body, 'Lúc 15:00 (còn 15 phút)');
    });

    test('morning digest per day, skipping passed times and empty days', () {
      final plan = ReminderPlanner.plan(
        now: now,
        settings: on.copyWith(taskReminders: false, dailyDigest: true, digestMinutes: 8 * 60),
        tasks: tasks,
      );
      // Today's 8:00 already passed; tomorrow has one task.
      expect(plan.single.at, DateTime(2026, 12, 3, 8));
      expect(plan.single.title, 'Hôm nay có 1 việc');
      expect(plan.single.body, 'Gọi mẹ (17:00)');
    });
  });

  group('habits', () {
    test('daily at the habit time; quiet once done or skipped', () {
      final plan = ReminderPlanner.plan(
        now: now,
        settings: on.copyWith(habitReminders: true),
        habits: [
          habit(1, 'Đọc sách'),
          habit(2, 'Uống nước', target: 8, value: 8, logs: {today: HabitLogEntry(day: today, value: 8)}),
          habit(3, 'Thiền', logs: {today: HabitLogEntry(day: today, value: 0, skipped: true)}),
          habit(4, 'Không nhắc', reminder: null),
          habit(5, 'Tạm dừng', pausedAt: today),
        ],
        days: 2,
      );
      final todayPlan = plan.where((p) => p.at.day == 2).toList();
      expect(todayPlan.map((p) => (p.at, p.title)), [(DateTime(2026, 12, 2, 20), 'Đọc sách')]);
      expect(todayPlan.single.body, 'Giữ chuỗi 3 ngày');
      // Tomorrow has no logs yet: every active habit with a time.
      expect(plan.where((p) => p.at.day == 3).map((p) => p.title).toSet(), {'Đọc sách', 'Uống nước', 'Thiền'});
    });

    test('only on scheduled weekdays', () {
      final plan = ReminderPlanner.plan(
        now: now,
        settings: on.copyWith(habitReminders: true),
        habits: [habit(1, 'Gym', schedule: const HabitSchedule.weekdays({1, 3, 5}))],
      );
      // Wed 2, Fri 4, Mon 7 (7-day window from Wed).
      expect(plan.map((p) => p.at.day), [2, 4, 7]);
    });

    test('N times per week stops when this week is met', () {
      final plan = ReminderPlanner.plan(
        now: now,
        settings: on.copyWith(habitReminders: true),
        habits: [habit(1, 'Chạy bộ', schedule: const HabitSchedule.timesPerWeek(2), weekDone: 2)],
      );
      // Rest of this week skipped; next week (Mon 7, Tue 8) reminded.
      expect(plan.map((p) => p.at.day), [7, 8]);
    });
  });

  test('bills N days before due, expenses only', () {
    final plan = ReminderPlanner.plan(
      now: now,
      settings: on.copyWith(billReminders: true, billDaysBefore: 1, billMinutes: 9 * 60),
      recurrings: [
        Recurring(id: 1, name: 'Netflix', amount: -260000, frequency: RecurringFrequency.monthly, nextDue: DateTime(2026, 12, 5)),
        Recurring(id: 2, name: 'Lương', amount: 15000000, frequency: RecurringFrequency.monthly, nextDue: DateTime(2026, 12, 5)),
        Recurring(id: 3, name: 'Điện', amount: -500000, frequency: RecurringFrequency.monthly, nextDue: DateTime(2026, 12, 2)),
        Recurring(
            id: 4, name: 'Gym', amount: -300000, frequency: RecurringFrequency.monthly, nextDue: DateTime(2026, 12, 4), autoRenew: true),
      ],
    );
    expect(plan.map((p) => (p.at, p.title, p.body)), [
      (DateTime(2026, 12, 3, 9), 'Gym · 300.000đ', 'Tự động ghi ngày mai'),
      (DateTime(2026, 12, 4, 9), 'Netflix · 260.000đ', 'Đến hạn ngày mai'),
    ]);
  });

  test('capped below the iOS pending limit, earliest first', () {
    final many = [
      for (var i = 0; i < 80; i++) Task(id: i, title: 'Việc $i', due: DateTime(2026, 12, 3, 8).add(Duration(minutes: i)), hasTime: true),
    ];
    final plan = ReminderPlanner.plan(now: now, settings: on, tasks: many.reversed.toList());
    expect(plan, hasLength(ReminderPlanner.maxPending));
    expect(plan.first.title, 'Việc 0');
  });
}

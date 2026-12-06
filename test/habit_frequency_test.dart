import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/habit_stats.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/reminders/reminder_planner.dart';

void main() {
  final start = DateTime(2026, 12, 3); // Thursday

  group('custom interval schedule', () {
    test('every 2 days from the start date', () {
      final s = HabitSchedule.interval(2, IntervalUnit.day, start);
      expect(s.isScheduled(DateTime(2026, 12, 2)), isFalse); // before start
      expect(s.isScheduled(start), isTrue);
      expect(s.isScheduled(DateTime(2026, 12, 4)), isFalse);
      expect(s.isScheduled(DateTime(2026, 12, 5)), isTrue);
      expect(s.isScheduled(DateTime(2027, 1, 2)), isTrue); // 30 days later
      expect(s.label(), 'Mỗi 2 ngày');
      expect(s.showOn(DateTime(2026, 12, 4)), isFalse);
    });

    test('every 2 weeks keeps the weekday', () {
      final s = HabitSchedule.interval(2, IntervalUnit.week, start);
      expect(s.isScheduled(DateTime(2026, 12, 10)), isFalse);
      expect(s.isScheduled(DateTime(2026, 12, 17)), isTrue);
      expect(s.isScheduled(DateTime(2026, 12, 18)), isFalse);
      expect(s.label(), 'Mỗi 2 tuần (T5)');
    });

    test('monthly on the 31st clamps to the month end', () {
      final s = HabitSchedule.interval(1, IntervalUnit.month, DateTime(2027, 1, 31));
      expect(s.isScheduled(DateTime(2027, 2, 28)), isTrue);
      expect(s.isScheduled(DateTime(2027, 3, 31)), isTrue);
      expect(s.isScheduled(DateTime(2027, 4, 30)), isTrue);
      expect(s.isScheduled(DateTime(2027, 4, 29)), isFalse);
      expect(s.label(), 'Hằng tháng (ngày 31)');
      final q = HabitSchedule.interval(3, IntervalUnit.month, DateTime(2027, 1, 15));
      expect(q.nextOn(DateTime(2027, 1, 16)), DateTime(2027, 4, 15));
    });

    test('encode / parse round trip; bad rules fall back to daily', () {
      final s = HabitSchedule.interval(3, IntervalUnit.week, start);
      expect(s.encode(), 'every:3:w:2026-12-03');
      final p = HabitSchedule.parse(s.encode());
      expect([p.kind, p.every, p.unit, p.start], [HabitScheduleKind.interval, 3, IntervalUnit.week, start]);
      expect(HabitSchedule.parse('every:1:d:2026-12-03').kind, HabitScheduleKind.daily);
      expect(HabitSchedule.parse('every:x:d:2026-12-03').kind, HabitScheduleKind.daily);
      expect(HabitSchedule.parse('every:2:y:2026-12-03').kind, HabitScheduleKind.daily);
    });

    test('streak counts scheduled days only', () {
      final s = HabitSchedule.interval(2, IntervalUnit.day, start);
      final logs = {
        for (final d in [3, 5, 7]) DateTime(2026, 12, d): HabitLogEntry(day: DateTime(2026, 12, d), value: 1),
      };
      // 8 Dec is not scheduled, 9 Dec (today) still pending.
      expect(HabitStats.currentStreak(logs, 1, start, DateTime(2026, 12, 9, 10), schedule: s), 3);
      // 9 Dec missed → broken on the 10th.
      expect(HabitStats.currentStreak(logs, 1, start, DateTime(2026, 12, 10, 10), schedule: s), 0);
    });
  });

  group('times within the day', () {
    test('every 2 h from 08:00 to 22:00 → 8 slots', () {
      const s = DaySlots.every(120, 8 * 60, 22 * 60);
      expect(s.minutes.map(DaySlots.hm), ['08:00', '10:00', '12:00', '14:00', '16:00', '18:00', '20:00', '22:00']);
      expect(s.label(), 'Mỗi 2 giờ, 08:00–22:00');
      expect(DaySlots.parse(s.encode()).minutes, s.minutes);
    });

    test('every 90 min ends on the last slot before the end time', () {
      const s = DaySlots.every(90, 9 * 60, 12 * 60 + 30);
      expect(s.minutes.map(DaySlots.hm), ['09:00', '10:30', '12:00']);
      expect(s.label(), 'Mỗi 1 giờ 30 phút, 09:00–12:00');
    });

    test('chosen times are sorted, de-duplicated and capped', () {
      const s = DaySlots.at([21 * 60, 7 * 60, 12 * 60, 7 * 60], remind: false);
      expect(s.minutes, [420, 720, 1260]);
      expect(s.encode(), 'at:420,720,1260:q');
      final p = DaySlots.parse('at:420,720,1260:q');
      expect([p.kind, p.remind, p.count], [DaySlotsKind.at, false, 3]);
      expect(DaySlots.every(15, 0, 23 * 60).count, DaySlots.maxSlots);
    });

    test('bad rules fall back to once', () {
      for (final r in [null, '', 'every:5:0-600', 'every:60:abc', 'at:', 'x']) {
        expect(DaySlots.parse(r).isOnce, isTrue, reason: r);
      }
    });

    test('target is spread over the slots', () {
      const s = DaySlots.every(120, 8 * 60, 22 * 60); // 8 slots
      expect([for (var i = 0; i < 8; i++) s.expectedBy(i, 8)], [1, 2, 3, 4, 5, 6, 7, 8]);
      expect([for (var i = 0; i < 8; i++) s.expectedBy(i, 2000)], [250, 500, 750, 1000, 1250, 1500, 1750, 2000]);
    });
  });

  group('slot reminders', () {
    final now = DateTime(2026, 12, 3, 11); // Thu 11:00
    const settings = AppSettings(notificationsEnabled: true, dailyDigest: false, billReminders: false, reviewReminder: false);
    Habit water({int value = 0, bool remind = true, HabitSchedule schedule = const HabitSchedule.daily()}) => Habit(
          id: 1,
          name: 'Uống nước',
          iconKey: 'water',
          icon: Icons.water_drop,
          target: 8,
          unit: 'lần',
          createdAt: DateTime(2026, 1, 1),
          logs: {if (value > 0) DateTime(2026, 12, 3): HabitLogEntry(day: DateTime(2026, 12, 3), value: value)},
          value: value,
          streak: 0,
          bestStreak: 0,
          week: const [],
          schedule: schedule,
          reminderMinutes: 20 * 60, // ignored when slots are set
          slots: DaySlots.every(120, 8 * 60, 22 * 60, remind: remind),
        );

    List<String> plan(Habit h) =>
        ReminderPlanner.plan(now: now, settings: settings, habits: [h]).map((r) => '${r.at.day} ${DaySlots.hm(r.at.hour * 60 + r.at.minute)}').toList();

    test('one per remaining slot today + all of tomorrow', () {
      final p = plan(water());
      expect(p.where((x) => x.startsWith('3 ')), ['3 12:00', '3 14:00', '3 16:00', '3 18:00', '3 20:00', '3 22:00']);
      expect(p.where((x) => x.startsWith('4 ')), hasLength(8));
      expect(p.where((x) => x.startsWith('5 ')), isEmpty); // only 2 days ahead
    });

    test('quiet for slots already covered by progress', () {
      // 4 done by 11:00 → covers up to the 14:00 slot.
      expect(plan(water(value: 4)).where((x) => x.startsWith('3 ')), ['3 16:00', '3 18:00', '3 20:00', '3 22:00']);
      expect(plan(water(value: 8)).where((x) => x.startsWith('3 ')), isEmpty);
    });

    test('off when slot reminders are off or the day is not scheduled', () {
      expect(plan(water(remind: false)), isEmpty);
      expect(plan(water(schedule: HabitSchedule.interval(2, IntervalUnit.day, DateTime(2026, 12, 4)))).where((x) => x.startsWith('3 ')), isEmpty);
    });

    test('reminder body counts the slot', () {
      final r = ReminderPlanner.plan(now: now, settings: settings, habits: [water(value: 4)]).first;
      expect(r.body, 'Lần 5/8 · 16:00 · đã làm 4/8 lần');
    });
  });
}

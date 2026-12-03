import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/habit_stats.dart';
import 'package:seft_app/data/models.dart';

void main() {
  // Wednesday 2 Dec 2026, 10:00
  final now = DateTime(2026, 12, 2, 10);
  final created = DateTime(2026, 11, 1);
  DateTime d(int month, int day) => DateTime(2026, month, day);
  HabitLogEntry done(DateTime day, [int v = 1]) => HabitLogEntry(day: day, value: v);
  HabitLogEntry skip(DateTime day) => HabitLogEntry(day: day, value: 0, skipped: true);
  Map<DateTime, HabitLogEntry> logs(List<HabitLogEntry> entries) => {for (final e in entries) e.day: e};

  group('currentStreak', () {
    test('today pending does not break the streak', () {
      final l = logs([done(d(11, 29)), done(d(11, 30)), done(d(12, 1))]);
      expect(HabitStats.currentStreak(l, 1, created, now), 3);
    });

    test('today done counts', () {
      final l = logs([done(d(12, 1)), done(d(12, 2))]);
      expect(HabitStats.currentStreak(l, 1, created, now), 2);
    });

    test('skipped day keeps the streak but does not add to it', () {
      final l = logs([done(d(11, 29)), skip(d(11, 30)), done(d(12, 1))]);
      expect(HabitStats.currentStreak(l, 1, created, now), 2);
    });

    test('missed day breaks the streak', () {
      final l = logs([done(d(11, 28)), done(d(11, 30)), done(d(12, 1))]);
      expect(HabitStats.currentStreak(l, 1, created, now), 2);
    });

    test('value below target is not done', () {
      final l = logs([done(d(11, 30), 8), done(d(12, 1), 3)]);
      expect(HabitStats.currentStreak(l, 8, created, now), 0);
    });
  });

  test('bestStreak finds the longest run', () {
    final l = logs([
      for (var i = 1; i <= 5; i++) done(d(11, i)),
      for (var i = 10; i <= 12; i++) done(d(11, i)),
    ]);
    expect(HabitStats.bestStreak(l, 1, created, now), 5);
  });

  test('week marks done / skipped / missed / pending / future', () {
    // Week of Mon 30 Nov .. Sun 6 Dec
    final l = logs([done(d(11, 30)), skip(d(12, 1))]);
    expect(HabitStats.week(l, 1, created, DateTime(2026, 12, 3, 9)), [
      HabitDay.done, // Mon
      HabitDay.skipped, // Tue
      HabitDay.missed, // Wed
      HabitDay.pending, // Thu (today)
      HabitDay.future,
      HabitDay.future,
      HabitDay.future,
    ]);
  });

  group('weekday schedule (Mon/Wed/Fri)', () {
    const mwf = HabitSchedule.weekdays({1, 3, 5});

    test('unscheduled days do not break the streak', () {
      // Fri 27, Mon 30, (Tue 1 off) — today Wed 2 pending
      final l = logs([done(d(11, 27)), done(d(11, 30))]);
      expect(HabitStats.currentStreak(l, 1, created, now, schedule: mwf), 2);
    });

    test('a missed scheduled day breaks it', () {
      // Wed 25 done, Fri 27 missed, Mon 30 done
      final l = logs([done(d(11, 25)), done(d(11, 30))]);
      expect(HabitStats.currentStreak(l, 1, created, now, schedule: mwf), 1);
    });

    test('week shows off days', () {
      final l = logs([done(d(11, 30))]);
      expect(HabitStats.week(l, 1, created, now, schedule: mwf), [
        HabitDay.done, HabitDay.off, HabitDay.pending, HabitDay.future, //
        HabitDay.future, HabitDay.future, HabitDay.future,
      ]);
    });

    test('rate only counts scheduled days', () {
      final c = DateTime(2026, 11, 23); // Monday
      // scheduled past days: 23, 25, 27, 30 → 3 done
      final l = logs([done(d(11, 23)), done(d(11, 25)), done(d(11, 30))]);
      expect(HabitStats.rate(l, 1, c, now, schedule: mwf), 0.75);
    });
  });

  group('3 times per week', () {
    const three = HabitSchedule.timesPerWeek(3);
    final c = DateTime(2026, 11, 16); // Monday

    test('streak counts weeks; current week in progress does not break', () {
      final l = logs([
        done(d(11, 16)), done(d(11, 18)), done(d(11, 20)), // week 1 ✓
        done(d(11, 23)), done(d(11, 24)), done(d(11, 29)), // week 2 ✓
        done(d(11, 30)), // current week: 1/3 so far
      ]);
      expect(HabitStats.currentStreak(l, 1, c, now, schedule: three), 2);
      expect(HabitStats.bestStreak(l, 1, c, now, schedule: three), 2);
      expect(HabitStats.doneInWeek(l, 1, d(11, 30)), 1);
    });

    test('a week below target breaks it', () {
      final l = logs([done(d(11, 16)), done(d(11, 17)), done(d(11, 18)), done(d(11, 23))]);
      expect(HabitStats.currentStreak(l, 1, c, now, schedule: three), 0);
      expect(HabitStats.bestStreak(l, 1, c, now, schedule: three), 1);
    });

    test('no single day is "missed"', () {
      expect(HabitStats.week(logs([]), 1, c, now, schedule: three).take(3), [HabitDay.off, HabitDay.off, HabitDay.pending]);
    });
  });

  group('HabitSchedule', () {
    test('parse / encode / label', () {
      expect(HabitSchedule.parse(null).kind, HabitScheduleKind.daily);
      expect(HabitSchedule.parse('weekdays:1,3,5').encode(), 'weekdays:1,3,5');
      expect(HabitSchedule.parse('weekdays:1,3,5').label(), 'T2, T4, T6');
      expect(HabitSchedule.parse('weekdays:1,2,3,4,5').label(), 'Ngày thường (T2–T6)');
      expect(HabitSchedule.parse('weekly:3').label(), '3 lần/tuần');
      expect(HabitSchedule.parse('weekly:7').kind, HabitScheduleKind.daily);
      expect(HabitSchedule.parse('nonsense').kind, HabitScheduleKind.daily);
      expect(const HabitSchedule.daily().encode(), isNull);
    });

    test('kind from target/unit', () {
      expect(habitKindOf(1, ''), HabitKind.check);
      expect(habitKindOf(8, 'ly'), HabitKind.count);
      expect(habitKindOf(30, 'phút'), HabitKind.duration);
    });
  });

  test('rate ignores today while pending', () {
    final c = DateTime(2026, 11, 29);
    final l = logs([done(d(11, 29)), skip(d(11, 30)), done(d(12, 1))]);
    expect(HabitStats.rate(l, 1, c, now), 1.0);
  });
}

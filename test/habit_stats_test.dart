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

  test('rate ignores today while pending', () {
    final c = DateTime(2026, 11, 29);
    final l = logs([done(d(11, 29)), skip(d(11, 30)), done(d(12, 1))]);
    expect(HabitStats.rate(l, 1, c, now), 1.0);
  });
}

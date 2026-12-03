import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/recurrence.dart';

void main() {
  // Wednesday 2 Dec 2026
  final now = DateTime(2026, 12, 2, 10);

  group('parse / encode', () {
    test('round-trips all kinds', () {
      for (final rule in ['daily', 'weekly:1,3,5', 'monthly', 'yearly', 'every:3']) {
        expect(Recurrence.parse(rule)!.encode(), rule);
      }
    });

    test('rejects garbage', () {
      expect(Recurrence.parse(null), isNull);
      expect(Recurrence.parse(''), isNull);
      expect(Recurrence.parse('weekly:'), isNull);
      expect(Recurrence.parse('every:0'), isNull);
      expect(Recurrence.parse('hourly'), isNull);
    });

    test('labels', () {
      expect(Recurrence.parse('daily')!.label(), 'Hằng ngày');
      expect(Recurrence.workdays.label(), 'Ngày thường (T2–T6)');
      expect(Recurrence.parse('weekly:3')!.label(), 'Hằng tuần (T4)');
      expect(Recurrence.parse('weekly:1,3,5')!.label(), 'T2, T4, T6');
    });
  });

  group('next', () {
    test('daily keeps the time of day', () {
      expect(const Recurrence.daily().next(DateTime(2026, 12, 2, 7, 30), now), DateTime(2026, 12, 3, 7, 30));
    });

    test('completed late jumps past today, not into the past', () {
      expect(const Recurrence.daily().next(DateTime(2026, 11, 25), now), DateTime(2026, 12, 3));
    });

    test('completed early continues from the due date', () {
      expect(const Recurrence.daily().next(DateTime(2026, 12, 5), now), DateTime(2026, 12, 6));
    });

    test('weekly picks the next listed weekday', () {
      const mwf = Recurrence.weekly({1, 3, 5});
      expect(mwf.next(DateTime(2026, 12, 2), now), DateTime(2026, 12, 4)); // Wed -> Fri
      expect(mwf.next(DateTime(2026, 12, 4), DateTime(2026, 12, 4)), DateTime(2026, 12, 7)); // Fri -> Mon
    });

    test('monthly keeps day of month and clamps', () {
      expect(const Recurrence.monthly().next(DateTime(2026, 12, 5), now), DateTime(2027, 1, 5));
      expect(const Recurrence.monthly().next(DateTime(2027, 1, 31), DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      // late completion skips missed months but keeps the 31st where possible
      expect(const Recurrence.monthly().next(DateTime(2026, 10, 31), now), DateTime(2026, 12, 31));
    });

    test('yearly and every N days', () {
      expect(const Recurrence.yearly().next(DateTime(2026, 12, 2), now), DateTime(2027, 12, 2));
      expect(const Recurrence.everyNDays(3).next(DateTime(2026, 11, 27), now), DateTime(2026, 12, 3));
    });
  });
}

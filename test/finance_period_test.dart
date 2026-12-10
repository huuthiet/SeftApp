import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/finance_period.dart';

void main() {
  final now = DateTime(2026, 12, 10);

  test('month: range, label, previous / next', () {
    final p = FinancePeriod.month(DateTime(2026, 6, 15));
    expect([p.from, p.to], [DateTime(2026, 6), DateTime(2026, 7)]);
    expect(p.label(now), 'Tháng 6');
    expect(p.inSentence(now), 'tháng 6');
    expect(FinancePeriod.thisMonth(now).inSentence(now), 'tháng này');
    expect(p.previous, FinancePeriod.month(DateTime(2026, 5)));
    expect(FinancePeriod.month(DateTime(2026, 1)).previous!.label(now), 'Tháng 12/2025');
    expect(p.previousLabel, 'tháng trước');
  });

  test('several months: inclusive range, any order, steps by its length', () {
    final p = FinancePeriod.months(DateTime(2026, 6), DateTime(2026, 3));
    expect(p.kind, PeriodKind.months);
    expect([p.from, p.to], [DateTime(2026, 3), DateTime(2026, 7)]);
    expect(p.monthCount, 4);
    expect(p.label(now), 'T3–T6');
    expect(p.previous!.label(now), 'T11/2025–T2');
    expect(p.next!.label(now), 'T7–T10');
    expect(p.previousLabel, '4 tháng trước đó');
    expect(FinancePeriod.months(DateTime(2025, 11), DateTime(2026, 2)).label(now), 'T11/2025–T2');
    // One month picked twice is just that month.
    expect(FinancePeriod.months(DateTime(2026, 5), DateTime(2026, 5)), FinancePeriod.month(DateTime(2026, 5)));
  });

  test('year and all', () {
    final y = FinancePeriod.year(2025);
    expect([y.from, y.to], [DateTime(2025), DateTime(2026)]);
    expect(y.label(now), 'Năm 2025');
    expect(FinancePeriod.year(2026).inSentence(now), 'năm nay');
    expect(y.next, FinancePeriod.year(2026));
    expect(FinancePeriod.year(2026).includesNow(now), isTrue);

    final all = FinancePeriod.all;
    expect(all.label(now), 'Tất cả');
    expect(all.previous, isNull);
    expect(all.next, isNull);
    expect(all.previousLabel, isNull);
    expect(all.includesNow(now), isTrue);
  });
}

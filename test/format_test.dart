import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/core/utils/format.dart';
import 'package:seft_app/features/finance/finance_screen.dart' show compactVnd;
import 'package:seft_app/features/finance/finance_widgets.dart' show parseVnd;

void main() {
  // Thursday 3 Dec 2026
  final now = DateTime(2026, 12, 3, 10);

  test('formatVnd', () {
    expect(formatVnd(145000), '145.000đ');
    expect(formatVnd(-45000), '−45.000đ');
    expect(formatVnd(15000000, signed: true), '+15.000.000đ');
    expect(formatVnd(-30000, signed: true), '−30.000đ');
  });

  test('formatDayLabel', () {
    expect(formatDayLabel(DateTime(2026, 12, 3), now: now), 'Hôm nay');
    expect(formatDayLabel(DateTime(2026, 12, 4), now: now), 'Ngày mai');
    expect(formatDayLabel(DateTime(2026, 12, 2), now: now), 'Hôm qua');
    expect(formatDayLabel(DateTime(2026, 12, 7), now: now), 'T2 7/12');
    expect(formatDayLabel(DateTime(2027, 1, 3), now: now), 'CN 3/1/2027');
  });

  test('formatDayInSentence keeps weekday labels capitalised', () {
    expect(formatDayInSentence(DateTime(2026, 12, 4), now: now), 'ngày mai');
    expect(formatDayInSentence(DateTime(2026, 8, 5), now: now), 'T4 5/8');
    expect(formatDayInSentence(DateTime(2026, 12, 6), now: now), 'CN 6/12');
  });

  test('formatDayWithDate adds the date to relative labels only', () {
    expect(formatDayWithDate(DateTime(2026, 12, 2), now: now), 'Hôm qua · T4 2/12');
    expect(formatDayWithDate(DateTime(2026, 12, 1), now: now), 'T3 1/12');
  });

  test('parseVnd / compactVnd', () {
    expect(parseVnd('1.500.000'), 1500000);
    expect(parseVnd('-50.000'), -50000);
    expect(parseVnd('−50.000'), -50000);
    expect(parseVnd(''), isNull);
    expect(compactVnd(1500000), '1,5tr');
    expect(compactVnd(32000000), '32tr');
    expect(compactVnd(850000), '850k');
    expect(compactVnd(-1200000), '−1,2tr');
  });
}

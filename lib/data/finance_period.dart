import '../core/utils/dates.dart';

/// What the finance screens add up: one month, a range of months, a year or
/// everything (bug video _11: only one month at a time before).
enum PeriodKind { month, months, year, all }

/// A half-open time range [from, to) with how it was picked.
class FinancePeriod {
  const FinancePeriod._(this.kind, this.from, this.to);

  /// One calendar month.
  factory FinancePeriod.month(DateTime month) => FinancePeriod._(PeriodKind.month, startOfMonth(month), startOfNextMonth(month));

  /// Months [first] … [last], both included (order does not matter). A
  /// single month becomes [FinancePeriod.month].
  factory FinancePeriod.months(DateTime first, DateTime last) {
    var a = startOfMonth(first), b = startOfMonth(last);
    if (b.isBefore(a)) (a, b) = (b, a);
    if (a == b) return FinancePeriod.month(a);
    return FinancePeriod._(PeriodKind.months, a, startOfNextMonth(b));
  }

  factory FinancePeriod.year(int year) => FinancePeriod._(PeriodKind.year, DateTime(year), DateTime(year + 1));

  /// Everything ever recorded.
  static final all = FinancePeriod._(PeriodKind.all, DateTime(1970), DateTime(9999));

  static FinancePeriod thisMonth([DateTime? now]) => FinancePeriod.month(now ?? DateTime.now());

  final PeriodKind kind;
  final DateTime from;
  final DateTime to;

  /// Number of calendar months covered (not meaningful for [PeriodKind.all]).
  int get monthCount => (to.year - from.year) * 12 + to.month - from.month;

  /// The last month in the range.
  DateTime get lastMonth => DateTime(to.year, to.month - 1);

  bool get isMonth => kind == PeriodKind.month;

  /// The same length right before, for "vs last period"; null for [all].
  FinancePeriod? get previous => switch (kind) {
        PeriodKind.month => FinancePeriod.month(DateTime(from.year, from.month - 1)),
        PeriodKind.months => FinancePeriod._(kind, DateTime(from.year, from.month - monthCount), from),
        PeriodKind.year => FinancePeriod.year(from.year - 1),
        PeriodKind.all => null,
      };

  /// The same length right after; null for [all].
  FinancePeriod? get next => switch (kind) {
        PeriodKind.month => FinancePeriod.month(to),
        PeriodKind.months => FinancePeriod._(kind, to, DateTime(to.year, to.month + monthCount)),
        PeriodKind.year => FinancePeriod.year(from.year + 1),
        PeriodKind.all => null,
      };

  /// What [previous] is called in "so với …"; null when there is none.
  String? get previousLabel => switch (kind) {
        PeriodKind.month => 'tháng trước',
        PeriodKind.months => '$monthCount tháng trước đó',
        PeriodKind.year => 'năm trước',
        PeriodKind.all => null,
      };

  /// Whether the period already reaches today (no point going further).
  bool includesNow([DateTime? now]) => !(now ?? DateTime.now()).isBefore(from) && (now ?? DateTime.now()).isBefore(to);

  /// "Tháng 6", "Tháng 6/2025", "T3–T6", "T11/2025–T2/2026", "Năm 2026", "Tất cả".
  String label([DateTime? now]) {
    final y = (now ?? DateTime.now()).year;
    String m(DateTime d, String prefix) => '$prefix${d.month}${d.year != y ? '/${d.year}' : ''}';
    return switch (kind) {
      PeriodKind.month => m(from, 'Tháng '),
      PeriodKind.months => from.year == lastMonth.year
          ? 'T${from.month}–T${lastMonth.month}${from.year != y ? '/${from.year}' : ''}'
          : '${m(from, 'T')}–${m(lastMonth, 'T')}',
      PeriodKind.year => 'Năm ${from.year}',
      PeriodKind.all => 'Tất cả',
    };
  }

  /// For sentences: "tháng này", "tháng 6", "năm 2026", "T3–T6", "từ trước đến nay".
  String inSentence([DateTime? now]) {
    final n = now ?? DateTime.now();
    return switch (kind) {
      PeriodKind.month => from == startOfMonth(n) ? 'tháng này' : label(n).replaceFirst('Tháng', 'tháng'),
      PeriodKind.year => from.year == n.year ? 'năm nay' : 'năm ${from.year}',
      PeriodKind.months => label(n),
      PeriodKind.all => 'từ trước đến nay',
    };
  }

  @override
  bool operator ==(Object other) => other is FinancePeriod && other.kind == kind && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(kind, from, to);
}

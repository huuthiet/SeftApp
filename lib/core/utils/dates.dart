/// Date helpers. All "day" values are local midnight.
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime today() => dayOf(DateTime.now());

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

DateTime startOfNextMonth(DateTime d) => DateTime(d.year, d.month + 1);

/// Monday of the week containing [d].
DateTime startOfWeek(DateTime d) => dayOf(d).subtract(Duration(days: d.weekday - 1));

/// Adds whole calendar days (DST-safe, unlike adding a Duration).
DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days, d.hour, d.minute);

/// Same day next month, clamped (31 Jan -> 28/29 Feb).
DateTime addMonths(DateTime d, int months) {
  final target = DateTime(d.year, d.month + months);
  final lastDay = DateTime(target.year, target.month + 1, 0).day;
  return DateTime(target.year, target.month, d.day > lastDay ? lastDay : d.day, d.hour, d.minute);
}

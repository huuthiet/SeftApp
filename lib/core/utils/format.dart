import 'package:intl/intl.dart';

final _vnd = NumberFormat.decimalPattern('vi');

/// 145000 -> "145.000đ". With [signed], prefixes "+" / "−".
String formatVnd(int amount, {bool signed = false}) {
  final body = '${_vnd.format(amount.abs())}đ';
  if (!signed || amount == 0) return amount < 0 ? '−$body' : body;
  return amount > 0 ? '+$body' : '−$body';
}

/// 1.500.000 → "1,5tr"; 850000 → "850k".
String compactVnd(int v) {
  if (v < 0) return '−${compactVnd(-v)}';
  if (v >= 1000000) {
    final m = v / 1000000;
    return '${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1).replaceAll('.', ',')}tr';
  }
  if (v >= 1000) return '${(v / 1000).round()}k';
  return '$v';
}

const _weekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];
const weekdayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// "Thứ Tư, 2 tháng 12"
String formatLongDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} tháng ${d.month}';

/// "Hôm nay", "Ngày mai", "Hôm qua", otherwise "T5 3/12" (adds the year if different).
String formatDayLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  return switch (diff) {
    0 => 'Hôm nay',
    1 => 'Ngày mai',
    -1 => 'Hôm qua',
    _ => '${weekdayShort[d.weekday - 1]} ${d.day}/${d.month}${d.year != n.year ? '/${d.year}' : ''}',
  };
}

/// Day label for use mid-sentence: "hôm nay", "ngày mai", but "T5 3/12".
String formatDayInSentence(DateTime d, {DateTime? now}) {
  final label = formatDayLabel(d, now: now);
  return label.startsWith(RegExp('T[2-7] |CN ')) ? label : label.toLowerCase();
}

/// Relative label with the date when relative: "Hôm qua · T3 1/12";
/// plain "T3 1/12" otherwise.
String formatDayWithDate(DateTime d, {DateTime? now}) {
  final label = formatDayLabel(d, now: now);
  if (label.startsWith(RegExp('T[2-7] |CN '))) return label;
  return '$label · ${weekdayShort[d.weekday - 1]} ${d.day}/${d.month}';
}

/// Day label plus time when [hasTime], e.g. "Ngày mai · 17:00".
String formatDue(DateTime d, {bool hasTime = false}) => hasTime ? '${formatDayLabel(d)} · ${formatTime(d)}' : formatDayLabel(d);

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 11) return 'Chào buổi sáng!';
  if (h < 14) return 'Chào buổi trưa!';
  if (h < 18) return 'Chào buổi chiều!';
  return 'Chào buổi tối!';
}

/// Money typed by hand: "80000", "80.000", "80k", "1,5tr" -> VND (0 when
/// it can't be read).
int parseMoney(String text) {
  final t = text.trim().toLowerCase().replaceAll(' ', '');
  final m = RegExp(r'^(\d+(?:[.,]\d+)?)(k|nghìn|tr|triệu)$').firstMatch(t);
  if (m != null) {
    final n = double.parse(m.group(1)!.replaceAll(',', '.'));
    return (n * (m.group(2)!.startsWith('k') || m.group(2) == 'nghìn' ? 1000 : 1000000)).round();
  }
  final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? 0 : int.parse(digits);
}

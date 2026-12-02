import 'package:intl/intl.dart';

final _vnd = NumberFormat.decimalPattern('vi');

/// 145000 -> "145.000đ". With [signed], prefixes "+" / "−".
String formatVnd(int amount, {bool signed = false}) {
  final body = '${_vnd.format(amount.abs())}đ';
  if (!signed || amount == 0) return amount < 0 ? '−$body' : body;
  return amount > 0 ? '+$body' : '−$body';
}

const _weekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];
const weekdayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// "Thứ Tư, 2 tháng 12"
String formatLongDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} tháng ${d.month}';

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 11) return 'Chào buổi sáng!';
  if (h < 14) return 'Chào buổi trưa!';
  if (h < 18) return 'Chào buổi chiều!';
  return 'Chào buổi tối!';
}

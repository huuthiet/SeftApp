import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../data/recurrence.dart';

/// Wraps a sheet result so "cleared" (value == null) differs from "cancelled"
/// (the sheet returns null).
class Picked<T> {
  const Picked(this.value);
  final T? value;
}

/// Quick date choices: today / tomorrow / weekend / next week / pick… / none.
Future<Picked<DateTime>?> showScheduleSheet(
  BuildContext context, {
  String title = 'Hoãn đến',
  DateTime? current,
  bool allowClear = false,
}) {
  return showModalBottomSheet<Picked<DateTime>>(
    context: context,
    useSafeArea: true,
    builder: (context) {
      final c = context.colors;
      final t = today();
      final saturday = addDays(t, t.weekday >= 6 ? 13 - t.weekday : 6 - t.weekday);
      final nextMonday = addDays(t, 8 - t.weekday);
      final options = <(IconData, String, DateTime)>[
        (Icons.today_outlined, 'Hôm nay', t),
        (Icons.wb_sunny_outlined, 'Ngày mai', addDays(t, 1)),
        (Icons.weekend_outlined, 'Cuối tuần', saturday),
        (Icons.next_week_outlined, 'Tuần sau', nextMonday),
      ];

      Widget tile(IconData icon, String label, String? trailing, VoidCallback onTap, {Color? color}) => ListTile(
            leading: Icon(icon, color: color ?? c.primary),
            title: Text(label, style: AppText.bodyMedium.copyWith(color: color ?? c.text)),
            trailing: trailing == null ? null : Text(trailing, style: AppText.label.copyWith(color: c.textMuted)),
            onTap: onTap,
          );

      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: AppText.title.copyWith(color: c.text)),
          ),
          for (final (icon, label, day) in options)
            tile(icon, label, '${weekdayShort[day.weekday - 1]} ${day.day}/${day.month}',
                () => Navigator.pop(context, Picked(day))),
          tile(Icons.calendar_month_outlined, 'Chọn ngày…', null, () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: current ?? addDays(t, 1),
              firstDate: addDays(t, -365),
              lastDate: addDays(t, 365 * 5),
            );
            if (picked != null && context.mounted) Navigator.pop(context, Picked(picked));
          }),
          if (allowClear)
            tile(Icons.inbox_outlined, 'Bỏ hạn (chuyển vào Inbox)', null, () => Navigator.pop(context, const Picked<DateTime>(null)),
                color: c.textMuted),
        ]),
      );
    },
  );
}

/// Recurrence picker: presets + custom weekdays.
Future<Picked<Recurrence>?> showRecurrenceSheet(BuildContext context, {Recurrence? current, DateTime? due}) {
  return showModalBottomSheet<Picked<Recurrence>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _RecurrenceSheet(current: current, due: due),
  );
}

class _RecurrenceSheet extends StatefulWidget {
  const _RecurrenceSheet({this.current, this.due});
  final Recurrence? current;
  final DateTime? due;

  @override
  State<_RecurrenceSheet> createState() => _RecurrenceSheetState();
}

class _RecurrenceSheetState extends State<_RecurrenceSheet> {
  late final Set<int> _days = {
    if (widget.current?.kind == RecurrenceKind.weekly) ...widget.current!.weekdays,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dueWeekday = (widget.due ?? DateTime.now()).weekday;
    final presets = <(String, Recurrence?)>[
      ('Không lặp lại', null),
      ('Hằng ngày', const Recurrence.daily()),
      ('Ngày thường (T2–T6)', Recurrence.workdays),
      ('Hằng tuần (${weekdayShort[dueWeekday - 1]})', Recurrence.weekly({dueWeekday})),
      ('Hằng tháng', const Recurrence.monthly()),
      ('Hằng năm', const Recurrence.yearly()),
    ];
    final currentRule = widget.current?.encode();

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Lặp lại', style: AppText.title.copyWith(color: c.text)),
        ),
        for (final (label, rule) in presets)
          ListTile(
            title: Text(label, style: AppText.bodyMedium.copyWith(color: c.text)),
            trailing: rule?.encode() == currentRule ? Icon(Icons.check_rounded, color: c.primary) : null,
            onTap: () => Navigator.pop(context, Picked(rule)),
          ),
        Divider(color: c.border, height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('Chọn thứ trong tuần', style: AppText.label.copyWith(color: c.textMuted)),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var d = 1; d <= 7; d++)
                _DayToggle(
                  label: weekdayShort[d - 1],
                  selected: _days.contains(d),
                  onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(
            onPressed: _days.isEmpty ? null : () => Navigator.pop(context, Picked(Recurrence.weekly({..._days}))),
            child: const Text('Áp dụng'),
          ),
        ),
      ]),
    );
  }
}

class _DayToggle extends StatelessWidget {
  const _DayToggle({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? c.primary : c.surface2,
        ),
        child: Text(label, style: AppText.label.copyWith(color: selected ? c.onPrimary : c.text)),
      ),
    );
  }
}

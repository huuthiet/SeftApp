import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/habit_stats.dart';
import '../../data/models.dart';

class HabitStatBox extends StatelessWidget {
  const HabitStatBox({super.key, required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(child: Text(value, style: AppText.number.copyWith(color: color))),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: context.colors.textMuted)),
        ]),
      );
}

/// One day square: done ✓ · skipped – · missed ✕ · off (not scheduled) · empty.
class HabitDayCell extends StatelessWidget {
  const HabitDayCell({super.key, required this.state, this.isToday = false, this.size = 28, this.onTap, this.label});
  final HabitDay state;
  final bool isToday;
  final double size;
  final VoidCallback? onTap;

  /// Optional text inside (e.g. day of month in the calendar).
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color? bg, Color fg, IconData? icon) = switch (state) {
      HabitDay.done => (c.success, c.onPrimary, Icons.check_rounded),
      HabitDay.skipped => (c.surface2, c.textMuted, Icons.remove_rounded),
      HabitDay.missed => (c.dangerSoft, c.danger, Icons.close_rounded),
      HabitDay.off => (null, c.border, null),
      HabitDay.pending || HabitDay.future => (null, c.textMuted, null),
    };
    final dashed = state == HabitDay.future || state == HabitDay.pending || state == HabitDay.off;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: isToday
              ? Border.all(color: c.primary, width: 2)
              : (dashed ? Border.all(color: state == HabitDay.off ? c.surface2 : c.border, width: 1.5) : null),
        ),
        child: label != null
            ? Text(label!, style: AppText.caption.copyWith(color: state == HabitDay.done ? c.onPrimary : fg, fontWeight: isToday ? FontWeight.w700 : null))
            : (icon == null ? null : Icon(icon, size: size * 0.5, color: fg)),
      ),
    );
  }
}

class HabitLegend extends StatelessWidget {
  const HabitLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(Color color, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 5),
          Text(label, style: AppText.caption.copyWith(color: c.textMuted)),
        ]);
    return Wrap(spacing: 14, runSpacing: 6, children: [
      item(c.success, 'Hoàn thành'),
      item(c.surface2, 'Bỏ qua (giữ chuỗi)'),
      item(c.dangerSoft, 'Lỡ'),
    ]);
  }
}

/// Card used in the habits list: header + this week's 7 tappable days.
class HabitCard extends StatelessWidget {
  const HabitCard({super.key, required this.habit, this.onTap, this.onCheck, this.onCheckLongPress, this.onDayTap});
  final Habit habit;
  final VoidCallback? onTap;
  final VoidCallback? onCheck;
  final VoidCallback? onCheckLongPress;
  final void Function(DateTime day)? onDayTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final todayIdx = DateTime.now().weekday - 1;
    final monday = startOfWeek(DateTime.now());
    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(children: [
        Row(children: [
          IconBadge(icon: habit.icon, color: c.primary, background: c.primarySoft, circle: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(habit.name, style: AppText.bodyMedium.copyWith(color: c.text)),
              Row(children: [
                Icon(Icons.local_fire_department_outlined, size: 14, color: c.warning),
                const SizedBox(width: 4),
                Flexible(child: Text(habitSubtitle(habit), style: AppText.caption.copyWith(color: c.textMuted))),
              ]),
            ]),
          ),
          HabitCheckButton(
            done: habit.doneToday,
            progress: habit.kind == HabitKind.check ? 0 : habit.value / habit.target,
            onTap: onCheck,
            onLongPress: onCheckLongPress,
          ),
        ]),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              Column(children: [
                Text(weekdayShort[i], style: AppText.caption.copyWith(color: i == todayIdx ? c.text : c.textMuted)),
                const SizedBox(height: 4),
                HabitDayCell(
                  state: habit.week[i],
                  isToday: i == todayIdx,
                  onTap: onDayTap == null || i > todayIdx ? null : () => onDayTap!(addDays(monday, i)),
                ),
              ]),
          ],
        ),
      ]),
    );
  }
}

/// 16-week heatmap of one habit, from its logs.
class HabitHeatmap extends StatelessWidget {
  const HabitHeatmap({super.key, required this.habit, this.weeks = 16, this.showTitle = true});
  final Habit habit;
  final int weeks;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final t = dayOf(now);
    final firstMonday = addDays(startOfWeek(now), -7 * (weeks - 1));
    final rate = (HabitStats.rate(habit.logs, habit.target, habit.createdAt, now, days: weeks * 7, schedule: habit.schedule) * 100).round();

    Color cell(DateTime d) {
      if (d.isAfter(t) || d.isBefore(dayOf(habit.createdAt))) return Colors.transparent;
      final e = habit.logs[d];
      if (e == null) return habit.schedule.isScheduled(d) ? c.surface2 : c.surface2.withValues(alpha: 0.4);
      if (e.skipped) return c.border;
      final ratio = (e.value / habit.target).clamp(0.0, 1.0);
      return c.success.withValues(alpha: ratio >= 1 ? 1 : 0.25 + ratio * 0.45);
    }

    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(showTitle ? '${habit.name} · $weeks tuần' : '$weeks tuần gần nhất',
                style: AppText.headline.copyWith(color: c.text)),
          ),
          Text('Tỷ lệ $rate%', style: AppText.label.copyWith(color: c.success)),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          const gap = 4.0;
          final size = (box.maxWidth - gap * (weeks - 1)) / weeks;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var w = 0; w < weeks; w++)
                Column(children: [
                  for (var d = 0; d < 7; d++)
                    Container(
                      width: size,
                      height: size,
                      margin: const EdgeInsets.only(bottom: gap),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: cell(addDays(firstMonday, w * 7 + d))),
                    ),
                ]),
            ],
          );
        }),
        const SizedBox(height: 8),
        Row(children: [
          for (final (v, l) in [
            ('${habit.streak}', 'Chuỗi (${habit.streakUnit})'),
            ('${habit.bestStreak}', 'Dài nhất'),
            ('${habit.totalDone}', 'Tổng lần'),
          ])
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v, style: AppText.headline.copyWith(color: c.text)),
                Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
              ]),
            ),
        ]),
      ]),
    );
  }
}

/// Month calendar; tap a past day to log / back-fill it.
class HabitMonthCalendar extends StatelessWidget {
  const HabitMonthCalendar({super.key, required this.habit, required this.month, required this.onMonthChanged, this.onDayTap});
  final Habit habit;
  final DateTime month;
  final ValueChanged<DateTime> onMonthChanged;
  final void Function(DateTime day)? onDayTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final t = dayOf(now);
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday - 1;
    final canNext = DateTime(month.year, month.month + 1).isBefore(addDays(t, 1));
    final done = [
      for (var i = 1; i <= daysInMonth; i++) HabitStats.isDone(habit.logs[DateTime(month.year, month.month, i)], habit.target),
    ].where((x) => x).length;

    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 14),
      child: Column(children: [
        Row(children: [
          IconButton(
            tooltip: 'Tháng trước',
            icon: Icon(Icons.chevron_left_rounded, color: c.text),
            onPressed: () => onMonthChanged(DateTime(month.year, month.month - 1)),
          ),
          Expanded(
            child: Column(children: [
              Text('Tháng ${month.month}/${month.year}', style: AppText.headline.copyWith(color: c.text)),
              Text('$done ngày hoàn thành', style: AppText.caption.copyWith(color: c.textMuted)),
            ]),
          ),
          IconButton(
            tooltip: 'Tháng sau',
            icon: Icon(Icons.chevron_right_rounded, color: canNext ? c.text : c.border),
            onPressed: canNext ? () => onMonthChanged(DateTime(month.year, month.month + 1)) : null,
          ),
        ]),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, box) {
          const gap = 6.0;
          final size = ((box.maxWidth - gap * 6) / 7).clamp(0.0, 40.0);
          return Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              for (final d in weekdayShort)
                SizedBox(width: size, child: Text(d, textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textMuted))),
            ]),
            const SizedBox(height: 6),
            for (var row = 0; row * 7 < leading + daysInMonth; row++)
              Padding(
                padding: const EdgeInsets.only(bottom: gap),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (var col = 0; col < 7; col++)
                    Builder(builder: (_) {
                      final n = row * 7 + col - leading + 1;
                      if (n < 1 || n > daysInMonth) return SizedBox(width: size, height: size);
                      final day = DateTime(month.year, month.month, n);
                      final state = HabitStats.dayState(habit.logs, habit.target, habit.createdAt, now, day, schedule: habit.schedule);
                      return HabitDayCell(
                        state: state,
                        size: size,
                        isToday: day == t,
                        label: '$n',
                        onTap: day.isAfter(t) || onDayTap == null ? null : () => onDayTap!(day),
                      );
                    }),
                ]),
              ),
          ]);
        }),
      ]),
    );
  }
}

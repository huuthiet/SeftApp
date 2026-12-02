import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/habit_stats.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Figma screen "04 · Thói quen".
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final repo = ref.read(habitRepositoryProvider);
    final doneToday = habits.where((h) => h.doneToday).length;
    final best = habits.fold<int>(0, (m, h) => h.bestStreak > m ? h.bestStreak : m);
    // Heatmap shows the habit with the longest current streak.
    final featured = habits.isEmpty ? null : habits.reduce((a, b) => b.streak > a.streak ? b : a);
    final cells = habits.expand((h) => h.week).where((d) => d == HabitDay.done || d == HabitDay.missed || d == HabitDay.skipped);
    final weekRate = cells.isEmpty ? 0 : (cells.where((d) => d != HabitDay.missed).length / cells.length * 100).round();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(child: Text('Thói quen', style: AppText.display.copyWith(color: c.text))),
            RoundIconButton(icon: Icons.add_rounded, filled: true, onPressed: () {}),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _StatBox(value: '$doneToday/${habits.length}', label: 'Hôm nay', color: c.primary)),
            const SizedBox(width: 10),
            Expanded(child: _StatBox(value: '$best', label: 'Chuỗi dài nhất', color: c.warning)),
            const SizedBox(width: 10),
            Expanded(child: _StatBox(value: '$weekRate%', label: 'Tuần này', color: c.success)),
          ]),
          const SizedBox(height: 18),
          for (final h in habits) ...[
            _HabitCard(habit: h, onToggle: () => repo.toggle(h.id)),
            const SizedBox(height: 12),
          ],
          Wrap(spacing: 14, children: [
            _Legend(color: c.success, label: 'Hoàn thành'),
            _Legend(color: c.surface2, label: 'Bỏ qua (giữ chuỗi)'),
            _Legend(color: c.dangerSoft, label: 'Lỡ'),
          ]),
          if (featured != null) ...[
            const SizedBox(height: 18),
            _Heatmap(habit: featured),
          ],
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: AppText.number.copyWith(color: color)),
          Text(label, style: AppText.caption.copyWith(color: context.colors.textMuted)),
        ]),
      );
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({required this.habit, required this.onToggle});
  final Habit habit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final todayIdx = DateTime.now().weekday - 1;
    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(14),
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
          HabitCheckButton(done: habit.doneToday, onTap: onToggle),
        ]),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              Column(children: [
                Text(weekdayShort[i], style: AppText.caption.copyWith(color: i == todayIdx ? c.text : c.textMuted)),
                const SizedBox(height: 4),
                _DayCell(state: habit.week[i], isToday: i == todayIdx),
              ]),
          ],
        ),
      ]),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.state, required this.isToday});
  final HabitDay state;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color? bg, Widget? child) = switch (state) {
      HabitDay.done => (c.success, Icon(Icons.check_rounded, size: 14, color: c.onPrimary)),
      HabitDay.skipped => (c.surface2, Text('–', style: AppText.label.copyWith(color: c.textMuted))),
      HabitDay.missed => (c.dangerSoft, Icon(Icons.close_rounded, size: 12, color: c.danger)),
      HabitDay.pending || HabitDay.future => (null, null),
    };
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: isToday
            ? Border.all(color: c.primary, width: 2)
            : (bg == null ? Border.all(color: c.border, width: 1.5) : null),
      ),
      child: child,
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(label, style: AppText.caption.copyWith(color: context.colors.textMuted)),
      ]);
}

/// 16-week heatmap of one habit, from its real logs.
class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.habit});
  final Habit habit;

  static const weeks = 16;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final t = dayOf(now);
    final firstMonday = addDays(startOfWeek(now), -7 * (weeks - 1));
    final rate = (HabitStats.rate(habit.logs, habit.target, habit.createdAt, now, days: weeks * 7) * 100).round();
    final total = habit.logs.values.where((e) => !e.skipped && e.value >= habit.target).length;

    Color cell(DateTime d) {
      if (d.isAfter(t) || d.isBefore(dayOf(habit.createdAt))) return Colors.transparent;
      final e = habit.logs[d];
      if (e == null) return c.surface2;
      if (e.skipped) return c.border;
      final ratio = (e.value / habit.target).clamp(0.0, 1.0);
      return c.success.withValues(alpha: ratio >= 1 ? 1 : 0.25 + ratio * 0.45);
    }

    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${habit.name} · $weeks tuần', style: AppText.headline.copyWith(color: c.text))),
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
                    Builder(builder: (_) {
                      final day = addDays(firstMonday, w * 7 + d);
                      final color = cell(day);
                      return Container(
                        width: size,
                        height: size,
                        margin: const EdgeInsets.only(bottom: gap),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: color,
                        ),
                      );
                    }),
                ]),
            ],
          );
        }),
        const SizedBox(height: 8),
        Row(children: [
          for (final (v, l) in [('${habit.streak}', 'Chuỗi hiện tại'), ('${habit.bestStreak}', 'Dài nhất'), ('$total', 'Tổng lần')]) ...[
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v, style: AppText.headline.copyWith(color: c.text)),
              Text(l, style: AppText.caption.copyWith(color: c.textMuted)),
            ]),
            const SizedBox(width: 20),
          ],
        ]),
      ]),
    );
  }
}

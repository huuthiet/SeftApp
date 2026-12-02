import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/mock_data.dart';
import '../../data/providers.dart';

/// Figma screen "01 · Hôm nay".
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tasks = ref.watch(tasksProvider);
    final habits = ref.watch(habitsProvider);
    final txns = ref.watch(txnsProvider);

    final todayTasks = tasks.where((t) {
      if (t.due == null) return false;
      final d = DateTime(t.due!.year, t.due!.month, t.due!.day);
      return !d.isAfter(today) && (!t.done || d == today);
    }).toList()
      ..sort((a, b) => (a.done ? 1 : 0).compareTo(b.done ? 1 : 0));

    final doneCount = todayTasks.where((t) => t.done).length + habits.where((h) => h.doneToday).length;
    final total = todayTasks.length + habits.length;
    final spentToday = txns
        .where((t) => !t.isIncome && DateTime(t.at.year, t.at.month, t.at.day) == today)
        .fold<int>(0, (s, t) => s - t.amount);
    final bill = MockData.bills().first;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(formatLongDate(now), style: AppText.label.copyWith(color: c.textMuted)),
                Text(greeting(now), style: AppText.display.copyWith(color: c.text)),
              ]),
            ),
            RoundIconButton(icon: Icons.notifications_none_rounded, onPressed: () {}),
          ]),
          const SizedBox(height: 20),
          _ProgressCard(done: doneCount, total: total),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Việc cần làm',
            count: '${todayTasks.where((t) => !t.done).length}',
            action: 'Xem tất cả',
            onAction: () => context.go('/tasks'),
          ),
          for (final t in todayTasks) ...[
            TaskTile(
              task: t,
              onToggle: () => ref.read(tasksProvider.notifier).toggle(t.id),
              onStep: (d) => ref.read(tasksProvider.notifier).step(t.id, d),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
          SectionHeader(
            title: 'Thói quen',
            count: '${habits.where((h) => h.doneToday).length}/${habits.length}',
            action: 'Xem tất cả',
            onAction: () => context.go('/habits'),
          ),
          for (final h in habits) ...[
            HabitTile(habit: h, onToggle: () => ref.read(habitsProvider.notifier).toggleToday(h.id)),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
          SectionHeader(title: 'Tài chính hôm nay', action: 'Chi tiết', onAction: () => context.go('/finance')),
          AppCard(
            child: Column(children: [
              Row(children: [
                Expanded(child: _Stat(label: 'Đã chi hôm nay', value: formatVnd(spentToday), color: c.text)),
                Expanded(child: _Stat(label: 'Còn lại tháng này', value: formatVnd(3240000), color: c.success)),
              ]),
              Divider(height: 28, color: c.border),
              Row(children: [
                IconBadge(icon: Icons.receipt_long_outlined, color: c.warning, background: c.warningSoft, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(bill.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                    Text('Đến hạn ngày mai', style: AppText.caption.copyWith(color: c.warning)),
                  ]),
                ),
                Text(formatVnd(bill.amount), style: AppText.bodyMedium.copyWith(color: c.text)),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppText.caption.copyWith(color: context.colors.textMuted)),
        Text(value, style: AppText.headline.copyWith(color: color)),
      ]);
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ratio = total == 0 ? 0.0 : done / total;
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final white = c.onPrimary;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tiến độ hôm nay', style: AppText.label.copyWith(color: white.withValues(alpha: 0.8))),
              Text('$done/$total hoàn thành', style: AppText.title.copyWith(color: white)),
            ]),
          ),
          Text('${(ratio * 100).round()}%', style: AppText.number.copyWith(color: white)),
        ]),
        const SizedBox(height: 16),
        AppProgressBar(value: ratio, height: 8, color: white, track: white.withValues(alpha: 0.25)),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              Builder(builder: (_) {
                final d = monday.add(Duration(days: i));
                final isToday = i == now.weekday - 1;
                final past = i < now.weekday - 1;
                return Column(children: [
                  Text(weekdayShort[i], style: AppText.caption.copyWith(color: white.withValues(alpha: 0.75))),
                  const SizedBox(height: 6),
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isToday ? white : white.withValues(alpha: past ? 0.3 : 0.08),
                    ),
                    child: Text('${d.day}',
                        style: AppText.label.copyWith(
                          color: isToday ? c.primary : white,
                          fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        )),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: white.withValues(alpha: past || isToday ? 0.8 : 0)),
                  ),
                ]);
              }),
          ],
        ),
      ]),
    );
  }
}

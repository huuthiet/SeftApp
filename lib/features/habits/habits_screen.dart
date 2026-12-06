import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'habit_log_sheet.dart';
import 'habit_widgets.dart';

/// Figma screen "04 · Thói quen".
///
/// Tap card → detail · check → log today · long-press check → log sheet ·
/// tap a past day in the week row → back-fill / skip.
class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = ref.watch(habitsProvider).value ?? const <Habit>[];
    final active = all.where((h) => h.active).toList();
    final paused = all.where((h) => h.paused && !h.archived).toList();
    final archived = all.where((h) => h.archived).toList();

    final doneToday = active.where((h) => h.doneToday).length;
    final best = active.fold<int>(0, (m, h) => h.bestStreak > m ? h.bestStreak : m);
    final avgRate = active.isEmpty ? 0 : (active.fold<double>(0, (s, h) => s + h.rate) / active.length * 100).round();
    final featured = active.isEmpty ? null : active.reduce((a, b) => b.streak > a.streak ? b : a);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(child: Text('Thói quen', style: AppText.display.copyWith(color: c.text))),
            RoundIconButton(icon: Icons.add_rounded, filled: true, onPressed: () => context.push('/habit/new')),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: HabitStatBox(value: '$doneToday/${active.length}', label: 'Hôm nay', color: c.primary)),
            const SizedBox(width: 10),
            Expanded(child: HabitStatBox(value: '$best', label: 'Kỷ lục chuỗi', color: c.warning)),
            const SizedBox(width: 10),
            Expanded(child: HabitStatBox(value: '$avgRate%', label: '30 ngày qua', color: c.success)),
          ]),
          const SizedBox(height: 18),
          if (all.isEmpty) _Empty(onCreate: () => context.push('/habit/new')),
          for (final h in active) ...[
            HabitCard(
              habit: h,
              onTap: () => context.push('/habit/${h.id}'),
              onCheck: () => HabitActions.tap(context, ref, h),
              onCheckLongPress: () => HabitActions.openLog(context, h),
              onDayTap: (day) => HabitActions.openLog(context, h, day: day),
            ),
            const SizedBox(height: 12),
          ],
          if (active.isNotEmpty) const HabitLegend(),
          if (featured != null) ...[
            const SizedBox(height: 18),
            HabitHeatmap(habit: featured),
          ],
          if (paused.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('TẠM DỪNG · ${paused.length}', style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 8),
            for (final h in paused) ...[
              _CompactRow(
                habit: h,
                trailing: TextButton(
                  onPressed: () async {
                    final fb = ActionFeedback.of(context);
                    await ref.read(habitRepositoryProvider).resume(h.id);
                    fb.done('Đã tiếp tục', detail: h.name, icon: Icons.play_arrow_rounded);
                  },
                  child: const Text('Tiếp tục'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (archived.isNotEmpty) ...[
            const SizedBox(height: 16),
            InkWell(
              onTap: () => setState(() => _showArchived = !_showArchived),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Text('ĐÃ LƯU TRỮ · ${archived.length}', style: AppText.label.copyWith(color: c.textMuted)),
                  Icon(_showArchived ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: c.textMuted),
                ]),
              ),
            ),
            if (_showArchived)
              for (final h in archived) ...[
                _CompactRow(
                  habit: h,
                  trailing: TextButton(
                    onPressed: () => ref.read(habitRepositoryProvider).setArchived(h.id, false),
                    child: const Text('Khôi phục'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ],
      ),
    );
  }
}

class _CompactRow extends StatelessWidget {
  const _CompactRow({required this.habit, required this.trailing});
  final Habit habit;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      onTap: () => context.push('/habit/${habit.id}'),
      child: Row(children: [
        IconBadge(icon: habit.icon, color: c.textMuted, background: c.surface2, circle: true, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(habit.name, style: AppText.bodyMedium.copyWith(color: c.textMuted)),
            Text('Chuỗi dài nhất ${habit.bestStreak} ${habit.streakUnit}', style: AppText.caption.copyWith(color: c.textMuted)),
          ]),
        ),
        trailing,
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(children: [
        Icon(Icons.local_fire_department_outlined, size: 40, color: c.warning),
        const SizedBox(height: 8),
        Text('Chưa có thói quen nào', style: AppText.headline.copyWith(color: c.text)),
        const SizedBox(height: 4),
        Text('Bắt đầu nhỏ: uống nước, đọc 10 trang, đi bộ 15 phút…',
            textAlign: TextAlign.center, style: AppText.body.copyWith(color: c.textMuted)),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add_rounded), label: const Text('Tạo thói quen')),
      ]),
    );
  }
}

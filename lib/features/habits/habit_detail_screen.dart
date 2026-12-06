import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/navigation.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'habit_log_sheet.dart';
import 'habit_widgets.dart';

/// Habit detail: stats, month calendar (tap to back-fill), heatmap, skip
/// notes, pause / archive / delete.
class HabitDetailScreen extends ConsumerStatefulWidget {
  const HabitDetailScreen({super.key, required this.id});
  final int id;

  @override
  ConsumerState<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends ConsumerState<HabitDetailScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final habits = ref.watch(habitsProvider);
    final habit = (habits.value ?? const <Habit>[]).where((h) => h.id == widget.id).firstOrNull;

    if (habit == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: habits.isLoading
              ? const CircularProgressIndicator()
              : Text('Không tìm thấy thói quen', style: AppText.body.copyWith(color: c.textMuted)),
        ),
      );
    }

    final notes = (habit.logs.values.where((e) => e.skipped && e.note != null).toList()..sort((a, b) => b.day.compareTo(a.day)))
        .take(5)
        .toList();
    final kindLabel = switch (habit.kind) {
      HabitKind.check => 'Có / không',
      HabitKind.count => '${habit.target} ${habit.unit}/ngày',
      HabitKind.duration => '${habit.target} phút',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thói quen'),
        actions: [
          IconButton(
            tooltip: 'Sửa',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/habit/${habit.id}/edit'),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _menu(context, habit, v),
            itemBuilder: (_) => [
              PopupMenuItem(value: habit.paused ? 'resume' : 'pause', child: Text(habit.paused ? 'Tiếp tục' : 'Tạm dừng')),
              PopupMenuItem(value: habit.archived ? 'unarchive' : 'archive', child: Text(habit.archived ? 'Khôi phục' : 'Lưu trữ')),
              PopupMenuItem(value: 'delete', child: Text('Xoá', style: TextStyle(color: c.danger))),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Row(children: [
            IconBadge(icon: habit.icon, color: c.primary, background: c.primarySoft, circle: true, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(habit.name, style: AppText.title.copyWith(color: c.text)),
                Text(
                  [habit.schedule.label(), if (!habit.slots.isOnce) habit.slots.label(), kindLabel].join(' · '),
                  style: AppText.label.copyWith(color: c.textMuted),
                ),
              ]),
            ),
            if (habit.active)
              HabitCheckButton(
                done: habit.doneToday,
                progress: habit.kind == HabitKind.check ? 0 : habit.value / habit.target,
                onTap: () => HabitActions.tap(context, ref, habit),
                onLongPress: () => HabitActions.openLog(context, habit),
              ),
          ]),
          if (habit.paused || habit.archived) ...[
            const SizedBox(height: 12),
            AppCard(
              color: c.warningSoft,
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(children: [
                Icon(habit.archived ? Icons.inventory_2_outlined : Icons.pause_circle_outline_rounded, color: c.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    habit.archived
                        ? 'Đã lưu trữ — không hiện trong danh sách'
                        : 'Tạm dừng từ ${formatDayInSentence(habit.pausedAt!)} — chuỗi được giữ nguyên',
                    style: AppText.label.copyWith(color: c.text),
                  ),
                ),
                TextButton(
                  onPressed: () => _menu(context, habit, habit.archived ? 'unarchive' : 'resume'),
                  child: Text(habit.archived ? 'Khôi phục' : 'Tiếp tục'),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: HabitStatBox(value: '${habit.streak}', label: 'Chuỗi (${habit.streakUnit})', color: c.warning)),
            const SizedBox(width: 10),
            Expanded(child: HabitStatBox(value: '${habit.bestStreak}', label: 'Dài nhất', color: c.primary)),
            const SizedBox(width: 10),
            Expanded(child: HabitStatBox(value: '${(habit.rate * 100).round()}%', label: '30 ngày', color: c.success)),
          ]),
          const SizedBox(height: 16),
          HabitMonthCalendar(
            habit: habit,
            month: _month,
            onMonthChanged: (m) => setState(() => _month = m),
            onDayTap: (day) => HabitActions.openLog(context, habit, day: day),
          ),
          const SizedBox(height: 6),
          Center(child: Text('Chạm vào một ngày để ghi bù hoặc bỏ qua', style: AppText.caption.copyWith(color: c.textMuted))),
          const SizedBox(height: 16),
          HabitHeatmap(habit: habit, showTitle: false),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Ngày bỏ qua gần đây'),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(children: [
                for (final n in notes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Text(formatDayLabel(n.day), style: AppText.label.copyWith(color: c.textMuted)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(n.note!, style: AppText.body.copyWith(color: c.text))),
                    ]),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Bắt đầu ${formatDayInSentence(habit.createdAt)} · tổng ${habit.totalDone} lần hoàn thành',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }

  Future<void> _menu(BuildContext context, Habit habit, String action) async {
    final repo = ref.read(habitRepositoryProvider);
    final fb = ActionFeedback.of(context);
    final name = '"${habit.name}"';
    switch (action) {
      case 'pause':
        if (!await fb.confirm(
          title: 'Tạm dừng thói quen?',
          message: '$name sẽ không nhắc và không tính lỡ cho đến khi tiếp tục. Chuỗi được giữ.',
          confirmLabel: 'Tạm dừng',
          icon: Icons.pause_circle_outline_rounded,
        )) {
          return;
        }
        await repo.pause(habit.id);
        fb.done('Đã tạm dừng', detail: habit.name, icon: Icons.pause_rounded, onUndo: () => repo.resume(habit.id));
      case 'resume':
        await repo.resume(habit.id);
        fb.done('Đã tiếp tục', detail: habit.name, icon: Icons.play_arrow_rounded);
      case 'archive':
        if (!await fb.confirm(
          title: 'Lưu trữ thói quen?',
          message: '$name sẽ ẩn khỏi danh sách, lịch sử được giữ. Có thể khôi phục sau.',
          confirmLabel: 'Lưu trữ',
          icon: Icons.inventory_2_outlined,
        )) {
          return;
        }
        await repo.setArchived(habit.id, true);
        fb.done('Đã lưu trữ', detail: habit.name, icon: Icons.inventory_2_outlined, onUndo: () => repo.setArchived(habit.id, false));
      case 'unarchive':
        await repo.setArchived(habit.id, false);
        fb.done('Đã khôi phục', detail: habit.name, icon: Icons.unarchive_outlined);
      case 'delete':
        final router = GoRouter.of(context);
        final ok = await fb.confirm(
          title: 'Xoá thói quen?',
          message: '$name và toàn bộ lịch sử ${habit.totalDone} lần hoàn thành sẽ bị xoá vĩnh viễn. '
              'Nếu chỉ muốn ẩn đi, hãy chọn Lưu trữ.',
          confirmLabel: 'Xoá',
          destructive: true,
        );
        if (!ok) return;
        router.popOr('/habits');
        await repo.delete(habit.id);
        fb.done('Đã xoá', detail: habit.name, icon: Icons.delete_outline_rounded);
    }
  }
}

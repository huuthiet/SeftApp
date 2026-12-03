import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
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
    final repo = ref.read(habitRepositoryProvider);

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
      HabitKind.count => '${habit.target} ${habit.unit} mỗi lần',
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
                Text('${habit.schedule.label()} · $kindLabel', style: AppText.label.copyWith(color: c.textMuted)),
              ]),
            ),
            if (habit.active)
              HabitCheckButton(
                done: habit.doneToday,
                progress: habit.kind == HabitKind.check ? 0 : habit.value / habit.target,
                onTap: () => HabitActions.tap(ref, habit),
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
                  onPressed: () => habit.archived ? repo.setArchived(habit.id, false) : repo.resume(habit.id),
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
    switch (action) {
      case 'pause':
        await repo.pause(habit.id);
      case 'resume':
        await repo.resume(habit.id);
      case 'archive':
        await repo.setArchived(habit.id, true);
      case 'unarchive':
        await repo.setArchived(habit.id, false);
      case 'delete':
        final router = GoRouter.of(context);
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Xoá thói quen?'),
            content: Text('"${habit.name}" và toàn bộ lịch sử ${habit.totalDone} lần hoàn thành sẽ bị xoá vĩnh viễn. '
                'Nếu chỉ muốn ẩn đi, hãy chọn Lưu trữ.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('Xoá', style: TextStyle(color: context.colors.danger)),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await repo.delete(habit.id);
        if (router.canPop()) router.pop();
    }
  }
}

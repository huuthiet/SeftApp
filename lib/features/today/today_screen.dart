import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/providers.dart';
import '../../data/models.dart';
import '../../data/repositories/phase2_repository.dart';
import '../calendar/calendar_screen.dart';
import '../goals/goals_screen.dart';
import '../habits/habit_log_sheet.dart';
import '../journal/journal_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import '../tasks/task_actions.dart';

/// Figma screen "01 · Hôm nay".
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final allHabits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final habits = allHabits.where((h) => h.active && h.schedule.showOn(now)).toList();
    final spentToday = ref.watch(spentTodayProvider).value ?? 0;
    final budgets = ref.watch(budgetsProvider(DateTime(now.year, now.month))).value ?? const <Budget>[];
    final bills = ref.watch(billsProvider).value ?? const [];
    final todayLog = ref.watch(todayLogProvider);
    final events = ref.watch(eventsProvider((today, today.add(const Duration(days: 1))))).value ?? const <CalendarEvent>[];
    final behindGoals = ref.watch(goalProgressProvider).where((p) => !p.goal.archived && (p.behind || p.overdue)).take(2).toList();
    final taskRepo = ref.read(taskRepositoryProvider);

    final todayTasks = tasks.where((t) {
      if (t.due == null) return false;
      final d = DateTime(t.due!.year, t.due!.month, t.due!.day);
      return !d.isAfter(today) && (!t.done || d == today);
    }).toList()
      ..sort((a, b) => (a.done ? 1 : 0).compareTo(b.done ? 1 : 0));

    final doneCount = todayTasks.where((t) => t.done).length + habits.where((h) => h.doneToday).length;
    final total = todayTasks.length + habits.length;
    final budgetLeft = budgets.fold<int>(0, (s, b) => s + b.limit - b.used);
    final bill = bills.firstOrNull;
    final billDays = bill == null ? 0 : DateTime(bill.due.year, bill.due.month, bill.due.day).difference(today).inDays;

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
            Tooltip(
              message: 'Lịch',
              child: RoundIconButton(icon: Icons.calendar_month_outlined, onPressed: () => context.push('/calendar')),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Tất cả',
              child: RoundIconButton(icon: Icons.apps_rounded, onPressed: () => context.push('/more')),
            ),
          ]),
          const SizedBox(height: 20),
          _ProgressCard(done: doneCount, total: total),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Hôm nay bạn thế nào?', style: AppText.bodyMedium.copyWith(color: c.text))),
                TextButton(
                  onPressed: () => context.push('/journal/${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}'),
                  child: Text(todayLog?.hasJournal ?? false ? 'Xem nhật ký' : 'Viết nhật ký'),
                ),
              ]),
              MoodEnergyPicker(day: today, log: todayLog),
            ]),
          ),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(title: 'Lịch hôm nay', count: '${events.length}', action: 'Mở lịch', onAction: () => context.push('/calendar')),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final e in events)
                  ListTile(
                    leading: Icon(Icons.event_outlined, color: c.primary),
                    title: Text(e.title, style: AppText.bodyMedium.copyWith(color: c.text)),
                    subtitle: Text(e.allDay ? 'Cả ngày' : '${formatTime(e.start)} – ${formatTime(e.end)}',
                        style: AppText.caption.copyWith(color: c.textMuted)),
                    onTap: () => showEventSheet(context, event: e),
                  ),
              ]),
            ),
          ],
          if (behindGoals.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(title: 'Mục tiêu cần chú ý', action: 'Xem tất cả', onAction: () => context.push('/goals')),
            for (final g in behindGoals) ...[GoalCard(progress: g), const SizedBox(height: 8)],
          ],
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Việc cần làm',
            count: '${todayTasks.where((t) => !t.done).length}',
            action: 'Xem tất cả',
            onAction: () => context.go('/tasks'),
          ),
          if (todayTasks.isEmpty)
            AppCard(
              child: EmptyState(
                compact: true,
                icon: Icons.wb_sunny_outlined,
                title: 'Hôm nay chưa có việc nào',
                message: 'Thêm nhanh: "gọi mẹ 17h", "nộp báo cáo mai 9h"',
                actionLabel: 'Thêm việc',
                onAction: () => showQuickAddSheet(context),
              ),
            ),
          for (final t in todayTasks) ...[
            TaskTile(
              task: t,
              onTap: () => context.push('/task/${t.id}'),
              onToggle: () => TaskActions.toggle(context, ref, t),
              onStep: (d) => taskRepo.step(t.id, d),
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
          if (habits.isEmpty)
            AppCard(
              child: allHabits.any((h) => h.active)
                  ? const EmptyState(
                      compact: true,
                      icon: Icons.self_improvement_rounded,
                      title: 'Hôm nay không có thói quen theo lịch',
                    )
                  : EmptyState(
                      compact: true,
                      icon: Icons.local_fire_department_outlined,
                      color: c.warning,
                      title: 'Chưa có thói quen nào',
                      message: 'Bắt đầu nhỏ: uống nước, đọc 10 trang…',
                      actionLabel: 'Tạo thói quen',
                      onAction: () => context.push('/habit/new'),
                    ),
            ),
          for (final h in habits) ...[
            HabitTile(
              habit: h,
              onTap: () => context.push('/habit/${h.id}'),
              onToggle: () => HabitActions.tap(context, ref, h),
              onLongPress: () => HabitActions.openLog(context, h),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
          SectionHeader(title: 'Tài chính hôm nay', action: 'Chi tiết', onAction: () => context.go('/finance')),
          AppCard(
            child: Column(children: [
              Row(children: [
                Expanded(child: _Stat(label: 'Đã chi hôm nay', value: formatVnd(spentToday), color: c.text)),
                Expanded(
                  child: budgets.isEmpty
                      ? InkWell(
                          onTap: () => context.push('/finance/categories'),
                          child: _Stat(label: 'Ngân sách còn lại', value: 'Chưa đặt', color: c.textMuted),
                        )
                      : _Stat(
                          label: 'Ngân sách còn lại',
                          value: formatVnd(budgetLeft),
                          color: budgetLeft < 0 ? c.danger : c.success,
                        ),
                ),
              ]),
              if (bill != null) ...[
                Divider(height: 28, color: c.border),
                Row(children: [
                  IconBadge(icon: Icons.receipt_long_outlined, color: c.warning, background: c.warningSoft, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(bill.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                      Text(
                        switch (billDays) {
                          < 0 => 'Quá hạn ${-billDays} ngày',
                          0 => 'Đến hạn hôm nay',
                          1 => 'Đến hạn ngày mai',
                          _ => 'Đến hạn ${bill.due.day}/${bill.due.month}',
                        },
                        style: AppText.caption.copyWith(color: billDays <= 1 ? c.warning : c.textMuted),
                      ),
                    ]),
                  ),
                  Text(formatVnd(bill.amount), style: AppText.bodyMedium.copyWith(color: c.text)),
                ]),
              ],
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

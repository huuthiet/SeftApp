import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../data/habit_stats.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Shared habit actions.
abstract final class HabitActions {
  /// Tap on the check button for today:
  /// - yes/no & duration habits toggle done,
  /// - quantity habits add 1 (e.g. one more glass of water); once done, a
  ///   tap clears the day.
  ///
  /// Asks first whenever the tap completes or clears the day, then shows a
  /// "done" popup with undo. A +1 that doesn't reach the target is silent.
  static Future<void> tap(BuildContext context, WidgetRef ref, Habit habit) async {
    final repo = ref.read(habitRepositoryProvider);
    final fb = ActionFeedback.of(context);
    final day = today();
    final before = habit.value;
    final counting = habit.kind == HabitKind.count && !habit.doneToday;
    if (counting && before + 1 < habit.target) {
      await repo.increment(habit.id, day, 1);
      return;
    }
    final completing = !habit.doneToday;
    final ok = await fb.confirm(
      title: completing ? 'Hoàn thành thói quen?' : 'Bỏ đánh dấu hôm nay?',
      message: completing ? '"${habit.name}" hôm nay' : '"${habit.name}" sẽ trở về chưa làm',
      confirmLabel: completing ? 'Hoàn thành' : 'Bỏ đánh dấu',
      icon: completing ? Icons.task_alt_rounded : Icons.replay_rounded,
    );
    if (!ok) return;
    if (counting) {
      await repo.increment(habit.id, day, 1);
    } else {
      await repo.toggle(habit.id);
    }
    fb.done(
      completing ? 'Đã hoàn thành' : 'Đã bỏ đánh dấu',
      detail: completing && habit.streak > 0 ? '${habit.name} · chuỗi ${habit.streak + (habit.schedule.isWeekly ? 0 : 1)} ${habit.streakUnit}' : habit.name,
      icon: completing ? Icons.check_rounded : Icons.replay_rounded,
      onUndo: () => repo.setValue(habit.id, day, before),
    );
  }

  static Future<void> openLog(BuildContext context, Habit habit, {DateTime? day}) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => HabitLogSheet(habitId: habit.id, day: dayOf(day ?? DateTime.now())),
      );
}

/// Log one day of a habit: value / done, skip with a reason, or clear.
/// Used for today and for back-filling past days.
class HabitLogSheet extends ConsumerStatefulWidget {
  const HabitLogSheet({super.key, required this.habitId, required this.day});
  final int habitId;
  final DateTime day;

  @override
  ConsumerState<HabitLogSheet> createState() => _HabitLogSheetState();
}

class _HabitLogSheetState extends ConsumerState<HabitLogSheet> {
  final _reason = TextEditingController();
  bool _showSkip = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final habit = (ref.watch(habitsProvider).value ?? const <Habit>[]).where((h) => h.id == widget.habitId).firstOrNull;
    if (habit == null) return const SizedBox(height: 120);
    final repo = ref.read(habitRepositoryProvider);
    final day = widget.day;
    final entry = habit.logs[day];
    final value = entry == null || entry.skipped ? 0 : entry.value;
    final done = HabitStats.isDone(entry, habit.target);
    final future = day.isAfter(today());

    Future<void> set(int v) => repo.setValue(habit.id, day, v < 0 ? 0 : v);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(habit.icon, color: c.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(habit.name, style: AppText.title.copyWith(color: c.text))),
        ]),
        const SizedBox(height: 4),
        Text(
          day == today() ? 'Hôm nay' : formatDayWithDate(day),
          style: AppText.label.copyWith(color: c.textMuted),
        ),
        const SizedBox(height: 20),
        if (future)
          Text('Chưa thể ghi nhận cho ngày trong tương lai.', style: AppText.body.copyWith(color: c.textMuted))
        else ...[
          if (habit.kind == HabitKind.check)
            FilledButton.icon(
              style: done ? FilledButton.styleFrom(backgroundColor: c.success) : null,
              onPressed: () => _confirmed(
                title: done ? 'Bỏ đánh dấu ngày này?' : 'Hoàn thành thói quen?',
                message: '"${habit.name}" · ${_dayLabel(day)}',
                confirmLabel: done ? 'Bỏ đánh dấu' : 'Hoàn thành',
                doneMessage: done ? 'Đã bỏ đánh dấu' : 'Đã hoàn thành',
                action: () => set(done ? 0 : 1),
                undo: () => set(value),
              ),
              icon: Icon(done ? Icons.check_circle_rounded : Icons.check_rounded),
              label: Text(done ? 'Đã hoàn thành — bấm để bỏ' : 'Đánh dấu hoàn thành'),
            )
          else ...[
            // Value stepper
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _RoundButton(icon: Icons.remove_rounded, onTap: value > 0 ? () => set(value - _step(habit)) : null),
              const SizedBox(width: 20),
              Column(children: [
                Text('$value', style: AppText.display.copyWith(color: done ? c.success : c.text)),
                Text('/ ${habit.target} ${habit.unit}', style: AppText.label.copyWith(color: c.textMuted)),
              ]),
              const SizedBox(width: 20),
              _RoundButton(icon: Icons.add_rounded, filled: true, onTap: () => set(value + _step(habit))),
            ]),
            const SizedBox(height: 14),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final q in _quickAdds(habit))
                ActionChip(
                  label: Text('+$q', style: AppText.label.copyWith(color: c.primary)),
                  backgroundColor: c.primarySoft,
                  side: BorderSide.none,
                  onPressed: () => set(value + q),
                ),
              ActionChip(
                avatar: Icon(Icons.check_rounded, size: 16, color: c.success),
                label: Text('Đủ mục tiêu', style: AppText.label.copyWith(color: c.success)),
                backgroundColor: c.successSoft,
                side: BorderSide.none,
                onPressed: () => _confirmed(
                  title: 'Đánh dấu đủ mục tiêu?',
                  message: '"${habit.name}" · ${habit.target} ${habit.unit} · ${_dayLabel(day)}',
                  confirmLabel: 'Hoàn thành',
                  doneMessage: 'Đã hoàn thành',
                  action: () => set(habit.target),
                  undo: () => set(value),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 16),
          Divider(color: c.border),
          if (entry?.skipped ?? false)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.redo_rounded, color: c.textMuted),
              title: Text('Đã bỏ qua${entry!.note != null ? ' (${entry.note})' : ''}', style: AppText.body.copyWith(color: c.text)),
              subtitle: Text('Không làm gãy chuỗi', style: AppText.caption.copyWith(color: c.textMuted)),
            )
          else if (!_showSkip)
            TextButton.icon(
              onPressed: () => setState(() => _showSkip = true),
              icon: Icon(Icons.redo_rounded, color: c.textMuted),
              label: Text('Bỏ qua ngày này (giữ chuỗi)', style: AppText.bodyMedium.copyWith(color: c.textMuted)),
            )
          else
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _reason,
                  autofocus: true,
                  decoration: const InputDecoration(hintText: 'Lý do (vd: ốm, đi xa)'),
                  onSubmitted: (_) => _skip(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: _skip,
                child: const Text('Bỏ qua'),
              ),
            ]),
          if (entry != null)
            TextButton.icon(
              onPressed: () => _confirmed(
                title: 'Xoá ghi nhận ngày này?',
                message: '"${habit.name}" · ${_dayLabel(day)}',
                confirmLabel: 'Xoá',
                destructive: true,
                doneMessage: 'Đã xoá ghi nhận',
                action: () => repo.clearDay(habit.id, day),
                undo: entry.skipped ? () => repo.skip(habit.id, day, note: entry.note) : () => set(value),
              ),
              icon: Icon(Icons.restart_alt_rounded, color: c.danger),
              label: Text('Xoá ghi nhận ngày này', style: AppText.bodyMedium.copyWith(color: c.danger)),
            ),
        ],
      ]),
    );
  }

  Future<void> _skip() async {
    final fb = ActionFeedback.of(context);
    final ok = await fb.confirm(
      title: 'Bỏ qua ngày này?',
      message: '${_dayLabel(widget.day)} sẽ không tính là lỡ, chuỗi được giữ',
      confirmLabel: 'Bỏ qua',
      icon: Icons.redo_rounded,
    );
    if (!ok) return;
    final repo = ref.read(habitRepositoryProvider);
    await repo.skip(widget.habitId, widget.day, note: _reason.text);
    if (mounted) setState(() => _showSkip = false);
    fb.done('Đã bỏ qua', detail: _dayLabel(widget.day), icon: Icons.redo_rounded, onUndo: () => repo.clearDay(widget.habitId, widget.day));
  }

  static String _dayLabel(DateTime day) => day == today() ? 'hôm nay' : formatDayWithDate(day);

  /// Ask, run [action], then a "done" popup with [undo].
  Future<void> _confirmed({
    required String title,
    required String message,
    required String confirmLabel,
    required String doneMessage,
    required Future<void> Function() action,
    required Future<void> Function() undo,
    bool destructive = false,
  }) async {
    final fb = ActionFeedback.of(context);
    if (!await fb.confirm(title: title, message: message, confirmLabel: confirmLabel, destructive: destructive)) return;
    await action();
    fb.done(doneMessage, onUndo: undo);
  }

  static int _step(Habit h) => h.kind == HabitKind.duration ? 5 : 1;

  static List<int> _quickAdds(Habit h) {
    if (h.kind == HabitKind.duration) return [10, 15, 30].where((q) => q < h.target).toList();
    return [1, 2, 5].where((q) => q < h.target).toList();
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, this.onTap, this.filled = false});
  final IconData icon;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: filled ? c.primary : c.surface2,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(icon, color: filled ? c.onPrimary : (onTap == null ? c.border : c.text)),
        ),
      ),
    );
  }
}

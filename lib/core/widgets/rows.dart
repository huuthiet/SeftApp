import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/recurrence.dart';
import 'responsive.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../utils/format.dart';
import 'primitives.dart';

/// Figma component "TaskRow". Handles measured tasks (x/y with −/+) too.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    this.onToggle,
    this.onStep,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.selected,
  });

  final Task task;
  final VoidCallback? onToggle;
  final void Function(int delta)? onStep;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Non-null in multi-select mode: the circle shows the selection (and
  /// [onToggle] should toggle it) instead of done.
  final bool? selected;

  /// Replaces the priority dot (e.g. a "schedule" button in Inbox).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final overdue = task.isOverdue(now);
    final metaColor = overdue ? c.danger : c.textMuted;
    final m = task.measure;

    final priorityColor = switch (task.priority) {
      Priority.p1 => c.danger,
      Priority.p2 => c.warning,
      Priority.p3 => c.primary,
      Priority.none => null,
    };

    final selecting = selected != null;
    final faded = task.done || task.cancelled;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      onTap: onTap,
      onLongPress: onLongPress,
      color: selected == true ? c.primarySoft : null,
      borderColor: selected == true ? c.primary : null,
      child: Column(
        children: [
          Row(
            children: [
              if (task.cancelled && !selecting)
                Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.block_rounded, size: 24, color: c.textMuted))
              else
                AppCheckbox(value: selected ?? task.done, onChanged: onToggle == null ? null : (_) => onToggle!()),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: AppText.bodyMedium.copyWith(
                        color: faded ? c.textMuted : c.text,
                        decoration: faded ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          task.cancelled ? Icons.block_rounded : (task.recurring ? Icons.repeat_rounded : Icons.schedule_rounded),
                          size: 14,
                          color: metaColor,
                        ),
                        Text(_meta(now), style: AppText.caption.copyWith(color: metaColor)),
                        if (task.postponedCount >= 2 && !task.done)
                          Text('· dời ${task.postponedCount} lần', style: AppText.caption.copyWith(color: c.warning)),
                        if (task.subtasks.isNotEmpty) ...[
                          Icon(Icons.checklist_rounded, size: 14, color: c.textMuted),
                          Text('${task.subtasksDone}/${task.subtasks.length}', style: AppText.caption.copyWith(color: c.textMuted)),
                        ],
                        if (task.note != null) Icon(Icons.notes_rounded, size: 14, color: c.textMuted),
                        for (final t in task.tags) TagChip('#$t'),
                      ],
                    ),
                  ],
                ),
              ),
              if (trailing != null && !task.done)
                trailing!
              else if (m != null && onStep != null && !faded && !selecting)
                _Stepper(onStep: onStep!)
              else if (priorityColor != null && !faded)
                Container(width: 8, height: 8, decoration: BoxDecoration(color: priorityColor, shape: BoxShape.circle)),
            ],
          ),
          if (m != null && !faded) ...[
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.only(left: 4), child: AppProgressBar(value: m.progress)),
          ],
        ],
      ),
    );
  }

  String _meta(DateTime now) {
    final cancelled = task.cancelledAt;
    if (cancelled != null) return 'Đã huỷ · ${formatDue(cancelled, hasTime: true)}';
    final done = task.completedAt;
    if (done != null) return 'Đã xong · ${formatTime(done)}';
    final parts = <String>[];
    final due = task.due;
    final rule = Recurrence.parse(task.recurrence);
    if (rule != null) parts.add(rule.label());
    if (due != null) {
      final today = DateTime(now.year, now.month, now.day);
      final diff = DateTime(due.year, due.month, due.day).difference(today).inDays;
      if (diff < 0) {
        parts.add(diff == -1 ? 'Quá hạn 1 ngày' : 'Quá hạn ${-diff} ngày');
      } else if (diff == 0) {
        parts.add(task.hasTime ? formatTime(due) : 'Hôm nay');
      } else {
        parts.add(formatDue(due, hasTime: task.hasTime));
      }
    }
    final m = task.measure;
    if (m != null) parts.add('${m.current}/${m.target} ${m.unit}');
    return parts.isEmpty ? 'Chưa có hạn' : parts.join(' · ');
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.onStep});
  final void Function(int) onStep;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget btn(String s, int d, Color color) => InkWell(
          onTap: () => onStep(d),
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(width: 34, height: 32, child: Center(child: Text(s, style: AppText.headline.copyWith(color: color)))),
        );
    return Container(
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [btn('−', -1, c.text), btn('+', 1, c.primary)]),
    );
  }
}

/// Figma component "HabitRow" (compact, used on Today).
class HabitTile extends StatelessWidget {
  const HabitTile({super.key, required this.habit, this.onToggle, this.onLongPress, this.onTap});
  final Habit habit;
  final VoidCallback? onToggle;

  /// Long-press on the check button (opens the log sheet).
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          IconBadge(icon: habit.icon, color: c.primary, background: c.primarySoft, circle: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(habit.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(Icons.local_fire_department_outlined, size: 14, color: c.warning),
                  const SizedBox(width: 4),
                  Flexible(child: Text(habitSubtitle(habit), style: AppText.caption.copyWith(color: c.textMuted))),
                ]),
              ],
            ),
          ),
          HabitCheckButton(
            done: habit.doneToday,
            progress: habit.kind == HabitKind.check ? 0 : habit.value / habit.target,
            onTap: onToggle,
            onLongPress: onLongPress,
          ),
        ],
      ),
    );
  }
}

/// "🔥 12 ngày · 3/8 ly · bỏ qua T3 (ốm)" — streak unit follows the schedule.
String habitSubtitle(Habit h) {
  final parts = ['${h.streak} ${h.streakUnit}'];
  if (h.paused) return 'Đang tạm dừng';
  if (h.schedule.isWeekly) parts.add('${h.weekDone}/${h.schedule.times} tuần này');
  if (h.kind != HabitKind.check) parts.add('${h.value}/${h.target} ${h.unit}');
  final now = DateTime.now();
  if (h.schedule.isInterval && !h.schedule.isScheduled(now)) {
    final next = h.schedule.nextOn(now);
    if (next != null) parts.add('lần tới ${formatDayLabel(next)}');
  } else if (!h.slots.isOnce && !h.doneToday) {
    // Next slot not yet covered by today's progress.
    final mins = now.hour * 60 + now.minute;
    for (final (k, m) in h.slots.minutes.indexed) {
      if (h.value < h.slots.expectedBy(k, h.target)) {
        parts.add(m <= mins ? 'trễ mốc ${DaySlots.hm(m)}' : 'mốc tới ${DaySlots.hm(m)}');
        break;
      }
    }
  }
  if (h.skipNote != null) parts.add(h.skipNote!);
  return parts.join(' · ');
}

/// Round check button. For quantity habits shows a progress ring.
class HabitCheckButton extends StatelessWidget {
  const HabitCheckButton({super.key, required this.done, this.progress = 0, this.onTap, this.onLongPress});
  final bool done;

  /// 0..1 partial progress (quantity / duration habits).
  final double progress;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final partial = !done && progress > 0;
    return Semantics(
      button: true,
      label: done ? 'Đã hoàn thành' : 'Đánh dấu',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? c.success : Colors.transparent,
                border: done ? null : Border.all(color: c.border, width: 2),
              ),
              child: Icon(done ? Icons.check_rounded : Icons.add_rounded, size: done ? 20 : 18, color: done ? c.onPrimary : c.textMuted),
            ),
            if (partial)
              SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  value: progress.clamp(0, 1).toDouble(),
                  strokeWidth: 3,
                  color: c.success,
                  backgroundColor: Colors.transparent,
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Figma component "TxRow".
class TxTile extends StatelessWidget {
  const TxTile({super.key, required this.txn, this.onTap});
  final Txn txn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final income = txn.isIncome && !txn.isTransfer;
    final color = txn.isTransfer ? c.textMuted : c.seriesAt(txn.colorIndex, income ? c.success : c.warning);
    final subtitle = [
      txn.account, // "Ngân hàng → Tiền mặt" for transfers
      if (!txn.isTransfer && txn.note.isNotEmpty && txn.categoryName != null) txn.categoryName!,
      formatTime(txn.at),
    ].join(' · ');
    final amount = Text(
      // Transfers are neither income nor expense: no sign.
      txn.isTransfer ? formatVnd(txn.amount.abs()) : formatVnd(txn.amount, signed: true),
      style: AppText.bodyMedium.copyWith(color: txn.isTransfer ? c.textMuted : (income ? c.success : c.text)),
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconBadge(icon: txn.icon, color: color, background: txn.isTransfer ? c.surface2 : color.withValues(alpha: 0.14)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(txn.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(color: c.text)),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
                  if (isLargeText(context)) amount,
                ],
              ),
            ),
            if (!isLargeText(context)) ...[const SizedBox(width: 8), amount],
          ],
        ),
      ),
    );
  }
}

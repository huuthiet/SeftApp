import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'schedule_sheet.dart';

/// Shared task actions: ask first, then a "done" popup (with undo), used by
/// list and detail screens.
abstract final class TaskActions {
  /// Completes / un-completes after confirmation. For a recurring task the
  /// popup shows the next occurrence date. Returns true if changed.
  static Future<bool> toggle(BuildContext context, WidgetRef ref, Task task) async {
    final repo = ref.read(taskRepositoryProvider);
    final fb = ActionFeedback.of(context);
    final completing = !task.done;
    final ok = await fb.confirm(
      title: completing ? (task.isSubtask ? 'Hoàn thành việc con?' : 'Hoàn thành việc này?') : 'Đánh dấu chưa xong?',
      message: '"${task.title}"',
      confirmLabel: completing ? 'Hoàn thành' : 'Chưa xong',
      icon: completing ? Icons.task_alt_rounded : Icons.replay_rounded,
    );
    if (!ok) return false;
    final res = await repo.toggleDone(task.id);
    if (completing) {
      fb.done(
        'Đã hoàn thành',
        detail: res.nextId != null ? 'Lần tới: ${formatDue(res.nextDue!, hasTime: task.hasTime)}' : task.title,
        onUndo: () => repo.undoComplete(task.id, res),
      );
    } else {
      fb.done('Đã đánh dấu chưa xong', detail: task.title, icon: Icons.replay_rounded, onUndo: () => repo.toggleDone(task.id));
    }
    return true;
  }

  /// Asks before deleting [task]. Used by swipe-to-delete (`confirmDismiss`).
  static Future<bool> confirmDelete(BuildContext context, Task task) => ActionFeedback.of(context).confirm(
        title: task.isSubtask ? 'Xoá việc con?' : 'Xoá việc này?',
        message: task.subtasks.isEmpty ? '"${task.title}"' : '"${task.title}" và ${task.subtasks.length} việc con',
        confirmLabel: 'Xoá',
        destructive: true,
      );

  /// Deletes after confirmation (skipped when [confirmed]), then a popup with
  /// undo. [onUndo] lets a list un-hide the row. Returns true if deleted.
  static Future<bool> delete(BuildContext context, WidgetRef ref, Task task, {VoidCallback? onUndo, bool confirmed = false}) async {
    final repo = ref.read(taskRepositoryProvider);
    final fb = ActionFeedback.of(context);
    if (!confirmed && !await confirmDelete(context, task)) return false;
    final snapshot = await repo.delete(task.id);
    if (snapshot == null) return false;
    fb.done(
      'Đã xoá',
      detail: task.title,
      icon: Icons.delete_outline_rounded,
      onUndo: () async {
        await repo.restore(snapshot);
        onUndo?.call();
      },
    );
    return true;
  }

  /// Opens the schedule sheet and moves the task. Returns true if changed.
  static Future<bool> schedule(BuildContext context, WidgetRef ref, Task task, {String title = 'Hoãn đến', bool allowClear = false}) async {
    final repo = ref.read(taskRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showScheduleSheet(context, title: title, current: task.due, allowClear: allowClear);
    if (picked == null) return false;
    final day = picked.value;
    if (day == null) {
      await repo.setDue(task.id, null);
    } else if (task.due == null) {
      await repo.setDue(task.id, day);
    } else {
      await repo.snoozeTo(task.id, day);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(day == null ? 'Đã chuyển "${task.title}" vào Inbox' : 'Đã chuyển "${task.title}" sang ${formatDayInSentence(day)}'),
        ),
      );
    return true;
  }
}

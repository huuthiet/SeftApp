import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'schedule_sheet.dart';

/// Shared task actions with their snackbars, used by list and detail screens.
abstract final class TaskActions {
  /// Toggles completion. For a recurring task shows the next occurrence date
  /// with an undo action.
  static Future<void> toggle(BuildContext context, WidgetRef ref, Task task) async {
    final repo = ref.read(taskRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final res = await repo.toggleDone(task.id);
    if (res.nextId == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Đã xong. Lần tới: ${formatDue(res.nextDue!, hasTime: task.hasTime)}'),
        action: SnackBarAction(label: 'Hoàn tác', onPressed: () => repo.undoComplete(task.id, res)),
      ));
  }

  /// Deletes with an undo snackbar. [onUndo] lets a list un-hide the row.
  static Future<void> delete(BuildContext context, WidgetRef ref, Task task, {VoidCallback? onUndo}) async {
    final repo = ref.read(taskRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final snapshot = await repo.delete(task.id);
    if (snapshot == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Đã xoá "${task.title}"'),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            await repo.restore(snapshot);
            onUndo?.call();
          },
        ),
      ));
  }

  /// Opens the schedule sheet and moves the task. Returns true if changed.
  static Future<bool> schedule(
    BuildContext context,
    WidgetRef ref,
    Task task, {
    String title = 'Hoãn đến',
    bool allowClear = false,
  }) async {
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
      ..showSnackBar(SnackBar(
        content: Text(day == null ? 'Đã chuyển "${task.title}" vào Inbox' : 'Đã chuyển "${task.title}" sang ${_lower(formatDayLabel(day))}'),
      ));
    return true;
  }

  /// "Ngày mai" -> "ngày mai", but keeps "T5 3/12" / "CN 6/12".
  static String _lower(String label) => label.startsWith(RegExp('T[2-7] |CN ')) ? label : label.toLowerCase();
}

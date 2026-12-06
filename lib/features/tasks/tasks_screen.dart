import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../quick_add/quick_add_sheet.dart';
import 'task_actions.dart';

enum _Filter { today, upcoming, inbox, done }

/// Figma screen "03 · Công việc".
///
/// Tap → detail · swipe left → snooze sheet · swipe right → delete (undo).
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _Filter _filter = _Filter.today;

  /// Rows removed by a swipe, hidden until the DB stream catches up (a
  /// dismissed Dismissible must leave the tree in the same frame).
  final Set<int> _hidden = {};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tasks = (ref.watch(tasksProvider).value ?? const <Task>[]).where((t) => !_hidden.contains(t.id)).toList();
    final now = DateTime.now();
    final t0 = dayOf(now);
    DateTime? day(Task t) => t.due == null ? null : dayOf(t.due!);

    final overdue = tasks.where((t) => t.isOverdue(now)).toList();
    final dueToday = tasks.where((t) => day(t) == t0).toList()..sort(_byDoneThenTime);
    final upcoming = tasks.where((t) => !t.done && day(t) != null && day(t)!.isAfter(t0)).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final inbox = tasks.where((t) => !t.done && t.due == null).toList();
    final done = tasks.where((t) => t.done).toList()..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

    final groups = <(String, Color, List<Task>)>[
      if (_filter == _Filter.today) ...[
        if (overdue.isNotEmpty) ('QUÁ HẠN · ${overdue.length}', c.danger, overdue),
        ('HÔM NAY · ${dueToday.length}', c.textMuted, dueToday),
      ],
      if (_filter == _Filter.upcoming)
        if (upcoming.isEmpty)
          ('SẮP TỚI', c.textMuted, <Task>[])
        else
          for (final e in _groupByDay(upcoming).entries)
            ('${formatDayLabel(e.key).toUpperCase()} · ${e.value.length}', c.textMuted, e.value),
      if (_filter == _Filter.inbox) ('INBOX · ${inbox.length}', c.textMuted, inbox),
      if (_filter == _Filter.done) ('ĐÃ XONG · ${done.length}', c.textMuted, done.take(50).toList()),
    ];

    final counts = {
      _Filter.today: overdue.length + dueToday.where((t) => !t.done).length,
      _Filter.upcoming: upcoming.length,
      _Filter.inbox: inbox.length,
      _Filter.done: 0,
    };
    const labels = {_Filter.today: 'Hôm nay', _Filter.upcoming: 'Sắp tới', _Filter.inbox: 'Inbox', _Filter.done: 'Đã xong'};
    const emptyText = {
      _Filter.today: 'Hôm nay không còn việc nào',
      _Filter.upcoming: 'Chưa có việc nào sắp tới',
      _Filter.inbox: 'Inbox trống',
      _Filter.done: 'Chưa hoàn thành việc nào',
    };
    const emptyIcon = {
      _Filter.today: Icons.task_alt_rounded,
      _Filter.upcoming: Icons.event_available_outlined,
      _Filter.inbox: Icons.inbox_outlined,
      _Filter.done: Icons.check_circle_outline_rounded,
    };
    const emptyHint = {
      _Filter.today: 'Thêm nhanh: "gọi mẹ 17h", "họp T6 9h #work"',
      _Filter.upcoming: 'Việc có hạn từ ngày mai sẽ nằm ở đây.',
      _Filter.inbox: 'Việc chưa có hạn nằm ở đây, chờ bạn lên lịch.',
    };

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(child: Text('Công việc', style: AppText.display.copyWith(color: c.text))),
            TextButton.icon(
              onPressed: () => context.push('/notes'),
              icon: const Icon(Icons.menu_book_outlined, size: 18),
              label: const Text('Ghi chú'),
            ),
          ]),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final f in _Filter.values) ...[
                _FilterPill(
                  label: labels[f]!,
                  count: counts[f]! > 0 ? '${counts[f]}' : null,
                  active: f == _filter,
                  onTap: () => setState(() => _filter = f),
                ),
                const SizedBox(width: 8),
              ],
            ]),
          ),
          if (_filter == _Filter.inbox && inbox.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Bấm 📅 để lên lịch cho từng việc', style: AppText.caption.copyWith(color: c.textMuted)),
          ],
          for (final (title, color, list) in groups) ...[
            const SizedBox(height: 18),
            Text(title, style: AppText.label.copyWith(color: color)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              EmptyState(
                icon: emptyIcon[_filter]!,
                title: emptyText[_filter]!,
                message: emptyHint[_filter],
                color: _filter == _Filter.today && tasks.isNotEmpty ? c.success : null,
                actionLabel: _filter == _Filter.done ? null : 'Thêm việc',
                onAction: () => showQuickAddSheet(context),
              ),
            for (final t in list) ...[
              _SwipeActions(
                task: t,
                onDeleted: () => setState(() => _hidden.add(t.id)),
                onRestored: () {
                  if (mounted) setState(() => _hidden.remove(t.id));
                },
                child: TaskTile(
                  task: t,
                  onTap: () => context.push('/task/${t.id}'),
                  onToggle: () => TaskActions.toggle(context, ref, t),
                  onStep: (d) => ref.read(taskRepositoryProvider).step(t.id, d),
                  trailing: _filter == _Filter.inbox
                      ? IconButton(
                          tooltip: 'Lên lịch',
                          icon: Icon(Icons.event_outlined, color: c.primary),
                          onPressed: () => TaskActions.schedule(context, ref, t, title: 'Lên lịch'),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  static int _byDoneThenTime(Task a, Task b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    return a.due!.compareTo(b.due!);
  }

  static Map<DateTime, List<Task>> _groupByDay(List<Task> tasks) {
    final map = <DateTime, List<Task>>{};
    for (final t in tasks) {
      map.putIfAbsent(dayOf(t.due!), () => []).add(t);
    }
    return map;
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({required this.label, required this.active, required this.onTap, this.count});
  final String label;
  final String? count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = active ? c.surface : c.text;
    return Material(
      color: active ? c.text : c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Text(label, style: AppText.label.copyWith(color: fg)),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text(count!, style: AppText.caption.copyWith(color: active ? c.surface : c.textMuted)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Swipe left → snooze sheet; swipe right → delete with undo.
class _SwipeActions extends ConsumerWidget {
  const _SwipeActions({required this.task, required this.child, required this.onDeleted, required this.onRestored});
  final Task task;
  final Widget child;
  final VoidCallback onDeleted;
  final VoidCallback onRestored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    Widget bg(Alignment align, IconData icon, String label, Color fg, Color bg) => Container(
          alignment: align,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: fg, size: 20),
            Text(label, style: AppText.caption.copyWith(color: fg)),
          ]),
        );

    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: task.done ? DismissDirection.startToEnd : DismissDirection.horizontal,
      background: bg(Alignment.centerLeft, Icons.delete_outline_rounded, 'Xoá', c.danger, c.dangerSoft),
      secondaryBackground: bg(Alignment.centerRight, Icons.schedule_rounded, 'Hoãn', c.warning, c.warningSoft),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          await TaskActions.schedule(context, ref, task, allowClear: true);
          return false; // the row moves via the DB stream
        }
        return TaskActions.confirmDelete(context, task);
      },
      onDismissed: (_) {
        onDeleted();
        TaskActions.delete(context, ref, task, onUndo: onRestored, confirmed: true);
      },
      child: child,
    );
  }
}

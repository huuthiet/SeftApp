import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/action_feedback.dart';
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

enum _Filter { today, upcoming, inbox, done, cancelled }

/// Figma screen "03 · Công việc".
///
/// Tap → detail · swipe left → snooze sheet · swipe right → delete (undo) ·
/// long-press (or "Chọn") → multi-select: complete / cancel many at once.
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

  /// Multi-select mode and the picked task ids.
  bool _selecting = false;
  final Set<int> _selected = {};

  void _startSelect([int? id]) => setState(() {
    _selecting = true;
    if (id != null) _selected.add(id);
  });

  void _endSelect() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  void _toggleSelected(int id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tasks = (ref.watch(tasksProvider).value ?? const <Task>[]).where((t) => !_hidden.contains(t.id)).toList();
    final cancelled = (ref.watch(cancelledTasksProvider).value ?? const <Task>[])
        .where((t) => !_hidden.contains(t.id))
        .toList();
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
      if (_filter == _Filter.cancelled) ('ĐÃ HUỶ · ${cancelled.length}', c.textMuted, cancelled.take(100).toList()),
    ];

    // What multi-select can act on in this tab.
    final selectable = [
      for (final (_, _, list) in groups)
        for (final t in list)
          if (_filter == _Filter.cancelled || !t.done) t,
    ];
    final picked = selectable.where((t) => _selected.contains(t.id)).toList();
    final canSelect = _filter != _Filter.done && selectable.isNotEmpty;

    final counts = {
      _Filter.today: overdue.length + dueToday.where((t) => !t.done).length,
      _Filter.upcoming: upcoming.length,
      _Filter.inbox: inbox.length,
      _Filter.done: 0,
      _Filter.cancelled: 0,
    };
    const labels = {
      _Filter.today: 'Hôm nay',
      _Filter.upcoming: 'Sắp tới',
      _Filter.inbox: 'Inbox',
      _Filter.done: 'Đã xong',
      _Filter.cancelled: 'Đã huỷ',
    };
    const emptyText = {
      _Filter.today: 'Hôm nay không còn việc nào',
      _Filter.upcoming: 'Chưa có việc nào sắp tới',
      _Filter.inbox: 'Inbox trống',
      _Filter.done: 'Chưa hoàn thành việc nào',
      _Filter.cancelled: 'Chưa huỷ việc nào',
    };
    const emptyIcon = {
      _Filter.today: Icons.task_alt_rounded,
      _Filter.upcoming: Icons.event_available_outlined,
      _Filter.inbox: Icons.inbox_outlined,
      _Filter.done: Icons.check_circle_outline_rounded,
      _Filter.cancelled: Icons.block_rounded,
    };
    const emptyHint = {
      _Filter.today: 'Thêm nhanh: "gọi mẹ 17h", "họp T6 9h #work"',
      _Filter.upcoming: 'Việc có hạn từ ngày mai sẽ nằm ở đây.',
      _Filter.inbox: 'Việc chưa có hạn nằm ở đây, chờ bạn lên lịch.',
      _Filter.cancelled: 'Việc đã huỷ nằm ở đây — mở ra để khôi phục.',
    };

    final header = _selecting
        ? Row(
            children: [
              IconButton(
                tooltip: 'Thoát chọn',
                onPressed: _endSelect,
                icon: Icon(Icons.close_rounded, color: c.text),
              ),
              Expanded(
                child: Text(
                  picked.isEmpty ? 'Chọn việc' : 'Đã chọn ${picked.length}',
                  style: AppText.title.copyWith(color: c.text),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (picked.length == selectable.length) {
                    _selected.clear();
                  } else {
                    _selected.addAll(selectable.map((t) => t.id));
                  }
                }),
                child: Text(picked.length == selectable.length && selectable.isNotEmpty ? 'Bỏ chọn' : 'Chọn tất cả'),
              ),
            ],
          )
        : Row(
            children: [
              Expanded(
                child: Text('Công việc', style: AppText.display.copyWith(color: c.text)),
              ),
              if (canSelect)
                TextButton.icon(
                  onPressed: _startSelect,
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('Chọn'),
                ),
              TextButton.icon(
                onPressed: () => context.push('/notes'),
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: const Text('Ghi chú'),
              ),
            ],
          );

    final list = ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, _selecting ? 96 : 24),
      children: [
        header,
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in _Filter.values) ...[
                _FilterPill(
                  label: labels[f]!,
                  count: counts[f]! > 0 ? '${counts[f]}' : null,
                  active: f == _filter,
                  onTap: () => setState(() {
                    _filter = f;
                    _selecting = false;
                    _selected.clear();
                  }),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        if (_filter == _Filter.inbox && inbox.isNotEmpty && !_selecting) ...[
          const SizedBox(height: 12),
          Text('Bấm 📅 để lên lịch cho từng việc', style: AppText.caption.copyWith(color: c.textMuted)),
        ],
        if (canSelect && !_selecting && selectable.length > 1) ...[
          const SizedBox(height: 12),
          Text('Nhấn giữ một việc để chọn nhiều việc cùng lúc', style: AppText.caption.copyWith(color: c.textMuted)),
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
              actionLabel: _filter == _Filter.done || _filter == _Filter.cancelled ? null : 'Thêm việc',
              onAction: () => showQuickAddSheet(context),
            ),
          for (final t in list) ...[
            _buildRow(context, t, selectable: selectable.contains(t)),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endSelect();
      },
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: list),
            if (_selecting)
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: _SelectionBar(
                  cancelledTab: _filter == _Filter.cancelled,
                  count: picked.length,
                  onComplete: () async {
                    if (await TaskActions.completeMany(context, ref, picked)) _endSelect();
                  },
                  onCancel: () async {
                    if (await TaskActions.cancel(context, ref, picked)) _endSelect();
                  },
                  onRestore: () async {
                    final repo = ref.read(taskRepositoryProvider);
                    final fb = ActionFeedback.of(context);
                    for (final t in picked) {
                      await repo.uncancel(t.id);
                    }
                    fb.done(
                      picked.length == 1 ? 'Đã khôi phục' : 'Đã khôi phục ${picked.length} việc',
                      icon: Icons.restore_rounded,
                    );
                    _endSelect();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, Task t, {required bool selectable}) {
    final c = context.colors;
    if (_selecting) {
      final tap = selectable ? () => _toggleSelected(t.id) : null;
      return Opacity(
        opacity: selectable ? 1 : 0.5,
        child: TaskTile(task: t, selected: _selected.contains(t.id), onTap: tap, onToggle: tap),
      );
    }
    return _SwipeActions(
      task: t,
      onDeleted: () => setState(() => _hidden.add(t.id)),
      onRestored: () {
        if (mounted) setState(() => _hidden.remove(t.id));
      },
      child: TaskTile(
        task: t,
        onTap: () => context.push('/task/${t.id}'),
        onLongPress: selectable && _filter != _Filter.done ? () => _startSelect(t.id) : null,
        onToggle: t.cancelled ? null : () => TaskActions.toggle(context, ref, t),
        onStep: (d) => ref.read(taskRepositoryProvider).step(t.id, d),
        trailing: t.cancelled
            ? IconButton(
                tooltip: 'Khôi phục',
                icon: Icon(Icons.restore_rounded, color: c.primary),
                onPressed: () => TaskActions.restore(context, ref, t),
              )
            : _filter == _Filter.inbox
            ? IconButton(
                tooltip: 'Lên lịch',
                icon: Icon(Icons.event_outlined, color: c.primary),
                onPressed: () => TaskActions.schedule(context, ref, t, title: 'Lên lịch'),
              )
            : null,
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

/// Bottom bar of multi-select: "Hoàn thành" / "Huỷ việc" (or "Khôi phục" in
/// the "Đã huỷ" tab) for the picked tasks.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.cancelledTab,
    required this.count,
    required this.onComplete,
    required this.onCancel,
    required this.onRestore,
  });

  final bool cancelledTab;
  final int count;
  final VoidCallback onComplete;
  final VoidCallback onCancel;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = count > 0;
    final n = enabled ? ' ($count)' : '';
    return Material(
      color: c.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: cancelledTab
            ? FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: enabled ? onRestore : null,
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: Text('Khôi phục$n'),
              )
            : Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: enabled ? onCancel : null,
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Huỷ việc'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: enabled ? onComplete : null,
                      icon: const Icon(Icons.task_alt_rounded, size: 18),
                      label: Text('Hoàn thành$n'),
                    ),
                  ),
                ],
              ),
      ),
    );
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
          child: Row(
            children: [
              Text(label, style: AppText.label.copyWith(color: fg)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(count!, style: AppText.caption.copyWith(color: active ? c.surface : c.textMuted)),
              ],
            ],
          ),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: fg, size: 20),
          Text(label, style: AppText.caption.copyWith(color: fg)),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: task.done || task.cancelled ? DismissDirection.startToEnd : DismissDirection.horizontal,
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

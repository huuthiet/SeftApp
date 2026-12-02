import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

enum _Filter { today, upcoming, inbox, done }

/// Figma screen "03 · Công việc".
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _Filter _filter = _Filter.today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final repo = ref.read(taskRepositoryProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? day(Task t) => t.due == null ? null : DateTime(t.due!.year, t.due!.month, t.due!.day);

    final overdue = tasks.where((t) => t.isOverdue(now)).toList();
    final dueToday = tasks.where((t) => day(t) == today).toList()..sort((a, b) => (a.done ? 1 : 0).compareTo(b.done ? 1 : 0));
    final upcoming = tasks.where((t) => !t.done && day(t) != null && day(t)!.isAfter(today)).toList()..sort((a, b) => a.due!.compareTo(b.due!));
    final inbox = tasks.where((t) => !t.done && t.due == null).toList();
    final done = tasks.where((t) => t.done).toList();

    final groups = <(String, Color, List<Task>)>[
      if (_filter == _Filter.today) ...[
        if (overdue.isNotEmpty) ('QUÁ HẠN · ${overdue.length}', c.danger, overdue),
        ('HÔM NAY · ${dueToday.length}', c.textMuted, dueToday),
      ],
      if (_filter == _Filter.upcoming) ('SẮP TỚI · ${upcoming.length}', c.textMuted, upcoming),
      if (_filter == _Filter.inbox) ('INBOX · ${inbox.length}', c.textMuted, inbox),
      if (_filter == _Filter.done) ('ĐÃ XONG · ${done.length}', c.textMuted, done),
    ];

    final counts = {
      _Filter.today: overdue.length + dueToday.where((t) => !t.done).length,
      _Filter.upcoming: upcoming.length,
      _Filter.inbox: inbox.length,
      _Filter.done: 0,
    };
    const labels = {_Filter.today: 'Hôm nay', _Filter.upcoming: 'Sắp tới', _Filter.inbox: 'Inbox', _Filter.done: 'Đã xong'};

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(child: Text('Công việc', style: AppText.display.copyWith(color: c.text))),
            RoundIconButton(icon: Icons.search_rounded, onPressed: () {}),
            const SizedBox(width: 8),
            RoundIconButton(icon: Icons.more_horiz_rounded, onPressed: () {}),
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
          for (final (title, color, list) in groups) ...[
            const SizedBox(height: 18),
            Text(title, style: AppText.label.copyWith(color: color)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('Không có việc nào 🎉', style: AppText.body.copyWith(color: c.textMuted))),
              ),
            for (final t in list) ...[
              _SwipeToSnooze(
                task: t,
                child: TaskTile(
                  task: t,
                  onToggle: () => repo.toggleDone(t.id),
                  onStep: (d) => repo.step(t.id, d),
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

/// Swipe left to snooze to tomorrow.
class _SwipeToSnooze extends ConsumerWidget {
  const _SwipeToSnooze({required this.task, required this.child});
  final Task task;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    if (task.done) return child;
    return Dismissible(
      key: ValueKey('snooze-${task.id}-${task.due}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await ref.read(taskRepositoryProvider).snooze(task.id);
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã hoãn "${task.title}" sang mai')));
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(color: c.warningSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.schedule_rounded, color: c.warning, size: 18),
          Text('Mai', style: AppText.caption.copyWith(color: c.warning)),
        ]),
      ),
      child: child,
    );
  }
}

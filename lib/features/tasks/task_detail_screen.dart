import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/navigation.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../reminders/reminder_prompt.dart';
import '../../data/recurrence.dart';
import '../../data/repositories/task_repository.dart';
import 'schedule_sheet.dart';
import 'task_actions.dart';

/// Task detail / edit screen. Every change is saved immediately.
class TaskDetailScreen extends ConsumerStatefulWidget {
  const TaskDetailScreen({super.key, required this.id});
  final int id;

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  TextEditingController? _title;
  TextEditingController? _note;
  final _newSubtask = TextEditingController();
  Timer? _debounce;

  // Kept outside `ref` so pending text can still be saved in dispose().
  late final TaskRepository _repo;
  Task? _latest;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(taskRepositoryProvider);
  }

  @override
  void dispose() {
    _flushText();
    _title?.dispose();
    _note?.dispose();
    _newSubtask.dispose();
    super.dispose();
  }

  void _initControllers(Task t) {
    _title ??= TextEditingController(text: t.title);
    _note ??= TextEditingController(text: t.note ?? '');
  }

  void _scheduleTextSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _flushText);
  }

  void _flushText() {
    _debounce?.cancel();
    final task = _latest;
    if (task == null || _title == null) return;
    final title = _title!.text.trim();
    if (title.isNotEmpty && title != task.title) _repo.rename(task.id, title);
    final note = _note!.text.trim();
    if (note != (task.note ?? '')) _repo.setNote(task.id, note);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = ref.watch(taskByIdProvider(widget.id));
    final loading = ref.watch(tasksProvider).isLoading || ref.watch(cancelledTasksProvider).isLoading;
    final repo = _repo;
    _latest = task;

    if (task == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: loading
              ? const CircularProgressIndicator()
              : Text('Không tìm thấy việc này', style: AppText.body.copyWith(color: c.textMuted)),
        ),
      );
    }
    _initControllers(task);
    final rule = Recurrence.parse(task.recurrence);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết việc'),
        actions: [
          if (task.cancelled)
            IconButton(
              tooltip: 'Khôi phục',
              icon: Icon(Icons.restore_rounded, color: c.primary),
              onPressed: () => TaskActions.restore(context, ref, task),
            )
          else if (!task.done && !task.isSubtask)
            IconButton(
              tooltip: 'Huỷ việc',
              icon: Icon(Icons.block_rounded, color: c.textMuted),
              onPressed: () async {
                final router = GoRouter.of(context);
                if (!await TaskActions.confirmCancel(context, [task])) return;
                _flushText();
                if (!context.mounted) return;
                router.popOr('/tasks');
                await TaskActions.cancel(context, ref, [task], confirmed: true);
              },
            ),
          IconButton(
            tooltip: 'Xoá',
            icon: Icon(Icons.delete_outline_rounded, color: c.danger),
            onPressed: () async {
              final router = GoRouter.of(context);
              if (!await TaskActions.confirmDelete(context, task)) return;
              _debounce?.cancel();
              _latest = null; // don't re-save text of a deleted task
              if (!context.mounted) return;
              // Close the page first: the "done" popup then sits on the list.
              router.popOr('/tasks');
              await TaskActions.delete(context, ref, task, confirmed: true);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (task.cancelled) ...[
            Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                child: Row(children: [
                  Icon(Icons.block_rounded, size: 18, color: c.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đã huỷ · ${formatDayLabel(task.cancelledAt!)}',
                      style: AppText.label.copyWith(color: c.textMuted),
                    ),
                  ),
                  TextButton(onPressed: () => TaskActions.restore(context, ref, task), child: const Text('Khôi phục')),
                ]),
              ),
            ),
            const SizedBox(height: 8),
          ],
          // Title
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: AppCheckbox(value: task.done, onChanged: (_) => TaskActions.toggle(context, ref, task)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _title,
                onChanged: (_) => _scheduleTextSave(),
                maxLines: null,
                textInputAction: TextInputAction.done,
                style: AppText.title.copyWith(
                  color: task.done ? c.textMuted : c.text,
                  decoration: task.done ? TextDecoration.lineThrough : null,
                ),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                  hintText: 'Tên việc',
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            onChanged: (_) => _scheduleTextSave(),
            minLines: 2,
            maxLines: 8,
            style: AppText.body.copyWith(color: c.text),
            decoration: InputDecoration(fillColor: c.surface, hintText: 'Thêm ghi chú…'),
          ),
          const SizedBox(height: 16),

          // Schedule / repeat / priority
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              _SettingRow(
                icon: Icons.event_outlined,
                label: 'Hạn',
                value: task.due == null ? 'Không có (Inbox)' : formatDayLabel(task.due!),
                valueColor: task.isOverdue(DateTime.now()) ? c.danger : null,
                onTap: () async {
                  final picked = await showScheduleSheet(context, title: 'Đặt hạn', current: task.due, allowClear: true);
                  if (picked == null) return;
                  final day = picked.value;
                  if (day == null) {
                    await repo.setDue(task.id, null);
                    await repo.setRecurrence(task.id, null); // recurrence needs a date
                  } else {
                    final keep = task.hasTime && task.due != null;
                    await repo.setDue(
                      task.id,
                      keep ? DateTime(day.year, day.month, day.day, task.due!.hour, task.due!.minute) : day,
                      hasTime: keep,
                    );
                  }
                },
              ),
              if (task.due != null)
                _SettingRow(
                  icon: Icons.schedule_rounded,
                  label: 'Giờ',
                  value: task.hasTime ? formatTime(task.due!) : 'Cả ngày',
                  trailing: task.hasTime
                      ? IconButton(
                          tooltip: 'Bỏ giờ',
                          icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                          onPressed: () => repo.setDue(task.id, task.due, hasTime: false),
                        )
                      : null,
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: task.hasTime ? TimeOfDay.fromDateTime(task.due!) : const TimeOfDay(hour: 9, minute: 0),
                    );
                    if (t == null) return;
                    final d = task.due!;
                    await repo.setDue(task.id, DateTime(d.year, d.month, d.day, t.hour, t.minute), hasTime: true);
                    if (context.mounted) await ReminderPrompt.offer(context, ref, what: task.title);
                  },
                ),
              _SettingRow(
                icon: Icons.repeat_rounded,
                label: 'Lặp lại',
                value: rule?.label() ?? 'Không',
                onTap: () async {
                  final picked = await showRecurrenceSheet(context, current: rule, due: task.due);
                  if (picked == null) return;
                  if (picked.value != null && task.due == null) await repo.setDue(task.id, today());
                  await repo.setRecurrence(task.id, picked.value);
                },
              ),
              _PriorityRow(
                value: task.priority,
                onChanged: (p) => repo.setPriority(task.id, p),
              ),
              _SettingRow(
                icon: Icons.timer_outlined,
                label: 'Tập trung',
                value: () {
                  final m = FocusStats.minutesForTask(ref.watch(focusSessionsProvider).value ?? const [], task.id);
                  return m == 0 ? 'Bắt đầu' : 'Đã làm $m phút';
                }(),
                onTap: () => context.push('/focus?task=${task.id}'),
              ),
            ]),
          ),
          const SizedBox(height: 20),

          // Tags
          const SectionHeader(title: 'Tag'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final tag in task.tags)
              InputChip(
                label: Text('#$tag', style: AppText.label.copyWith(color: c.primary)),
                backgroundColor: c.primarySoft,
                side: BorderSide.none,
                deleteIconColor: c.primary,
                onDeleted: () => repo.setTags(task.id, [...task.tags]..remove(tag)),
              ),
            ActionChip(
              avatar: Icon(Icons.add_rounded, size: 16, color: c.textMuted),
              label: Text('Thêm tag', style: AppText.label.copyWith(color: c.textMuted)),
              backgroundColor: c.surface,
              side: BorderSide(color: c.border),
              onPressed: () async {
                final tag = await _askText(context, title: 'Thêm tag', hint: 'vd: work');
                final clean = tag?.trim().replaceAll('#', '').replaceAll(RegExp(r'\s+'), '-').toLowerCase();
                if (clean == null || clean.isEmpty || task.tags.contains(clean)) return;
                await repo.setTags(task.id, [...task.tags, clean]);
              },
            ),
          ]),
          const SizedBox(height: 20),

          // Subtasks
          SectionHeader(
            title: 'Việc con',
            count: task.subtasks.isEmpty ? null : '${task.subtasksDone}/${task.subtasks.length}',
          ),
          AppCard(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            child: Column(children: [
              for (final s in task.subtasks)
                Row(children: [
                  AppCheckbox(value: s.done, onChanged: (_) => TaskActions.toggle(context, ref, s)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      s.title,
                      style: AppText.body.copyWith(
                        color: s.done ? c.textMuted : c.text,
                        decoration: s.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Xoá việc con',
                    icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                    onPressed: () => TaskActions.delete(context, ref, s),
                  ),
                ]),
              Row(children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(Icons.add_rounded, color: c.primary, size: 20),
                ),
                Expanded(
                  child: TextField(
                    controller: _newSubtask,
                    textInputAction: TextInputAction.done,
                    style: AppText.body.copyWith(color: c.text),
                    decoration: const InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Thêm việc con',
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    onSubmitted: (v) {
                      if (v.trim().isEmpty) return;
                      repo.addSubtask(task.id, v.trim());
                      _newSubtask.clear();
                    },
                  ),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 20),

          // Actions & info
          if (!task.done && task.due != null)
            OutlinedButton.icon(
              onPressed: () => TaskActions.schedule(context, ref, task),
              icon: const Icon(Icons.schedule_rounded, size: 18),
              label: const Text('Hoãn'),
            ),
          const SizedBox(height: 12),
          Text(
            [
              if (task.createdAt != null) 'Tạo ${formatDayInSentence(task.createdAt!)} lúc ${formatTime(task.createdAt!)}',
              if (task.postponedCount > 0) 'đã dời ${task.postponedCount} lần',
              if (task.completedAt != null) 'xong ${formatDayInSentence(task.completedAt!)}',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: task.postponedCount >= 3 ? c.warning : c.textMuted),
          ),
        ],
      ),
    );
  }

  static Future<String?> _askText(BuildContext context, {required String title, String? hint}) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Thêm')),
        ],
      ),
    ).whenComplete(controller.dispose);
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, trailing == null ? 14 : 4, trailing == null ? 16 : 4, trailing == null ? 14 : 4),
        child: Row(children: [
          Icon(icon, size: 20, color: c.textMuted),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppText.body.copyWith(color: c.text))),
          const SizedBox(width: 8),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: AppText.bodyMedium.copyWith(color: valueColor ?? c.primary))),
          ?trailing,
        ]),
      ),
    );
  }
}

class _PriorityRow extends StatelessWidget {
  const _PriorityRow({required this.value, required this.onChanged});
  final Priority value;
  final ValueChanged<Priority> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final options = [
      (Priority.p1, 'P1', c.danger),
      (Priority.p2, 'P2', c.warning),
      (Priority.p3, 'P3', c.primary),
      (Priority.none, '—', c.textMuted),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
      child: Row(children: [
        Icon(Icons.flag_outlined, size: 20, color: c.textMuted),
        const SizedBox(width: 12),
        Text('Ưu tiên', style: AppText.body.copyWith(color: c.text)),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (p, label, color) in options)
                GestureDetector(
                  onTap: () => onChanged(p),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: p == value ? color : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: p == value ? color : c.border),
                    ),
                    child: Text(label, style: AppText.label.copyWith(color: p == value ? c.onPrimary : color)),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

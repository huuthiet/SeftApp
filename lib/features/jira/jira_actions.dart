import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import 'jira_controller.dart';
import 'jira_models.dart';
import 'jira_widgets.dart';

/// Actions shared by the board and the issue screen.
abstract final class JiraActions {
  /// Moves [issue] to [column]. Asks first when it completes the issue;
  /// then a "done" popup with undo.
  static Future<void> moveTo(BuildContext context, WidgetRef ref, JiraIssue issue, JiraColumn column) async {
    final to = column.statuses.first;
    if (column.has(issue.status)) return;
    final fb = ActionFeedback.of(context);
    final completing = to.category == JiraStatusCategory.done;
    if (completing &&
        !await fb.confirm(
          title: 'Hoàn thành ${issue.key}?',
          message: '"${issue.summary}" sẽ chuyển sang ${column.name}',
          confirmLabel: 'Hoàn thành',
          icon: Icons.task_alt_rounded,
        )) {
      return;
    }
    final from = issue.status;
    final board = ref.read(jiraBoardProvider.notifier);
    try {
      await board.transition(issue, to);
    } catch (e) {
      fb.done('Không chuyển được', detail: '$e', icon: Icons.error_outline_rounded);
      return;
    }
    fb.done(
      completing ? 'Đã hoàn thành' : 'Đã chuyển sang ${column.name}',
      detail: issue.key,
      icon: completing ? Icons.check_rounded : Icons.swap_horiz_rounded,
      onUndo: () => board.transition(issue.copyWith(status: to), from),
    );
  }

  /// "Chuyển sang…": every column, the current one ticked.
  static Future<void> pickColumn(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final columns = ref.read(jiraBoardProvider).value?.columns ?? const [];
    final picked = await showModalBottomSheet<JiraColumn>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => _SheetList(
        title: 'Chuyển ${issue.key} sang',
        children: [
          for (final col in columns)
            ListTile(
              leading: JiraStatusPill(col.statuses.first),
              title: Text(col.name, style: AppText.bodyMedium.copyWith(color: context.colors.text)),
              trailing: col.has(issue.status) ? Icon(Icons.check_rounded, color: context.colors.primary) : null,
              onTap: () => Navigator.pop(context, col),
            ),
        ],
      ),
    );
    if (picked != null && context.mounted) await moveTo(context, ref, issue, picked);
  }

  /// Assign to someone (or nobody).
  static Future<void> pickAssignee(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final d = ref.read(jiraBoardProvider).value;
    if (d == null) return;
    final me = ref.read(jiraSessionProvider)?.user;
    final picked = await showModalBottomSheet<(JiraUser?,)>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final c = context.colors;
        Widget tile(JiraUser? u, String name) => ListTile(
              leading: JiraAvatar(u, size: 32),
              title: Text(name, style: AppText.bodyMedium.copyWith(color: c.text)),
              trailing: issue.assignee == u ? Icon(Icons.check_rounded, color: c.primary) : null,
              onTap: () => Navigator.pop(context, (u,)),
            );
        return _SheetList(title: 'Giao ${issue.key} cho', children: [
          if (me != null) tile(me, '${me.displayName} (tôi)'),
          for (final u in d.people.where((u) => u != me)) tile(u, u.displayName),
          tile(null, 'Chưa giao'),
        ]);
      },
    );
    if (picked == null || picked.$1 == issue.assignee || !context.mounted) return;
    final fb = ActionFeedback.of(context);
    final before = issue.assignee;
    final board = ref.read(jiraBoardProvider.notifier);
    await board.assign(issue, picked.$1);
    fb.done(
      picked.$1 == null ? 'Đã bỏ giao' : 'Đã giao cho ${picked.$1!.displayName}',
      detail: issue.key,
      icon: Icons.person_outline_rounded,
      onUndo: () => board.assign(issue.copyWith(assignee: picked.$1), before),
    );
  }

  /// New issue in the shown sprint (first column).
  static Future<void> create(BuildContext context, WidgetRef ref) async {
    final d = ref.read(jiraBoardProvider).value;
    if (d == null) return;
    final created = await showModalBottomSheet<JiraIssue>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _CreateSheet(data: d),
    );
    if (created != null && context.mounted) {
      ActionFeedback.of(context).done('Đã tạo ${created.key}', detail: created.summary);
    }
  }
}

class _SheetList extends StatelessWidget {
  const _SheetList({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text(title, style: AppText.title.copyWith(color: context.colors.text)),
        ),
        Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: children)),
      ]),
    );
  }
}

class _CreateSheet extends ConsumerStatefulWidget {
  const _CreateSheet({required this.data});
  final JiraBoardData data;

  @override
  ConsumerState<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends ConsumerState<_CreateSheet> {
  final _summary = TextEditingController();
  var _type = JiraIssueType.task;
  JiraUser? _assignee;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _assignee = ref.read(jiraSessionProvider)?.user;
  }

  @override
  void dispose() {
    _summary.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_summary.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final issue = await ref.read(jiraBoardProvider.notifier).create(summary: _summary.text.trim(), type: _type, assignee: _assignee);
    navigator.pop(issue);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = widget.data;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tạo thẻ · ${d.project.key}', style: AppText.title.copyWith(color: c.text)),
          if (d.sprint != null) Text('Vào ${d.sprint!.name} · ${d.columns.first.name}', style: AppText.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: 14),
          TextField(
            controller: _summary,
            autofocus: true,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(fillColor: c.bg, labelText: 'Tiêu đề (vd: [FE] Màn hình giỏ hàng)'),
          ),
          const SizedBox(height: 14),
          Text('Loại', style: AppText.label.copyWith(color: c.textMuted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in [JiraIssueType.task, JiraIssueType.bug, JiraIssueType.story])
              ChoicePill(label: t.label, avatar: JiraTypeIcon(t), selected: _type == t, onTap: () => setState(() => _type = t)),
          ]),
          const SizedBox(height: 14),
          Text('Người làm', style: AppText.label.copyWith(color: c.textMuted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final u in [...d.people, null])
              ChoicePill(
                label: u == null ? 'Chưa giao' : u.displayName.split(' ').last,
                avatar: JiraAvatar(u, size: 20),
                selected: _assignee == u,
                onTap: () => setState(() => _assignee = u),
              ),
          ]),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _summary.text.trim().isEmpty || _saving ? null : _save,
            child: Text(_saving ? 'Đang tạo…' : 'Tạo thẻ'),
          ),
        ]),
      ),
    );
  }
}

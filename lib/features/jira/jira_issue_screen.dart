import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import 'jira_actions.dart';
import 'jira_adf.dart';
import 'jira_controller.dart';
import 'jira_issue_edits.dart';
import 'jira_models.dart';
import 'jira_widgets.dart';

/// `/jira/issue/:key`, laid out like Jira's issue view:
/// title, add buttons, description (ADF), attachments, sub-tasks, linked
/// issues, activity (all / comments / history / work log) and, beside it on
/// wide screens, status, watchers, details, development, dates.
class JiraIssueScreen extends ConsumerStatefulWidget {
  const JiraIssueScreen({super.key, required this.issueKey});
  final String issueKey;

  /// From this width: two columns like Jira web.
  static const wideFrom = 900.0;

  @override
  ConsumerState<JiraIssueScreen> createState() => _JiraIssueScreenState();
}

enum _Activity { all, comments, history, work }

class _JiraIssueScreenState extends ConsumerState<JiraIssueScreen> {
  var _activity = _Activity.comments;

  void _open(String url) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Mở: $url')));

  String get _webUrl => 'https://${ref.read(jiraSessionProvider)?.site ?? 'jira'}/browse/${widget.issueKey}';

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(jiraBoardProvider).isLoading;
    final issue = ref.watch(jiraIssueProvider(widget.issueKey));
    if (issue == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.issueKey)),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(icon: Icons.search_off_rounded, title: 'Không tìm thấy thẻ', message: 'Thẻ có thể đã bị xoá hoặc ở sprint khác.'),
      );
    }
    final data = ref.watch(jiraBoardProvider).value!;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _Breadcrumb(issue: issue),
        actions: [
          _WatchButton(issue: issue),
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (v) async {
              switch (v) {
                case 'copy':
                  await Clipboard.setData(ClipboardData(text: _webUrl));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép link')));
                case 'web':
                  _open(_webUrl);
                case 'log':
                  if (context.mounted) await JiraIssueEdits.logWork(context, ref, issue);
                case 'watch':
                  if (context.mounted) await JiraIssueEdits.toggleWatch(context, ref, issue);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.link_rounded), title: Text('Sao chép link'))),
              const PopupMenuItem(value: 'web', child: ListTile(leading: Icon(Icons.open_in_new_rounded), title: Text('Mở trên web Jira'))),
              const PopupMenuItem(value: 'log', child: ListTile(leading: Icon(Icons.timer_outlined), title: Text('Ghi giờ làm'))),
              PopupMenuItem(
                value: 'watch',
                child: ListTile(
                  leading: Icon(issue.watching ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  title: Text(issue.watching ? 'Bỏ theo dõi' : 'Theo dõi'),
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _Composer(issue: issue, people: data.people),
      body: LayoutBuilder(builder: (context, box) {
        final main = _main(context, issue, data);
        final side = _side(context, issue, data);
        if (box.maxWidth < JiraIssueScreen.wideFrom) {
          return MaxWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              // Title, add buttons, status, description… then details,
              // development, dates, and the activity last.
              children: [
                if (ref.watch(jiraRepositoryProvider).isSample) const JiraSampleBanner(margin: EdgeInsets.only(bottom: 10)),
                ...main.take(2),
                side.first,
                ...main.sublist(2, main.length - 2),
                const SizedBox(height: 20),
                ...side.skip(1),
                ...main.skip(main.length - 2),
              ],
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 12, 24), children: [
                  if (ref.watch(jiraRepositoryProvider).isSample) const JiraSampleBanner(margin: EdgeInsets.only(bottom: 10)),
                  ...main,
                ]),
              ),
              SizedBox(width: 360, child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 24, 24), children: side)),
            ]),
          ),
        );
      }),
    );
  }

  /// Left column: title, add buttons (first two kept on top on phones),
  /// description, attachments, sub-tasks, links, activity.
  List<Widget> _main(BuildContext context, JiraIssue issue, JiraBoardData data) {
    final c = context.colors;
    final subtasks = [for (final k in issue.subtasks) ?data.issues.where((i) => i.key == k).firstOrNull];
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(issue.summary, style: AppText.title.copyWith(color: c.text)),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          _AddButton(icon: Icons.attach_file_rounded, label: 'Đính kèm', onTap: () => JiraIssueEdits.addAttachment(context, ref, issue)),
          if (issue.type != JiraIssueType.subtask)
            _AddButton(icon: Icons.account_tree_outlined, label: 'Việc con', onTap: () => JiraIssueEdits.addSubtask(context, ref, issue)),
          _AddButton(icon: Icons.link_rounded, label: 'Liên kết thẻ', onTap: () => JiraIssueEdits.addLink(context, ref, issue)),
        ]),
      ),
      const SectionHeader(title: 'Mô tả'),
      AppCard(child: AdfView(issue.description, onOpenLink: _open)),
      if (issue.attachments.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(title: 'Đính kèm', count: '${issue.attachments.length}'),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: issue.attachments.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _AttachmentTile(a: issue.attachments[i], onTap: () => _open(issue.attachments[i].filename)),
          ),
        ),
      ],
      if (subtasks.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Việc con',
          count: '${subtasks.where((s) => s.status.category == JiraStatusCategory.done).length}/${subtasks.length}',
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [for (final s in subtasks) _IssueRow(ref: s.ref, assignee: s.assignee)]),
        ),
      ],
      if (issue.links.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(title: 'Thẻ liên kết', count: '${issue.links.length}'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final type in JiraLinkType.values)
              if (issue.links.any((l) => l.type == type)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(type.label, style: AppText.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                for (final l in issue.links.where((l) => l.type == type)) _IssueRow(ref: l.target),
              ],
          ]),
        ),
      ],
      const SizedBox(height: 24),
      _activitySection(context, issue),
    ];
  }

  /// Right column: status + details + development + dates.
  List<Widget> _side(BuildContext context, JiraIssue issue, JiraBoardData data) {
    final c = context.colors;
    final column = data.columns.where((col) => col.has(issue.status)).firstOrNull;
    Widget none() => Text('Chưa có', style: AppText.bodyMedium.copyWith(color: c.textMuted));
    final overdue = _overdue(issue);
    final points = issue.storyPoints;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Align(alignment: Alignment.centerLeft, child: _StatusButton(issue: issue, columnName: column?.name ?? issue.status.name)),
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Text('Chi tiết', style: AppText.headline.copyWith(color: c.text)),
          ),
          _Field(
            label: 'Người làm',
            onTap: () => JiraActions.pickAssignee(context, ref, issue),
            child: _person(context, issue.assignee, 'Chưa giao'),
          ),
          _Field(
            label: 'Nhãn',
            onTap: () => JiraIssueEdits.labels(context, ref, issue),
            child: issue.labels.isEmpty ? none() : Wrap(spacing: 6, runSpacing: 4, children: [for (final l in issue.labels) TagChip(l)]),
          ),
          _Field(
            label: 'Thẻ cha',
            onTap: issue.type == JiraIssueType.subtask || issue.type == JiraIssueType.epic ? null : () => JiraIssueEdits.parent(context, ref, issue),
            child: issue.parent == null
                ? none()
                : Row(children: [
                    JiraTypeIcon(issue.parent!.type),
                    const SizedBox(width: 6),
                    Flexible(child: _value(context, '${issue.parent!.key} ${issue.parent!.summary}', color: c.primary)),
                  ]),
          ),
          _Field(
            label: 'Hạn',
            onTap: () => JiraIssueEdits.date(context, ref, issue, start: false),
            child: issue.due == null
                ? none()
                : _value(context, '${JiraIssueEdits.dateText(issue.due!)}${overdue ? ' · quá hạn' : ''}', color: overdue ? c.danger : null),
          ),
          _Field(label: 'Nhóm', onTap: () => JiraIssueEdits.team(context, ref, issue), child: issue.team == null ? none() : _value(context, issue.team!)),
          _Field(
            label: 'Ngày bắt đầu',
            onTap: () => JiraIssueEdits.date(context, ref, issue, start: true),
            child: issue.start == null ? none() : _value(context, JiraIssueEdits.dateText(issue.start!)),
          ),
          _Field(label: 'Sprint', child: data.sprint == null ? none() : _value(context, data.sprint!.name, color: c.primary)),
          _Field(
            label: 'Story points',
            onTap: () => JiraIssueEdits.points(context, ref, issue),
            child: points == null ? none() : _value(context, points % 1 == 0 ? points.toInt().toString() : '$points'),
          ),
          _Field(
            label: 'Phiên bản',
            onTap: () => JiraIssueEdits.versions(context, ref, issue),
            child: issue.fixVersions.isEmpty ? none() : _value(context, issue.fixVersions.join(', ')),
          ),
          _Field(
            label: 'Ưu tiên',
            onTap: () => JiraIssueEdits.priority(context, ref, issue),
            child: Row(children: [JiraPriorityIcon(issue.priority), const SizedBox(width: 6), Flexible(child: _value(context, issue.priority.label))]),
          ),
          _Field(label: 'Người báo cáo', child: _person(context, issue.reporter, '—')),
          const SizedBox(height: 4),
        ]),
      ),
      const SizedBox(height: 14),
      _Development(dev: issue.dev, onOpen: _open),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
        child: Text(
          'Tạo ${jiraAgo(issue.created)} · Cập nhật ${jiraAgo(issue.updated)}',
          style: AppText.caption.copyWith(color: c.textMuted),
        ),
      ),
    ];
  }

  Widget _activitySection(BuildContext context, JiraIssue issue) {
    final c = context.colors;
    final entries = <(DateTime, Widget)>[
      if (_activity == _Activity.all || _activity == _Activity.comments)
        for (final cm in issue.comments) (cm.created, _CommentTile(comment: cm, onOpenLink: _open)),
      if (_activity == _Activity.all || _activity == _Activity.history)
        for (final h in issue.history) (h.created, _HistoryTile(change: h)),
      if (_activity == _Activity.all || _activity == _Activity.work)
        for (final w in issue.worklogs) (w.started, _WorkTile(log: w)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final empty = switch (_activity) {
      _Activity.comments => 'Chưa có bình luận',
      _Activity.history => 'Chưa có thay đổi',
      _Activity.work => 'Chưa ghi giờ làm',
      _Activity.all => 'Chưa có hoạt động',
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Hoạt động', style: AppText.headline.copyWith(color: c.text)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (a, label) in [
          (_Activity.all, 'Tất cả'),
          (_Activity.comments, 'Bình luận ${issue.comments.length}'),
          (_Activity.history, 'Lịch sử'),
          (_Activity.work, 'Ghi giờ'),
        ])
          ChoicePill(label: label, strong: true, selected: _activity == a, onTap: () => setState(() => _activity = a)),
      ]),
      const SizedBox(height: 14),
      if (_activity == _Activity.work)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Expanded(
              child: Text(
                issue.loggedMinutes == 0 ? 'Chưa ghi giờ' : 'Đã ghi ${JiraIssueEdits.minutesText(issue.loggedMinutes)}',
                style: AppText.bodyMedium.copyWith(color: c.text),
              ),
            ),
            FilledButton.tonalIcon(
              // The theme's buttons are full width; this one sits in a row.
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => JiraIssueEdits.logWork(context, ref, issue),
              icon: const Icon(Icons.timer_outlined, size: 18),
              label: const Text('Ghi giờ làm'),
            ),
          ]),
        ),
      if (entries.isEmpty)
        Text(empty, style: AppText.label.copyWith(color: c.textMuted))
      else
        for (final (_, w) in entries) w,
    ]);
  }

  static bool _overdue(JiraIssue i) {
    if (i.due == null || i.status.category == JiraStatusCategory.done) return false;
    final now = DateTime.now();
    return i.due!.isBefore(DateTime(now.year, now.month, now.day));
  }

  static Widget _value(BuildContext context, String text, {Color? color}) =>
      Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(color: color ?? context.colors.text));

  static Widget _person(BuildContext context, JiraUser? u, String empty) => Row(children: [
        JiraAvatar(u, size: 24),
        const SizedBox(width: 8),
        Flexible(child: _value(context, u?.displayName ?? empty, color: u == null ? context.colors.textMuted : null)),
      ]);
}

/// "CAF-470 / ☑ CAF-480": parent (tap opens it when on this board) + key.
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.issue});
  final JiraIssue issue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = issue.parent;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (p != null) ...[
        Flexible(
          child: InkWell(
            onTap: () => context.push('/jira/issue/${p.key}'),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              JiraTypeIcon(p.type, size: 16),
              const SizedBox(width: 4),
              Flexible(child: Text(p.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: c.textMuted))),
            ]),
          ),
        ),
        Text('  /  ', style: AppText.label.copyWith(color: c.textMuted)),
      ],
      JiraTypeIcon(issue.type, size: 18),
      const SizedBox(width: 6),
      Text(issue.key, style: AppText.headline.copyWith(color: c.text)),
    ]);
  }
}

class _WatchButton extends ConsumerWidget {
  const _WatchButton({required this.issue});
  final JiraIssue issue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Tooltip(
      message: issue.watching ? 'Đang theo dõi · chạm để bỏ' : 'Theo dõi thẻ này',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () => JiraIssueEdits.toggleWatch(context, ref, issue),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: issue.watching ? c.primarySoft : null,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: issue.watching ? c.primary : c.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.visibility_outlined, size: 18, color: issue.watching ? c.primary : c.textMuted),
            const SizedBox(width: 4),
            Text('${issue.watchers}', style: AppText.label.copyWith(color: issue.watching ? c.primary : c.text)),
          ]),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 12)),
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
}

/// Status as a button: tap → "Chuyển sang…".
class _StatusButton extends ConsumerWidget {
  const _StatusButton({required this.issue, required this.columnName});
  final JiraIssue issue;
  final String columnName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (bg, fg) = jiraStatusColors(context, issue.status.category);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () => JiraActions.pickColumn(context, ref, issue),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(columnName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: fg, fontWeight: FontWeight.w700)),
            ),
            Icon(Icons.expand_more_rounded, size: 20, color: fg),
          ]),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.onTap});
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(children: [
          SizedBox(width: 108, child: Text(label, style: AppText.label.copyWith(color: c.textMuted))),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: child)),
          if (onTap != null) Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
        ]),
      ),
    );
  }
}

/// Sub-task / linked issue row: type, key, summary, status, avatar.
class _IssueRow extends StatelessWidget {
  const _IssueRow({required this.ref, this.assignee});
  final JiraIssueRef ref;
  final JiraUser? assignee;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = ref.status?.category == JiraStatusCategory.done;
    return InkWell(
      onTap: () => context.push('/jira/issue/${ref.key}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(children: [
          JiraTypeIcon(ref.type),
          const SizedBox(width: 8),
          Text(
            ref.key,
            style: AppText.label.copyWith(color: c.textMuted, decoration: done ? TextDecoration.lineThrough : null),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(ref.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(color: c.text))),
          if (ref.status != null) ...[const SizedBox(width: 6), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: JiraStatusPill(ref.status!))],
          if (assignee != null) ...[const SizedBox(width: 6), JiraAvatar(assignee, size: 22)],
        ]),
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({required this.a, required this.onTap});
  final JiraAttachment a;
  final VoidCallback onTap;

  static String size(int b) => b >= 1 << 20 ? '${(b / (1 << 20)).toStringAsFixed(1)} MB' : '${(b / 1024).ceil()} KB';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = a.isImage
        ? Icons.image_outlined
        : a.mimeType.startsWith('video/')
            ? Icons.movie_outlined
            : a.mimeType == 'application/pdf'
                ? Icons.picture_as_pdf_outlined
                : Icons.description_outlined;
    return SizedBox(
      width: 150,
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Container(color: c.surface2, alignment: Alignment.center, child: Icon(icon, size: 34, color: c.textMuted))),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.filename, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: c.text)),
              Text('${size(a.size)} · ${jiraAgo(a.created)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Development extends StatelessWidget {
  const _Development({required this.dev, required this.onOpen});
  final JiraDevInfo dev;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Text('Development', style: AppText.headline.copyWith(color: c.text)),
        ),
        if (dev.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text('Chưa có nhánh, commit hay pull request', style: AppText.label.copyWith(color: c.textMuted)),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              [
                if (dev.pullRequests.isNotEmpty) '${dev.pullRequests.length} pull request',
                if (dev.branches.isNotEmpty) '${dev.branches.length} nhánh',
                if (dev.commits > 0) '${dev.commits} commit',
              ].join(' · '),
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
          ),
          for (final pr in dev.pullRequests)
            InkWell(
              onTap: () => onOpen(pr.url),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                child: Row(children: [
                  Icon(Icons.merge_type_rounded, size: 18, color: _prColor(context, pr.status)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('#${pr.id} ${pr.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: c.text)),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    switch (pr.status) {
                      JiraPrStatus.open => 'MỞ',
                      JiraPrStatus.merged => 'ĐÃ MERGE',
                      JiraPrStatus.declined => 'ĐÃ ĐÓNG',
                    },
                    style: AppText.caption.copyWith(color: _prColor(context, pr.status), fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
            ),
          for (final b in dev.branches)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(children: [
                Icon(Icons.call_split_rounded, size: 18, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(child: Text(b, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: c.text, fontFamily: 'monospace'))),
              ]),
            ),
          const SizedBox(height: 6),
        ],
      ]),
    );
  }

  static Color _prColor(BuildContext context, JiraPrStatus s) => switch (s) {
        JiraPrStatus.open => context.colors.primary,
        JiraPrStatus.merged => context.colors.success,
        JiraPrStatus.declined => context.colors.danger,
      };
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.onOpenLink});
  final JiraComment comment;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        JiraAvatar(comment.author, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: comment.author.displayName, style: AppText.label.copyWith(color: c.text, fontWeight: FontWeight.w600)),
              TextSpan(text: '  ${jiraAgo(comment.created)}', style: AppText.caption.copyWith(color: c.textMuted)),
            ])),
            const SizedBox(height: 2),
            AdfView(comment.body, onOpenLink: onOpenLink, emptyText: ''),
          ]),
        ),
      ]),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.change});
  final JiraChange change;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = change;
    final created = h.field == 'Tạo thẻ';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        JiraAvatar(h.author, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: h.author.displayName, style: AppText.label.copyWith(color: c.text, fontWeight: FontWeight.w600)),
              TextSpan(
                text: created ? ' đã tạo thẻ' : ' đã đổi ${h.field.toLowerCase()}',
                style: AppText.label.copyWith(color: c.text),
              ),
              TextSpan(text: '  ${jiraAgo(h.created)}', style: AppText.caption.copyWith(color: c.textMuted)),
            ])),
            if (!created) ...[
              const SizedBox(height: 4),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 4, children: [
                _ValueChip(h.from ?? 'Không có', muted: h.from == null, strike: true),
                Icon(Icons.arrow_forward_rounded, size: 16, color: c.textMuted),
                _ValueChip(h.to ?? 'Không có', muted: h.to == null),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _ValueChip extends StatelessWidget {
  const _ValueChip(this.text, {this.muted = false, this.strike = false});
  final String text;
  final bool muted;
  final bool strike;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(4)),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          color: muted ? c.textMuted : c.text,
          decoration: strike && !muted ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}

class _WorkTile extends StatelessWidget {
  const _WorkTile({required this.log});
  final JiraWorklog log;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        JiraAvatar(log.author, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: log.author.displayName, style: AppText.label.copyWith(color: c.text, fontWeight: FontWeight.w600)),
              TextSpan(text: ' đã ghi ', style: AppText.label.copyWith(color: c.text)),
              TextSpan(text: JiraIssueEdits.minutesText(log.minutes), style: AppText.label.copyWith(color: c.primary, fontWeight: FontWeight.w700)),
              TextSpan(text: '  ${jiraAgo(log.started)}', style: AppText.caption.copyWith(color: c.textMuted)),
            ])),
            if (log.comment != null) Text(log.comment!, style: AppText.body.copyWith(color: c.text)),
          ]),
        ),
      ]),
    );
  }
}

/// Comment box with @mentions: typing "@" (or focusing) offers people;
/// picking one inserts "@Tên", sent as a mention (notifies them in Jira).
class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.issue, required this.people});
  final JiraIssue issue;
  final List<JiraUser> people;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  var _sending = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The "@abc" being typed before the cursor (null: none).
  String? get _query {
    final sel = _text.selection;
    final before = _text.text.substring(0, sel.isValid ? sel.baseOffset : _text.text.length);
    return RegExp(r'(?:^|\s)@([^\s@]*)$').firstMatch(before)?.group(1);
  }

  void _mention(JiraUser u) {
    final sel = _text.selection;
    final pos = sel.isValid ? sel.baseOffset : _text.text.length;
    final before = _text.text.substring(0, pos);
    final after = _text.text.substring(pos);
    final q = _query;
    final head = q == null ? '$before${before.isEmpty || before.endsWith(' ') ? '' : ' '}' : before.substring(0, before.length - q.length - 1);
    final insert = '@${u.displayName} ';
    _text.value = TextEditingValue(text: '$head$insert$after', selection: TextSelection.collapsed(offset: head.length + insert.length));
    _focus.requestFocus();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(jiraBoardProvider.notifier).comment(widget.issue, adfFromText(body, mentions: widget.people));
      _text.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = ref.watch(jiraSessionProvider)?.user;
    final q = _query?.toLowerCase();
    final suggestions = [
      for (final u in widget.people)
        if (u != me && (q == null || u.displayName.toLowerCase().contains(q))) u,
    ];
    final show = _focus.hasFocus && (q != null || _text.text.isEmpty) && suggestions.isNotEmpty;
    return Material(
      color: c.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 8, 8 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (show)
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(bottom: 6), children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(Icons.alternate_email_rounded, size: 18, color: c.textMuted),
                  ),
                  for (final u in suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoicePill(
                        label: u.displayName,
                        avatar: JiraAvatar(u, size: 20),
                        selected: false,
                        onTap: () => _mention(u),
                      ),
                    ),
                ]),
              ),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(isDense: true, fillColor: c.bg, hintText: 'Viết bình luận… gõ @ để nhắc tên'),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: 'Gửi',
                onPressed: _sending || _text.text.trim().isEmpty ? null : _send,
                icon: const Icon(Icons.send_rounded, size: 20),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

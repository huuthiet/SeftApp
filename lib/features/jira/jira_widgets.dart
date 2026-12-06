import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import 'jira_models.dart';

/// Round avatar with initials (photos come with the real client).
/// Null user: dashed "unassigned" circle.
class JiraAvatar extends StatelessWidget {
  const JiraAvatar(this.user, {super.key, this.size = 26, this.selected = false});
  final JiraUser? user;
  final double size;

  /// Ring around it (people filter).
  final bool selected;

  static const _palette = [
    Color(0xFF6C5CE7),
    Color(0xFF00A3BF),
    Color(0xFFE17055),
    Color(0xFF00B894),
    Color(0xFFFD79A8),
    Color(0xFFFDA43C),
    Color(0xFF0984E3),
  ];

  static Color colorOf(JiraUser u) => _palette[u.accountId.codeUnits.fold<int>(0, (s, c) => s + c) % _palette.length];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final u = user;
    final circle = u == null
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface2, border: Border.all(color: c.border)),
            child: Icon(Icons.person_outline_rounded, size: size * 0.6, color: c.textMuted),
          )
        : Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: colorOf(u)),
            child: Text(
              u.initials,
              style: TextStyle(fontFamily: AppText.fontFamily, fontSize: size * 0.38, fontWeight: FontWeight.w700, color: Colors.white, height: 1),
            ),
          );
    return Semantics(
      label: u?.displayName ?? 'Chưa giao',
      child: selected
          ? Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.primary, width: 2)),
              child: circle,
            )
          : circle,
    );
  }
}

/// Issue type badge (Jira's colours).
class JiraTypeIcon extends StatelessWidget {
  const JiraTypeIcon(this.type, {super.key, this.size = 16});
  final JiraIssueType type;
  final double size;

  static (IconData, Color) look(JiraIssueType t) => switch (t) {
        JiraIssueType.task => (Icons.check_rounded, const Color(0xFF4BADE8)),
        JiraIssueType.bug => (Icons.circle, const Color(0xFFE5493A)),
        JiraIssueType.story => (Icons.bookmark_rounded, const Color(0xFF63BA3C)),
        JiraIssueType.subtask => (Icons.subdirectory_arrow_right_rounded, const Color(0xFF4BADE8)),
        JiraIssueType.epic => (Icons.bolt_rounded, const Color(0xFF904EE2)),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = look(type);
    return Tooltip(
      message: type.label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.22)),
        child: Icon(icon, size: type == JiraIssueType.bug ? size * 0.45 : size * 0.78, color: Colors.white),
      ),
    );
  }
}

class JiraPriorityIcon extends StatelessWidget {
  const JiraPriorityIcon(this.priority, {super.key, this.size = 18});
  final JiraPriority priority;
  final double size;

  static (IconData, Color) look(JiraPriority p) => switch (p) {
        JiraPriority.highest => (Icons.keyboard_double_arrow_up_rounded, const Color(0xFFE5493A)),
        JiraPriority.high => (Icons.keyboard_arrow_up_rounded, const Color(0xFFF07A3A)),
        JiraPriority.medium => (Icons.drag_handle_rounded, const Color(0xFFE2A400)),
        JiraPriority.low => (Icons.keyboard_arrow_down_rounded, const Color(0xFF2D8CFF)),
        JiraPriority.lowest => (Icons.keyboard_double_arrow_down_rounded, const Color(0xFF2D8CFF)),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = look(priority);
    return Tooltip(message: 'Ưu tiên: ${priority.label}', child: Icon(icon, size: size, color: color));
  }
}

/// Status colours by Jira's status group.
(Color, Color) jiraStatusColors(BuildContext context, JiraStatusCategory cat) {
  final c = context.colors;
  return switch (cat) {
    JiraStatusCategory.todo => (c.surface2, c.textMuted),
    JiraStatusCategory.inProgress => (c.primarySoft, c.primary),
    JiraStatusCategory.done => (c.successSoft, c.success),
  };
}

class JiraStatusPill extends StatelessWidget {
  const JiraStatusPill(this.status, {super.key, this.trailing});
  final JiraStatus status;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = jiraStatusColors(context, status.category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.sm - 2)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Text(
            status.name.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: fg, fontWeight: FontWeight.w700, letterSpacing: 0.3),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 2), Icon(trailing, size: 16, color: fg)],
      ]),
    );
  }
}

/// A card on the board: summary, labels, type, key, points, priority, assignee.
class JiraIssueCard extends StatelessWidget {
  const JiraIssueCard({super.key, required this.issue, this.onTap, this.onLongPress, this.now});
  final JiraIssue issue;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = issue.status.category == JiraStatusCategory.done;
    final today = now ?? DateTime.now();
    final overdue = !done && issue.due != null && issue.due!.isBefore(DateTime(today.year, today.month, today.day));
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(issue.summary, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(color: c.text, height: 1.35)),
            if (issue.labels.isNotEmpty || issue.due != null) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (issue.due != null)
                  _Chip(
                    icon: Icons.event_outlined,
                    text: '${issue.due!.day}/${issue.due!.month}',
                    fg: overdue ? c.danger : c.textMuted,
                    bg: overdue ? c.dangerSoft : c.surface2,
                  ),
                for (final l in issue.labels.take(2)) _Chip(text: l, fg: c.textMuted, bg: c.surface2),
              ]),
            ],
            const SizedBox(height: 10),
            Row(children: [
              JiraTypeIcon(issue.type),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  issue.key,
                  maxLines: 1,
                  style: AppText.caption.copyWith(
                    color: c.textMuted,
                    fontWeight: FontWeight.w600,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              const Spacer(),
              if (issue.storyPoints != null) ...[
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    issue.storyPoints! % 1 == 0 ? issue.storyPoints!.toInt().toString() : issue.storyPoints!.toString(),
                    textAlign: TextAlign.center,
                    style: AppText.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              JiraPriorityIcon(issue.priority),
              const SizedBox(width: 6),
              JiraAvatar(issue.assignee, size: 24),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.fg, required this.bg, this.icon});
  final String text;
  final Color fg;
  final Color bg;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.sm - 3)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 3)],
          Text(text, style: AppText.caption.copyWith(color: fg)),
        ]),
      );
}

/// "vừa xong", "5 phút trước", "3 giờ trước", "2 ngày trước", "12/11".
String jiraAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'vừa xong';
  if (d.inHours < 1) return '${d.inMinutes} phút trước';
  if (d.inDays < 1) return '${d.inHours} giờ trước';
  if (d.inDays < 7) return '${d.inDays} ngày trước';
  return '${t.day}/${t.month}';
}

/// "Dữ liệu mẫu" notice while the screens run on sample data (no real Jira
/// connected yet), so nobody mistakes it for their team's board.
class JiraSampleBanner extends StatelessWidget {
  const JiraSampleBanner({super.key, this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 8)});
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: c.warningSoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Row(children: [
        Icon(Icons.science_outlined, size: 18, color: c.warning),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Dữ liệu mẫu — chưa kết nối Jira thật. Thay đổi chỉ lưu tạm.',
            style: AppText.caption.copyWith(color: c.text),
          ),
        ),
      ]),
    );
  }
}

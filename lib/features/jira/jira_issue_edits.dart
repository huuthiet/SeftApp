import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../lock/app_lock.dart';
import 'jira_controller.dart';
import 'jira_models.dart';
import 'jira_repository.dart';
import 'jira_widgets.dart';

/// Editors for the issue's fields and its "add" buttons. Each change shows
/// a short "done" popup; field ids for the REST call are Jira Cloud's
/// defaults (custom field ids are looked up from /rest/api/3/field later).
abstract final class JiraIssueEdits {
  static String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String dateText(DateTime d) => '${d.day}/${d.month}/${d.year}';

  static Future<void> _apply(BuildContext context, WidgetRef ref, JiraIssue issue, JiraEdit e, String done) async {
    final fb = ActionFeedback.of(context);
    try {
      await ref.read(jiraBoardProvider.notifier).edit(issue, e);
      fb.done(done, detail: issue.key, icon: Icons.check_rounded);
    } catch (err) {
      fb.done('Không lưu được', detail: '$err', icon: Icons.error_outline_rounded);
    }
  }

  static Future<T?> _sheet<T>(BuildContext context, String title, Widget Function(BuildContext context) body) => showModalBottomSheet<T>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(title, style: AppText.title.copyWith(color: context.colors.text)),
              ),
              Flexible(child: body(context)),
            ]),
          ),
        ),
      );

  /// One choice from a list ("Bỏ trống" = null wrapped in a record).
  static Future<(T?,)?> _pick<T>(BuildContext context, String title, List<(T, String, Widget?)> options, T? current, {bool allowNone = true}) =>
      _sheet<(T?,)>(context, title, (context) {
        final c = context.colors;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
          for (final (v, label, leading) in options)
            ListTile(
              leading: leading,
              title: Text(label, style: AppText.bodyMedium.copyWith(color: c.text)),
              trailing: v == current ? Icon(Icons.check_rounded, color: c.primary) : null,
              onTap: () => Navigator.pop(context, (v,)),
            ),
          if (allowNone)
            ListTile(
              leading: Icon(Icons.block_rounded, color: c.textMuted),
              title: Text('Bỏ trống', style: AppText.bodyMedium.copyWith(color: c.textMuted)),
              trailing: current == null ? Icon(Icons.check_rounded, color: c.primary) : null,
              onTap: () => Navigator.pop(context, (null,)),
            ),
        ]);
      });

  // ----------------------------------------------------------------- fields

  static Future<void> labels(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final known = ref.read(jiraBoardProvider).value?.labels ?? const <String>[];
    final picked = await _sheet<List<String>>(context, 'Nhãn', (_) => _MultiPick(options: known, selected: issue.labels, allowNew: true));
    if (picked == null || !context.mounted || _same(picked, issue.labels)) return;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(field: 'Nhãn', apply: (i) => i.copyWith(labels: picked), apiField: 'labels', apiValue: picked, from: _join(issue.labels), to: _join(picked)),
      'Đã cập nhật nhãn',
    );
  }

  static Future<void> versions(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final known = ref.read(jiraBoardProvider).value?.versions ?? const <String>[];
    final picked = await _sheet<List<String>>(context, 'Phiên bản phát hành', (_) => _MultiPick(options: known, selected: issue.fixVersions));
    if (picked == null || !context.mounted || _same(picked, issue.fixVersions)) return;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(
        field: 'Phiên bản',
        apply: (i) => i.copyWith(fixVersions: picked),
        apiField: 'fixVersions',
        apiValue: [for (final v in picked) {'name': v}],
        from: _join(issue.fixVersions),
        to: _join(picked),
      ),
      'Đã cập nhật phiên bản',
    );
  }

  /// [start] true: "Ngày bắt đầu", else "Hạn".
  static Future<void> date(BuildContext context, WidgetRef ref, JiraIssue issue, {required bool start}) async {
    final current = start ? issue.start : issue.due;
    final label = start ? 'Ngày bắt đầu' : 'Hạn';
    final now = DateTime.now();
    final choice = await _pick<int>(context, label, [
      (0, 'Hôm nay', const Icon(Icons.today_outlined)),
      (1, 'Ngày mai', const Icon(Icons.event_outlined)),
      (7, 'Tuần sau', const Icon(Icons.date_range_outlined)),
      (-1, 'Chọn ngày…', const Icon(Icons.calendar_month_outlined)),
    ], current == null ? null : -2);
    if (choice == null || !context.mounted) return;
    DateTime? value;
    if (choice.$1 == null) {
      value = null;
    } else if (choice.$1! >= 0) {
      value = DateTime(now.year, now.month, now.day + choice.$1!);
    } else {
      value = await showDatePicker(
        context: context,
        initialDate: current ?? now,
        firstDate: DateTime(now.year - 2),
        lastDate: DateTime(now.year + 3),
      );
      if (value == null || !context.mounted) return;
    }
    if (value == current) return;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(
        field: label,
        apply: (i) => start ? i.copyWith(start: value) : i.copyWith(due: value),
        // Start date is a custom field (usually customfield_10015).
        apiField: start ? 'customfield_10015' : 'duedate',
        apiValue: value == null ? null : _iso(value),
        from: current == null ? null : dateText(current),
        to: value == null ? null : dateText(value),
      ),
      value == null ? 'Đã bỏ $label'.toLowerCase().replaceFirst('đã', 'Đã') : 'Đã đặt ${label.toLowerCase()} ${dateText(value)}',
    );
  }

  static Future<void> team(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final teams = ref.read(jiraBoardProvider).value?.teams ?? const <String>[];
    final r = await _pick<String>(context, 'Nhóm', [for (final t in teams) (t, t, const Icon(Icons.groups_outlined))], issue.team);
    if (r == null || r.$1 == issue.team || !context.mounted) return;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(field: 'Nhóm', apply: (i) => i.copyWith(team: r.$1), apiField: 'customfield_10001', apiValue: r.$1, from: issue.team, to: r.$1),
      r.$1 == null ? 'Đã bỏ nhóm' : 'Đã chuyển sang nhóm ${r.$1}',
    );
  }

  static Future<void> parent(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final epics = ref.read(jiraBoardProvider).value?.epics ?? const <JiraIssueRef>[];
    final r = await _pick<String>(
      context,
      'Thẻ cha (epic)',
      [for (final e in epics) (e.key, '${e.key} · ${e.summary}', JiraTypeIcon(e.type, size: 20))],
      issue.parent?.key,
    );
    if (r == null || r.$1 == issue.parent?.key || !context.mounted) return;
    final epic = epics.where((e) => e.key == r.$1).firstOrNull;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(
        field: 'Thẻ cha',
        apply: (i) => i.copyWith(parent: epic),
        apiField: 'parent',
        apiValue: epic == null ? null : {'key': epic.key},
        from: issue.parent?.key,
        to: epic?.key,
      ),
      epic == null ? 'Đã bỏ thẻ cha' : 'Đã gắn vào ${epic.key}',
    );
  }

  static Future<void> points(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final r = await _pick<double>(context, 'Story points', [for (final v in [1.0, 2.0, 3.0, 5.0, 8.0, 13.0]) (v, v.toInt().toString(), null)], issue.storyPoints);
    if (r == null || r.$1 == issue.storyPoints || !context.mounted) return;
    String? t(double? v) => v == null ? null : (v % 1 == 0 ? v.toInt().toString() : '$v');
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(
        field: 'Story points',
        apply: (i) => i.copyWith(storyPoints: r.$1),
        apiField: 'customfield_10016',
        apiValue: r.$1,
        from: t(issue.storyPoints),
        to: t(r.$1),
      ),
      r.$1 == null ? 'Đã bỏ story points' : 'Story points: ${t(r.$1)}',
    );
  }

  static Future<void> priority(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final r = await _pick<JiraPriority>(
      context,
      'Ưu tiên',
      [for (final p in JiraPriority.values) (p, p.label, JiraPriorityIcon(p, size: 22))],
      issue.priority,
      allowNone: false,
    );
    final v = r?.$1;
    if (v == null || v == issue.priority || !context.mounted) return;
    await _apply(
      context,
      ref,
      issue,
      JiraEdit(
        field: 'Ưu tiên',
        apply: (i) => i.copyWith(priority: v),
        apiField: 'priority',
        apiValue: {'name': v.apiName},
        from: issue.priority.label,
        to: v.label,
      ),
      'Ưu tiên: ${v.label}',
    );
  }

  // ----------------------------------------------------------------- add

  static Future<void> addSubtask(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final summary = await _sheet<String>(context, 'Thêm việc con · ${issue.key}', (_) => const _TextSheet(label: 'Tên việc con', action: 'Thêm'));
    if (summary == null || summary.trim().isEmpty || !context.mounted) return;
    final fb = ActionFeedback.of(context);
    final created = await ref.read(jiraBoardProvider.notifier).create(
          summary: summary.trim(),
          type: JiraIssueType.subtask,
          assignee: ref.read(jiraSessionProvider)?.user,
          parent: issue,
        );
    fb.done('Đã thêm ${created.key}', detail: created.summary);
  }

  /// Picks a file (photo, log, video…) and attaches it.
  static Future<void> addAttachment(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final fb = ActionFeedback.of(context);
    List<PlatformFile> files;
    try {
      files = await AppLock.runExternal(() => FilePicker.pickFiles(dialogTitle: 'Đính kèm vào ${issue.key}'));
    } catch (e) {
      fb.done('Không mở được trình chọn tệp', detail: '$e', icon: Icons.error_outline_rounded);
      return;
    }
    if (files.isEmpty) return;
    final board = ref.read(jiraBoardProvider.notifier);
    for (final f in files) {
      final size = await f.xFile.length();
      await board.addAttachment(issue, filename: f.name, size: size, mimeType: f.xFile.mimeType ?? _mime(f.name));
    }
    fb.done(files.length == 1 ? 'Đã đính kèm ${files.first.name}' : 'Đã đính kèm ${files.length} tệp', detail: issue.key, icon: Icons.attach_file_rounded);
  }

  static String _mime(String name) => switch (name.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'gif' => 'image/gif',
        'pdf' => 'application/pdf',
        'mp4' => 'video/mp4',
        'txt' || 'log' => 'text/plain',
        _ => 'application/octet-stream',
      };

  static Future<void> addLink(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final d = ref.read(jiraBoardProvider).value;
    if (d == null) return;
    final r = await _sheet<(JiraLinkType, JiraIssueRef)>(
      context,
      'Liên kết ${issue.key}',
      (_) => _LinkSheet(issue: issue, candidates: [for (final i in d.issues) if (i.key != issue.key) i.ref]),
    );
    if (r == null || !context.mounted) return;
    final fb = ActionFeedback.of(context);
    await ref.read(jiraBoardProvider.notifier).addLink(issue, r.$1, r.$2);
    fb.done('Đã liên kết', detail: '${issue.key} ${r.$1.label} ${r.$2.key}', icon: Icons.link_rounded);
  }

  static Future<void> logWork(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final r = await _sheet<(int, String?)>(context, 'Ghi giờ làm · ${issue.key}', (_) => const _WorkSheet());
    if (r == null || !context.mounted) return;
    final fb = ActionFeedback.of(context);
    await ref.read(jiraBoardProvider.notifier).logWork(issue, minutes: r.$1, started: DateTime.now().subtract(Duration(minutes: r.$1)), comment: r.$2);
    fb.done('Đã ghi ${minutesText(r.$1)}', detail: issue.key, icon: Icons.timer_outlined);
  }

  static Future<void> toggleWatch(BuildContext context, WidgetRef ref, JiraIssue issue) async {
    final fb = ActionFeedback.of(context);
    await ref.read(jiraBoardProvider.notifier).setWatching(issue, !issue.watching);
    fb.done(issue.watching ? 'Đã bỏ theo dõi' : 'Đang theo dõi ${issue.key}', icon: issue.watching ? Icons.visibility_off_outlined : Icons.visibility_outlined);
  }

  /// "1 giờ 30 phút", "45 phút".
  static String minutesText(int m) {
    final h = m ~/ 60, r = m % 60;
    if (h == 0) return '$r phút';
    return r == 0 ? '$h giờ' : '$h giờ $r phút';
  }

  static bool _same(List<String> a, List<String> b) => a.length == b.length && a.toSet().containsAll(b);
  static String? _join(List<String> l) => l.isEmpty ? null : l.join(', ');
}

/// Several choices + optional new value (labels).
class _MultiPick extends StatefulWidget {
  const _MultiPick({required this.options, required this.selected, this.allowNew = false});
  final List<String> options;
  final List<String> selected;
  final bool allowNew;

  @override
  State<_MultiPick> createState() => _MultiPickState();
}

class _MultiPickState extends State<_MultiPick> {
  late final _picked = [...widget.selected];
  late final _all = {...widget.options, ...widget.selected}.toList();
  final _new = TextEditingController();

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  void _add() {
    final v = _new.text.trim().replaceAll(RegExp(r'\s+'), '-');
    if (v.isEmpty) return;
    setState(() {
      if (!_all.contains(v)) _all.add(v);
      if (!_picked.contains(v)) _picked.add(v);
      _new.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in _all)
            ChoicePill(
              label: o,
              selected: _picked.contains(o),
              onTap: () => setState(() => _picked.contains(o) ? _picked.remove(o) : _picked.add(o)),
            ),
        ]),
        if (widget.allowNew) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _new,
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              fillColor: c.bg,
              labelText: 'Nhãn mới',
              suffixIcon: IconButton(tooltip: 'Thêm nhãn', icon: const Icon(Icons.add_rounded), onPressed: _add),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, _picked), child: const Text('Lưu')),
      ]),
    );
  }
}

class _TextSheet extends StatefulWidget {
  const _TextSheet({required this.label, required this.action});
  final String label;
  final String action;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _text,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSubmitted: (v) => Navigator.pop(context, v),
            decoration: InputDecoration(fillColor: context.colors.bg, labelText: widget.label),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _text.text.trim().isEmpty ? null : () => Navigator.pop(context, _text.text), child: Text(widget.action)),
        ]),
      );
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.issue, required this.candidates});
  final JiraIssue issue;
  final List<JiraIssueRef> candidates;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  var _type = JiraLinkType.relates;
  var _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final q = _q.trim().toLowerCase();
    final list = widget.candidates.where((r) => q.isEmpty || r.key.toLowerCase().contains(q) || r.summary.toLowerCase().contains(q)).toList();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in JiraLinkType.values) ChoicePill(label: t.label, selected: _type == t, onTap: () => setState(() => _type = t)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        child: TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(isDense: true, fillColor: c.bg, hintText: 'Tìm thẻ theo mã hoặc tiêu đề', prefixIcon: const Icon(Icons.search_rounded, size: 20)),
        ),
      ),
      Flexible(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
          for (final r in list.take(30))
            ListTile(
              dense: true,
              leading: JiraTypeIcon(r.type, size: 18),
              title: Text(r.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(color: c.text)),
              subtitle: Text('${widget.issue.key} ${_type.label} ${r.key}', style: AppText.caption.copyWith(color: c.textMuted)),
              onTap: () => Navigator.pop(context, (_type, r)),
            ),
        ]),
      ),
    ]);
  }
}

class _WorkSheet extends StatefulWidget {
  const _WorkSheet();

  @override
  State<_WorkSheet> createState() => _WorkSheetState();
}

class _WorkSheetState extends State<_WorkSheet> {
  var _minutes = 60;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in [15, 30, 60, 90, 120, 240, 480])
            ChoicePill(label: JiraIssueEdits.minutesText(m), selected: _minutes == m, onTap: () => setState(() => _minutes = m)),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _note, decoration: InputDecoration(fillColor: c.bg, labelText: 'Đã làm gì (không bắt buộc)')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_minutes, _note.text.trim().isEmpty ? null : _note.text.trim())),
          child: Text('Ghi ${JiraIssueEdits.minutesText(_minutes)}'),
        ),
      ]),
    );
  }
}

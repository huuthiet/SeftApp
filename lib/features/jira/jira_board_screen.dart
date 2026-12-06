import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import 'jira_actions.dart';
import 'jira_controller.dart';
import 'jira_login_screen.dart';
import 'jira_models.dart';
import 'jira_widgets.dart';

/// `/jira`: the sign-in screen until connected, then the board.
class JiraHomeScreen extends ConsumerWidget {
  const JiraHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(jiraSessionProvider) == null ? const JiraLoginScreen() : const JiraBoardScreen();
}

/// Board like Jira's: one column per workflow step, cards per issue.
///
/// Phone: a strip of column names (with counts) and one column per swipe;
/// long-press a card to move it. Wide screens: columns side by side, cards
/// can be dragged between them.
class JiraBoardScreen extends ConsumerStatefulWidget {
  const JiraBoardScreen({super.key});

  /// From this width the columns sit side by side.
  static const wideFrom = 720.0;

  @override
  ConsumerState<JiraBoardScreen> createState() => _JiraBoardScreenState();
}

class _JiraBoardScreenState extends ConsumerState<JiraBoardScreen> {
  final _pages = PageController(viewportFraction: 0.9);
  final _search = TextEditingController();
  var _column = 0;

  @override
  void dispose() {
    _pages.dispose();
    _search.dispose();
    super.dispose();
  }

  void _goToColumn(int i) {
    setState(() => _column = i);
    if (_pages.hasClients) _pages.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final board = ref.watch(jiraBoardProvider);
    final data = board.value;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: data == null ? const Text('Jira') : _ProjectTitle(data: data),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(jiraBoardProvider.notifier).refresh(),
          ),
          const _AccountMenu(),
        ],
      ),
      floatingActionButton: data == null
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => JiraActions.create(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tạo'),
            ),
      body: switch (board) {
        AsyncValue(:final value?) => _body(context, value),
        AsyncValue(:final error?) => EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Không tải được board',
            message: '$error',
            actionLabel: 'Thử lại',
            onAction: () => ref.invalidate(jiraBoardProvider),
            color: c.danger,
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _body(BuildContext context, JiraBoardData data) {
    final filter = ref.watch(jiraFilterProvider);
    final me = ref.watch(jiraSessionProvider)?.user;
    // Sub-tasks show inside their parent, not as cards.
    final visible = data.issues.where((i) => i.type != JiraIssueType.subtask && filter.matches(i, me)).toList();
    final byColumn = [
      for (final col in data.columns) [for (final i in visible) if (col.has(i.status)) i]..sort((a, b) => b.updated.compareTo(a.updated)),
    ];
    final column = _column.clamp(0, data.columns.length - 1);
    // Filtering left the shown column empty: jump to the first with matches.
    if (filter.active && byColumn[column].isEmpty) {
      final first = byColumn.indexWhere((l) => l.isNotEmpty);
      if (first >= 0) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _goToColumn(first) : null);
    }
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= JiraBoardScreen.wideFrom;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ref.watch(jiraRepositoryProvider).isSample) const JiraSampleBanner(),
        _FilterBar(data: data, search: _search),
        if (!wide)
          _ColumnStrip(
            columns: data.columns,
            counts: [for (final l in byColumn) l.length],
            selected: column,
            onTap: _goToColumn,
          ),
        Expanded(
          child: wide
              ? ListView.separated(
                  key: const PageStorageKey('jira-wide'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: data.columns.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) => SizedBox(
                    width: 290,
                    child: _BoardColumn(column: data.columns[i], issues: byColumn[i], draggable: true, filtered: filter.active),
                  ),
                )
              : PageView.builder(
                  controller: _pages,
                  padEnds: false,
                  itemCount: data.columns.length,
                  onPageChanged: (i) => setState(() => _column = i),
                  itemBuilder: (context, i) => Padding(
                    padding: EdgeInsets.fromLTRB(i == 0 ? 16 : 6, 4, 6, 0),
                    child: _BoardColumn(column: data.columns[i], issues: byColumn[i], filtered: filter.active),
                  ),
                ),
        ),
      ]);
    });
  }
}

/// "Coffee Shop ▾" over "CAF Sprint 6 · còn 5 ngày"; taps open pickers.
class _ProjectTitle extends ConsumerWidget {
  const _ProjectTitle({required this.data});
  final JiraBoardData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = data.sprint;
    String? left;
    if (s?.end != null) {
      final now = DateTime.now();
      final days = DateTime(s!.end!.year, s.end!.month, s.end!.day).difference(DateTime(now.year, now.month, now.day)).inDays;
      left = days > 0 ? 'còn $days ngày' : (days == 0 ? 'kết thúc hôm nay' : 'quá ${-days} ngày');
    }
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () => _pickProject(context, ref),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(data.project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.headline.copyWith(color: c.text))),
            Icon(Icons.expand_more_rounded, color: c.textMuted, size: 20),
          ]),
          Text(
            [s?.name ?? data.project.boardName, ?left].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
        ]),
      ),
    );
  }

  Future<void> _pickProject(BuildContext context, WidgetRef ref) async {
    final projects = await ref.read(jiraProjectsProvider.future);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final c = context.colors;
        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text('Dự án', style: AppText.title.copyWith(color: c.text)),
            ),
            for (final p in projects)
              ListTile(
                leading: IconBadge(icon: Icons.view_kanban_outlined, color: c.primary, background: c.primarySoft, size: 36),
                title: Text(p.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                subtitle: Text('${p.key} · ${p.boardName}', style: AppText.caption.copyWith(color: c.textMuted)),
                trailing: p.key == data.project.key ? Icon(Icons.check_rounded, color: c.primary) : null,
                onTap: () {
                  Navigator.pop(context);
                  ref.read(jiraFilterProvider.notifier).clear();
                  ref.read(jiraSelectionProvider.notifier).project(p.key);
                },
              ),
            if (data.sprints.length > 1) ...[
              const Divider(height: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('Sprint', style: AppText.title.copyWith(color: c.text)),
              ),
              for (final s in data.sprints)
                ListTile(
                  leading: Icon(s.state == JiraSprintState.active ? Icons.directions_run_rounded : Icons.schedule_rounded, color: c.textMuted),
                  title: Text(s.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                  subtitle: Text(
                    s.state == JiraSprintState.active ? 'Đang chạy${s.goal == null ? '' : ' · ${s.goal}'}' : 'Sắp tới',
                    style: AppText.caption.copyWith(color: c.textMuted),
                  ),
                  trailing: s.id == data.sprint?.id ? Icon(Icons.check_rounded, color: c.primary) : null,
                  onTap: () {
                    Navigator.pop(context);
                    ref.read(jiraSelectionProvider.notifier).sprint(s.id);
                  },
                ),
            ],
          ]),
        );
      },
    );
  }
}

/// Search, people avatars, "Của tôi", clear.
class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.data, required this.search});
  final JiraBoardData data;
  final TextEditingController search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final filter = ref.watch(jiraFilterProvider);
    final notifier = ref.read(jiraFilterProvider.notifier);
    final me = ref.watch(jiraSessionProvider)?.user;
    // People with issues on this board first.
    final people = [...data.people]..sort((a, b) => (a == me ? 0 : 1).compareTo(b == me ? 0 : 1));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: search,
          onChanged: notifier.query,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Tìm mã hoặc tiêu đề (vd: 495)',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: filter.query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xoá',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      search.clear();
                      notifier.query('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          // "Của tôi" and "Xoá lọc" first: always visible, people scroll.
          child: ListView(scrollDirection: Axis.horizontal, children: [
            ChoicePill(label: 'Của tôi', selected: filter.onlyMine, onTap: notifier.toggleMine),
            if (filter.active)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: TextButton.icon(
                  onPressed: () {
                    search.clear();
                    notifier.clear();
                  },
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: Text('Xoá lọc', style: AppText.label.copyWith(color: c.primary)),
                ),
              ),
            const SizedBox(width: 8),
            for (final u in people)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => notifier.togglePerson(u.accountId),
                  child: Tooltip(message: u.displayName, child: JiraAvatar(u, size: 28, selected: filter.people.contains(u.accountId))),
                ),
              ),
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => notifier.togglePerson(''),
              child: Tooltip(message: 'Chưa giao', child: JiraAvatar(null, size: 28, selected: filter.people.contains(''))),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Phone: column names with counts; the shown one highlighted and kept in
/// view.
class _ColumnStrip extends StatefulWidget {
  const _ColumnStrip({required this.columns, required this.counts, required this.selected, required this.onTap});
  final List<JiraColumn> columns;
  final List<int> counts;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  State<_ColumnStrip> createState() => _ColumnStripState();
}

class _ColumnStripState extends State<_ColumnStrip> {
  late List<GlobalKey> _keys = _make();

  List<GlobalKey> _make() => [for (final _ in widget.columns) GlobalKey()];

  @override
  void didUpdateWidget(_ColumnStrip old) {
    super.didUpdateWidget(old);
    if (old.columns.length != widget.columns.length) _keys = _make();
    if (old.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[widget.selected].currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        for (var i = 0; i < widget.columns.length; i++)
          Padding(
            key: _keys[i],
            padding: const EdgeInsets.only(right: 6),
            child: ChoicePill(
              label: '${widget.columns[i].name}  ${widget.counts[i]}',
              strong: true,
              selected: i == widget.selected,
              onTap: () => widget.onTap(i),
            ),
          ),
      ]),
    );
  }
}

class _BoardColumn extends ConsumerWidget {
  const _BoardColumn({required this.column, required this.issues, this.draggable = false, this.filtered = false});
  final JiraColumn column;
  final List<JiraIssue> issues;
  final bool draggable;
  final bool filtered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    Widget card(JiraIssue i) => JiraIssueCard(
          issue: i,
          onTap: () => context.push('/jira/issue/${i.key}'),
          onLongPress: draggable ? null : () => JiraActions.pickColumn(context, ref, i),
        );
    final list = issues.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
            child: Text(
              filtered ? 'Không có thẻ khớp bộ lọc' : 'Chưa có thẻ',
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(color: c.textMuted),
            ),
          )
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
            itemCount: issues.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final issue = issues[i];
              if (!draggable) return card(issue);
              return LongPressDraggable<JiraIssue>(
                data: issue,
                feedback: Material(
                  color: Colors.transparent,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: SizedBox(width: 270, child: card(issue)),
                ),
                childWhenDragging: Opacity(opacity: 0.35, child: card(issue)),
                child: card(issue),
              );
            },
          );
    final body = Container(
      decoration: BoxDecoration(color: c.surface2.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Row(children: [
            Flexible(
              child: Text(
                column.name.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w700, letterSpacing: 0.4),
              ),
            ),
            const SizedBox(width: 6),
            Text('${issues.length}', style: AppText.caption.copyWith(color: c.textMuted)),
            if (column.statuses.first.category == JiraStatusCategory.done) ...[
              const SizedBox(width: 4),
              Icon(Icons.check_rounded, size: 14, color: c.success),
            ],
          ]),
        ),
        Expanded(child: issues.isEmpty ? Align(alignment: Alignment.topCenter, child: list) : list),
      ]),
    );
    if (!draggable) return body;
    return DragTarget<JiraIssue>(
      onWillAcceptWithDetails: (d) => !column.has(d.data.status),
      onAcceptWithDetails: (d) => JiraActions.moveTo(context, ref, d.data, column),
      builder: (context, candidates, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: candidates.isEmpty ? Colors.transparent : c.primary, width: 2),
        ),
        child: body,
      ),
    );
  }
}

/// Account: who is signed in, sign out.
class _AccountMenu extends ConsumerWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(jiraSessionProvider);
    if (session == null) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: 'Tài khoản Jira',
      icon: Padding(padding: const EdgeInsets.all(2), child: JiraAvatar(session.user, size: 28)),
      onSelected: (v) async {
        if (v != 'out') return;
        final fb = ActionFeedback.of(context);
        if (await fb.confirm(
          title: 'Đăng xuất Jira?',
          message: 'SeftApp sẽ không xem được board cho tới khi đăng nhập lại.',
          confirmLabel: 'Đăng xuất',
          icon: Icons.logout_rounded,
        )) {
          ref.read(jiraSessionProvider.notifier).signOut();
          fb.done('Đã đăng xuất Jira');
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(session.user.displayName, style: AppText.bodyMedium.copyWith(color: context.colors.text)),
            Text(session.site, style: AppText.caption.copyWith(color: context.colors.textMuted)),
          ]),
        ),
        const PopupMenuItem<String>(value: 'out', child: Text('Đăng xuất')),
      ],
    );
  }
}

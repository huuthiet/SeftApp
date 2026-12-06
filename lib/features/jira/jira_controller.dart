import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'jira_mock.dart';
import 'jira_models.dart';
import 'jira_repository.dart';

/// Sample data for now; replaced by the REST client once sign-in is wired.
final jiraRepositoryProvider = Provider<JiraRepository>((ref) => MockJiraRepository());

/// The signed-in account (null: show the sign-in screen).
class JiraSessionNotifier extends Notifier<JiraSession?> {
  // Mock: already signed in so the board shows sample data.
  @override
  JiraSession? build() => MockJiraRepository.session;

  /// Real version: opens the Atlassian sign-in page in a browser tab
  /// (Custom Tab / ASWebAuthenticationSession) and waits for the callback.
  Future<void> signIn() async => state = MockJiraRepository.session;

  void signOut() => state = null;
}

final jiraSessionProvider = NotifierProvider<JiraSessionNotifier, JiraSession?>(JiraSessionNotifier.new);

/// Which project / sprint the board shows (null: first project, active sprint).
class JiraSelection {
  const JiraSelection({this.project, this.sprintId});
  final String? project;
  final int? sprintId;
}

class JiraSelectionNotifier extends Notifier<JiraSelection> {
  @override
  JiraSelection build() => const JiraSelection();

  void project(String key) => state = JiraSelection(project: key);
  void sprint(int id) => state = JiraSelection(project: state.project, sprintId: id);
}

final jiraSelectionProvider = NotifierProvider<JiraSelectionNotifier, JiraSelection>(JiraSelectionNotifier.new);

final jiraProjectsProvider = FutureProvider<List<JiraProject>>((ref) => ref.watch(jiraRepositoryProvider).projects());

/// The board: columns, sprint, issues. Changes update the screen at once and
/// are sent to Jira; a failure reloads the board.
class JiraBoardController extends AsyncNotifier<JiraBoardData> {
  JiraRepository get _repo => ref.read(jiraRepositoryProvider);

  @override
  Future<JiraBoardData> build() async {
    final sel = ref.watch(jiraSelectionProvider);
    final repo = ref.watch(jiraRepositoryProvider);
    final key = sel.project ?? (await repo.projects()).first.key;
    return repo.board(key, sprintId: sel.sprintId);
  }

  Future<void> refresh() async {
    final d = state.value;
    if (d == null) return ref.invalidateSelf();
    state = AsyncData(await _repo.board(d.project.key, sprintId: d.sprint?.id));
  }

  void _update(String key, JiraIssue Function(JiraIssue) change) {
    final d = state.value;
    if (d == null) return;
    state = AsyncData(d.withIssues([for (final i in d.issues) i.key == key ? change(i) : i]));
  }

  /// Shows [local] at once, sends [call], then reloads (history, ids from
  /// Jira). A failure reloads too and rethrows.
  Future<T> _send<T>(String? key, JiraIssue Function(JiraIssue)? local, Future<T> Function() call) async {
    if (key != null && local != null) _update(key, local);
    try {
      final r = await call();
      await refresh();
      return r;
    } catch (_) {
      await refresh();
      rethrow;
    }
  }

  /// Moves [issue] to [status] (a status of the target column).
  Future<void> transition(JiraIssue issue, JiraStatus status) async {
    if (issue.status == status) return;
    await _send(issue.key, (i) => i.copyWith(status: status, updated: DateTime.now()), () => _repo.transition(issue.key, status));
  }

  Future<void> assign(JiraIssue issue, JiraUser? user) =>
      _send(issue.key, (i) => i.copyWith(assignee: user, updated: DateTime.now()), () => _repo.assign(issue.key, user));

  /// Any field (labels, dates, team, versions, parent, points, priority…).
  Future<void> edit(JiraIssue issue, JiraEdit e) => _send(issue.key, e.apply, () => _repo.edit(issue.key, e));

  Future<void> comment(JiraIssue issue, AdfDoc body) => _send(null, null, () => _repo.addComment(issue.key, body));

  Future<void> setWatching(JiraIssue issue, bool watching) => _send(
        issue.key,
        (i) => i.copyWith(watching: watching, watchers: (i.watchers + (watching ? 1 : -1)).clamp(0, 999)),
        () => _repo.setWatching(issue.key, watching),
      );

  Future<void> logWork(JiraIssue issue, {required int minutes, required DateTime started, String? comment}) =>
      _send(null, null, () => _repo.logWork(issue.key, minutes: minutes, started: started, comment: comment));

  Future<void> addAttachment(JiraIssue issue, {required String filename, required int size, required String mimeType}) =>
      _send(null, null, () => _repo.addAttachment(issue.key, filename: filename, size: size, mimeType: mimeType));

  Future<void> addLink(JiraIssue issue, JiraLinkType type, JiraIssueRef target) => _send(null, null, () => _repo.addLink(issue.key, type, target));

  Future<JiraIssue> create({required String summary, required JiraIssueType type, JiraUser? assignee, JiraIssue? parent}) async {
    final d = await future;
    return _send(
      null,
      null,
      () => _repo.create(d.project.key, summary: summary, type: type, assignee: assignee, sprintId: d.sprint?.id, parentKey: parent?.key),
    );
  }
}

final jiraBoardProvider = AsyncNotifierProvider<JiraBoardController, JiraBoardData>(JiraBoardController.new);

/// Board filters (search, people, "của tôi").
class JiraFilter {
  const JiraFilter({this.query = '', this.people = const {}, this.onlyMine = false});
  final String query;

  /// Account ids; '' = unassigned.
  final Set<String> people;
  final bool onlyMine;

  bool get active => query.isNotEmpty || people.isNotEmpty || onlyMine;

  /// Same idea as Jira's board search: key, number ("495") or words of the
  /// summary; people filter is "any of".
  bool matches(JiraIssue i, JiraUser? me) {
    if (onlyMine && i.assignee != me) return false;
    if (people.isNotEmpty && !people.contains(i.assignee?.accountId ?? '')) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return i.key.toLowerCase().contains(q) || i.number == q || i.summary.toLowerCase().contains(q);
  }
}

class JiraFilterNotifier extends Notifier<JiraFilter> {
  @override
  JiraFilter build() => const JiraFilter();

  void query(String q) => state = JiraFilter(query: q, people: state.people, onlyMine: state.onlyMine);
  void togglePerson(String id) {
    final next = {...state.people};
    next.contains(id) ? next.remove(id) : next.add(id);
    state = JiraFilter(query: state.query, people: next, onlyMine: state.onlyMine);
  }

  void toggleMine() => state = JiraFilter(query: state.query, people: state.people, onlyMine: !state.onlyMine);
  void clear() => state = const JiraFilter();
}

final jiraFilterProvider = NotifierProvider<JiraFilterNotifier, JiraFilter>(JiraFilterNotifier.new);

/// One issue of the loaded board (for the detail screen).
final jiraIssueProvider = Provider.family<JiraIssue?, String>((ref, key) {
  final d = ref.watch(jiraBoardProvider).value;
  return d?.issues.where((i) => i.key == key).firstOrNull;
});

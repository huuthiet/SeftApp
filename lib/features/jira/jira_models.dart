/// Jira data as the screens need it. Shapes follow Jira Cloud's REST API
/// (`/rest/api/3`, `/rest/agile/1.0`) so the real client can fill them.
library;

import 'package:flutter/widgets.dart' show StringCharacters;

/// Atlassian Document Format: the JSON Jira uses for descriptions and
/// comments (`{"type": "doc", "version": 1, "content": [...]}`).
typedef AdfDoc = Map<String, Object?>;

/// Jira's three status groups (`statusCategory.key`: new / indeterminate / done).
enum JiraStatusCategory { todo, inProgress, done }

class JiraStatus {
  const JiraStatus(this.id, this.name, this.category);
  final String id;
  final String name;
  final JiraStatusCategory category;

  @override
  bool operator ==(Object other) => other is JiraStatus && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class JiraUser {
  const JiraUser(this.accountId, this.displayName);
  final String accountId;
  final String displayName;

  /// "Minh Khôi" → "MK".
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts[parts.length - 2].characters.first + parts.last.characters.first).toUpperCase();
  }

  @override
  bool operator ==(Object other) => other is JiraUser && other.accountId == accountId;
  @override
  int get hashCode => accountId.hashCode;
}

enum JiraIssueType {
  task('Task'),
  bug('Bug'),
  story('Story'),
  subtask('Sub-task'),
  epic('Epic');

  const JiraIssueType(this.label);
  final String label;
}

enum JiraPriority {
  highest('Highest', 'Rất cao'),
  high('High', 'Cao'),
  medium('Medium', 'Trung bình'),
  low('Low', 'Thấp'),
  lowest('Lowest', 'Rất thấp');

  const JiraPriority(this.apiName, this.label);
  final String apiName;
  final String label;
}

/// Short reference to another issue (parent, link target).
class JiraIssueRef {
  const JiraIssueRef({required this.key, required this.summary, required this.type, this.status});
  final String key;
  final String summary;
  final JiraIssueType type;
  final JiraStatus? status;
}

class JiraComment {
  const JiraComment({required this.id, required this.author, required this.body, required this.created});
  final String id;
  final JiraUser author;
  final AdfDoc body;
  final DateTime created;
}

class JiraAttachment {
  const JiraAttachment({required this.id, required this.filename, required this.size, required this.mimeType, required this.author, required this.created});
  final String id;
  final String filename;

  /// Bytes.
  final int size;
  final String mimeType;
  final JiraUser author;
  final DateTime created;

  bool get isImage => mimeType.startsWith('image/');
}

/// Link types as Jira names them (outward / inward wording).
enum JiraLinkType {
  relates('liên quan tới'),
  blocks('chặn'),
  blockedBy('bị chặn bởi'),
  duplicates('trùng với'),
  clones('nhân bản từ');

  const JiraLinkType(this.label);
  final String label;
}

class JiraIssueLink {
  const JiraIssueLink({required this.id, required this.type, required this.target});
  final String id;
  final JiraLinkType type;
  final JiraIssueRef target;
}

/// One changelog item ("Trạng thái: To Do → In Progress").
class JiraChange {
  const JiraChange({required this.author, required this.created, required this.field, this.from, this.to});
  final JiraUser author;
  final DateTime created;
  final String field;
  final String? from;
  final String? to;
}

class JiraWorklog {
  const JiraWorklog({required this.id, required this.author, required this.started, required this.minutes, this.comment});
  final String id;
  final JiraUser author;
  final DateTime started;
  final int minutes;
  final String? comment;
}

enum JiraPrStatus { open, merged, declined }

class JiraPullRequest {
  const JiraPullRequest({required this.id, required this.title, required this.status, required this.url, this.repo});
  final String id;
  final String title;
  final JiraPrStatus status;
  final String url;
  final String? repo;
}

/// "Development" panel: what GitHub / Bitbucket report for the issue.
class JiraDevInfo {
  const JiraDevInfo({this.pullRequests = const [], this.branches = const [], this.commits = 0});
  final List<JiraPullRequest> pullRequests;
  final List<String> branches;
  final int commits;

  bool get isEmpty => pullRequests.isEmpty && branches.isEmpty && commits == 0;
}

const Object _keep = Object();

class JiraIssue {
  const JiraIssue({
    required this.key,
    required this.summary,
    required this.type,
    required this.status,
    this.assignee,
    this.reporter,
    this.priority = JiraPriority.medium,
    this.labels = const [],
    this.description,
    this.parent,
    this.subtasks = const [],
    this.comments = const [],
    this.storyPoints,
    this.due,
    this.start,
    this.team,
    this.fixVersions = const [],
    this.watchers = 0,
    this.watching = false,
    this.attachments = const [],
    this.links = const [],
    this.history = const [],
    this.worklogs = const [],
    this.dev = const JiraDevInfo(),
    DateTime? created,
    required this.updated,
  }) : created = created ?? updated;

  /// "CAF-495".
  final String key;
  final String summary;
  final JiraIssueType type;
  final JiraStatus status;
  final JiraUser? assignee;
  final JiraUser? reporter;
  final JiraPriority priority;
  final List<String> labels;

  /// ADF; null = no description.
  final AdfDoc? description;

  /// Epic (or the issue a sub-task belongs to).
  final JiraIssueRef? parent;

  /// Keys of sub-tasks.
  final List<String> subtasks;
  final List<JiraComment> comments;
  final double? storyPoints;
  final DateTime? due;
  final DateTime? start;
  final String? team;
  final List<String> fixVersions;
  final int watchers;

  /// The signed-in user watches it.
  final bool watching;
  final List<JiraAttachment> attachments;
  final List<JiraIssueLink> links;

  /// Oldest first.
  final List<JiraChange> history;
  final List<JiraWorklog> worklogs;
  final JiraDevInfo dev;
  final DateTime created;
  final DateTime updated;

  /// "495" of "CAF-495", for search.
  String get number => key.split('-').last;

  int get loggedMinutes => worklogs.fold(0, (s, w) => s + w.minutes);

  JiraIssueRef get ref => JiraIssueRef(key: key, summary: summary, type: type, status: status);

  /// Nullable fields take [_keep] when not given, so `null` clears them.
  JiraIssue copyWith({
    String? summary,
    JiraStatus? status,
    Object? assignee = _keep,
    JiraPriority? priority,
    List<String>? labels,
    Object? description = _keep,
    Object? parent = _keep,
    List<String>? subtasks,
    List<JiraComment>? comments,
    Object? storyPoints = _keep,
    Object? due = _keep,
    Object? start = _keep,
    Object? team = _keep,
    List<String>? fixVersions,
    int? watchers,
    bool? watching,
    List<JiraAttachment>? attachments,
    List<JiraIssueLink>? links,
    List<JiraChange>? history,
    List<JiraWorklog>? worklogs,
    JiraDevInfo? dev,
    DateTime? updated,
  }) =>
      JiraIssue(
        key: key,
        summary: summary ?? this.summary,
        type: type,
        status: status ?? this.status,
        assignee: identical(assignee, _keep) ? this.assignee : assignee as JiraUser?,
        reporter: reporter,
        priority: priority ?? this.priority,
        labels: labels ?? this.labels,
        description: identical(description, _keep) ? this.description : description as AdfDoc?,
        parent: identical(parent, _keep) ? this.parent : parent as JiraIssueRef?,
        subtasks: subtasks ?? this.subtasks,
        comments: comments ?? this.comments,
        storyPoints: identical(storyPoints, _keep) ? this.storyPoints : storyPoints as double?,
        due: identical(due, _keep) ? this.due : due as DateTime?,
        start: identical(start, _keep) ? this.start : start as DateTime?,
        team: identical(team, _keep) ? this.team : team as String?,
        fixVersions: fixVersions ?? this.fixVersions,
        watchers: watchers ?? this.watchers,
        watching: watching ?? this.watching,
        attachments: attachments ?? this.attachments,
        links: links ?? this.links,
        history: history ?? this.history,
        worklogs: worklogs ?? this.worklogs,
        dev: dev ?? this.dev,
        created: created,
        updated: updated ?? this.updated,
      );
}

/// A board column: one or more statuses (`columnConfig.columns`).
class JiraColumn {
  const JiraColumn(this.name, this.statuses);
  final String name;
  final List<JiraStatus> statuses;

  bool has(JiraStatus s) => statuses.contains(s);
}

enum JiraSprintState { active, future, closed }

class JiraSprint {
  const JiraSprint({required this.id, required this.name, required this.state, this.start, this.end, this.goal});
  final int id;
  final String name;
  final JiraSprintState state;
  final DateTime? start;
  final DateTime? end;
  final String? goal;
}

class JiraProject {
  const JiraProject({required this.key, required this.name, required this.boardId, required this.boardName});
  final String key;
  final String name;
  final int boardId;
  final String boardName;
}

/// Everything one board screen shows.
class JiraBoardData {
  const JiraBoardData({
    required this.project,
    required this.columns,
    required this.sprints,
    required this.sprint,
    required this.issues,
    required this.people,
    this.epics = const [],
    this.labels = const [],
    this.teams = const [],
    this.versions = const [],
  });
  final JiraProject project;
  final List<JiraColumn> columns;

  /// Active + future sprints.
  final List<JiraSprint> sprints;

  /// The sprint shown (null: no sprint / kanban).
  final JiraSprint? sprint;
  final List<JiraIssue> issues;

  /// People who can be assigned (the avatar filter).
  final List<JiraUser> people;

  /// Choices for the issue fields.
  final List<JiraIssueRef> epics;
  final List<String> labels;
  final List<String> teams;
  final List<String> versions;

  JiraBoardData withIssues(List<JiraIssue> issues) => JiraBoardData(
        project: project,
        columns: columns,
        sprints: sprints,
        sprint: sprint,
        issues: issues,
        people: people,
        epics: epics,
        labels: labels,
        teams: teams,
        versions: versions,
      );
}

/// The signed-in Atlassian account and its Jira site.
class JiraSession {
  const JiraSession({required this.user, required this.site});
  final JiraUser user;

  /// "tencongty.atlassian.net".
  final String site;
}

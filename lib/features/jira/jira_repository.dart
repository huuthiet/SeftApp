import 'jira_models.dart';

/// One field change: how it shows locally, in the history, and what the
/// REST client sends (`PUT /rest/api/3/issue/{key}` with `{"fields": {apiField: apiValue}}`).
class JiraEdit {
  const JiraEdit({required this.field, required this.apply, required this.apiField, this.apiValue, this.from, this.to});

  /// Name in the history ("Nhãn", "Hạn"…).
  final String field;
  final JiraIssue Function(JiraIssue) apply;
  final String apiField;
  final Object? apiValue;
  final String? from;
  final String? to;
}

/// What the Jira screens need from Jira. [MockJiraRepository] fills it with
/// sample data for now; a REST client (OAuth "Sign in with Atlassian") will
/// implement the same calls:
///
/// | Call          | Jira Cloud endpoint                                             |
/// |---------------|-----------------------------------------------------------------|
/// | projects      | GET /rest/api/3/project/search + /rest/agile/1.0/board          |
/// | board         | GET /rest/agile/1.0/board/{id}/configuration, /sprint, /sprint/{id}/issue (fields + `expand=changelog`) |
/// | transition    | POST /rest/api/3/issue/{key}/transitions                        |
/// | assign        | PUT /rest/api/3/issue/{key}/assignee                            |
/// | edit          | PUT /rest/api/3/issue/{key}                                     |
/// | addComment    | POST /rest/api/3/issue/{key}/comment (ADF body)                 |
/// | create        | POST /rest/api/3/issue                                          |
/// | addAttachment | POST /rest/api/3/issue/{key}/attachments                        |
/// | addLink       | POST /rest/api/3/issueLink                                      |
/// | setWatching   | POST / DELETE /rest/api/3/issue/{key}/watchers                  |
/// | logWork       | POST /rest/api/3/issue/{key}/worklog                            |
/// | (development) | GET /rest/dev-status/latest/issue/detail — internal API, may be unavailable with OAuth |
abstract class JiraRepository {
  /// Sample data (not connected to a real Jira): screens show a notice.
  bool get isSample => false;

  Future<List<JiraProject>> projects();

  /// [sprintId] null: the active sprint (or the board without sprints).
  Future<JiraBoardData> board(String projectKey, {int? sprintId});

  Future<void> transition(String key, JiraStatus to);
  Future<void> assign(String key, JiraUser? user);
  Future<void> edit(String key, JiraEdit edit);
  Future<JiraComment> addComment(String key, AdfDoc body);
  Future<JiraIssue> create(String projectKey, {required String summary, required JiraIssueType type, JiraUser? assignee, int? sprintId, String? parentKey});
  Future<JiraAttachment> addAttachment(String key, {required String filename, required int size, required String mimeType});
  Future<JiraIssueLink> addLink(String key, JiraLinkType type, JiraIssueRef target);
  Future<void> setWatching(String key, bool watching);
  Future<JiraWorklog> logWork(String key, {required int minutes, required DateTime started, String? comment});
}

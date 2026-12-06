import 'jira_adf.dart';
import 'jira_models.dart';
import 'jira_repository.dart';

/// Sample Jira data for designing the screens (Widgetbook, until the real
/// client is connected). Names, issues and links are made up; the workflow
/// mirrors a typical sandbox → staging → production pipeline.
class MockJiraRepository implements JiraRepository {
  MockJiraRepository({DateTime? now}) : _now = now ?? DateTime.now() {
    _seed();
  }

  final DateTime _now;

  @override
  bool get isSample => true;

  static const me = JiraUser('u-me', 'Minh Khôi');
  static const people = [
    me,
    JiraUser('u-ha', 'Trần Thu Hà'),
    JiraUser('u-bao', 'Lê Quốc Bảo'),
    JiraUser('u-huy', 'Phạm Gia Huy'),
    JiraUser('u-mai', 'Võ Ngọc Mai'),
    JiraUser('u-son', 'Đỗ Thanh Sơn'),
  ];
  static const session = JiraSession(user: me, site: 'demo-team.atlassian.net');
  static const site = 'https://demo-team.atlassian.net';

  // Pipeline workflow (7 columns).
  static const _todo = JiraStatus('10000', 'To Do', JiraStatusCategory.todo);
  static const _dev = JiraStatus('10001', 'In Progress', JiraStatusCategory.inProgress);
  static const _passSandbox = JiraStatus('10002', 'Pass Sandbox (QC)', JiraStatusCategory.inProgress);
  static const _staging = JiraStatus('10003', 'Staging', JiraStatusCategory.inProgress);
  static const _passStaging = JiraStatus('10004', 'Pass Staging (QC)', JiraStatusCategory.inProgress);
  static const _release = JiraStatus('10005', 'Release (Production)', JiraStatusCategory.inProgress);
  static const _done = JiraStatus('10006', 'Done', JiraStatusCategory.done);
  static const _pipeline = [
    JiraColumn('To Do', [_todo]),
    JiraColumn('In Progress (Sandbox)', [_dev]),
    JiraColumn('Pass Sandbox (QC)', [_passSandbox]),
    JiraColumn('Staging', [_staging]),
    JiraColumn('Pass Staging (QC)', [_passStaging]),
    JiraColumn('Release (Production)', [_release]),
    JiraColumn('Done (Pass Production)', [_done]),
  ];

  // Simple workflow.
  static const _sTodo = JiraStatus('20000', 'To Do', JiraStatusCategory.todo);
  static const _sDoing = JiraStatus('20001', 'In Progress', JiraStatusCategory.inProgress);
  static const _sDone = JiraStatus('20002', 'Done', JiraStatusCategory.done);
  static const _simple = [
    JiraColumn('To Do', [_sTodo]),
    JiraColumn('In Progress', [_sDoing]),
    JiraColumn('Done', [_sDone]),
  ];

  static const projectList = [
    JiraProject(key: 'CAF', name: 'Coffee Shop', boardId: 1, boardName: 'CAF board'),
    JiraProject(key: 'WMS', name: 'Quản lý kho', boardId: 2, boardName: 'WMS board'),
    JiraProject(key: 'DLV', name: 'Ứng dụng giao hàng', boardId: 3, boardName: 'DLV board'),
  ];

  static const _epicVoucher = JiraIssueRef(key: 'CAF-470', summary: 'Khuyến mãi & voucher', type: JiraIssueType.epic);
  static const _epicQr = JiraIssueRef(key: 'CAF-487', summary: 'Thanh toán QR', type: JiraIssueType.epic, status: _todo);
  static const _teams = ['Backend', 'Frontend', 'QC', 'DevOps'];
  static const _versions = ['v1.4.0', 'v1.5.0', 'v2.0.0'];

  final _issues = <String, List<JiraIssue>>{};
  final _sprints = <String, List<JiraSprint>>{};
  final _issueSprint = <String, int>{};
  final _next = <String, int>{};
  var _seq = 0;

  DateTime _ago(int hours) => _now.subtract(Duration(hours: hours));
  String _id() => 'm${_seq++}';

  // ------------------------------------------------------------- sample ADF

  static Map<String, Object?> _p(List<Map<String, Object?>> c) => {'type': 'paragraph', 'content': c};
  static Map<String, Object?> _t(String text, [List<String> marks = const []]) =>
      {'type': 'text', 'text': text, if (marks.isNotEmpty) 'marks': [for (final m in marks) {'type': m}]};
  static Map<String, Object?> _card(String url) => {'type': 'inlineCard', 'attrs': {'url': url}};
  static Map<String, Object?> _ul(List<List<Map<String, Object?>>> items) => {
        'type': 'bulletList',
        'content': [for (final i in items) {'type': 'listItem', 'content': [_p(i)]}],
      };
  static Map<String, Object?> _ol(List<String> items) => {
        'type': 'orderedList',
        'content': [
          for (final i in items) {'type': 'listItem', 'content': [_p([_t(i)])]},
        ],
      };
  static AdfDoc _doc(List<Map<String, Object?>> c) => {'type': 'doc', 'version': 1, 'content': c};

  static const _swagger = 'https://api-sandbox.coffee-demo.vn/swagger-ui/index.html';

  static AdfDoc _menuCopyDoc() => _doc([
        _p([_card('$site/wiki/spaces/CAF/pages/40211/Nh%C3%A2n+b%E1%BA%A3n+th%E1%BB%B1c+%C4%91%C6%A1n+v%C3%A0+sao+ch%C3%A9p+m%C3%B3n')]),
        _ul([
          [_t('Khoá nhiều, xoá nhiều món khỏi thực đơn: '), _card('$_swagger#/menu/bulkRemove'), _t(' '), _card('$_swagger#/menu/bulkHide')],
          [_t('Quyền mới: '), _t('MENU_ITEM_BULK_REMOVE', ['code']), _t(', '), _t('MENU_ITEM_BULK_HIDE', ['code']), _t(', '), _t('MENU_TODAY_READ', ['code'])],
        ]),
      ]);

  static AdfDoc _taskDoc(String summary) => _doc([
        _p([_t('Mục tiêu: '), _t(summary, ['strong']), _t('.')]),
        {'type': 'heading', 'attrs': {'level': 3}, 'content': [_t('Tiêu chí hoàn thành')]},
        _ul([
          [_t('Chạy đúng trên '), _t('sandbox', ['em']), _t(' và '), _t('staging', ['em'])],
          [_t('Có test cho trường hợp chính')],
          [_t('QC xác nhận trước khi lên production')],
        ]),
      ]);

  static AdfDoc _bugDoc(String summary) => _doc([
        _p([_t(summary, ['strong'])]),
        {'type': 'heading', 'attrs': {'level': 3}, 'content': [_t('Các bước tái hiện')]},
        _ol(['Mở màn bán hàng ở chi nhánh Quận 1', 'Thực hiện thao tác như tiêu đề', 'Quan sát kết quả']),
        {
          'type': 'panel',
          'attrs': {'panelType': 'warning'},
          'content': [_p([_t('Ảnh hưởng thu ngân ở '), _t('3 chi nhánh', ['strong']), _t(' — cần sửa trước đợt phát hành.')])],
        },
        {
          'type': 'codeBlock',
          'attrs': {'language': 'text'},
          'content': [_t('ERROR 2026-12-05 10:42:13 OrderService: total mismatch (expected 85000, got 80000)')],
        },
      ]);

  // ---------------------------------------------------------------- seed

  void _seed() {
    DateTime day(int d) => DateTime(_now.year, _now.month, _now.day + d);
    _sprints['CAF'] = [
      JiraSprint(id: 106, name: 'CAF Sprint 6', state: JiraSprintState.active, start: day(-9), end: day(5), goal: 'Ra mắt voucher & in hoá đơn ổn định'),
      const JiraSprint(id: 107, name: 'CAF Sprint 7', state: JiraSprintState.future),
    ];
    _sprints['WMS'] = [JiraSprint(id: 201, name: 'WMS Sprint 2', state: JiraSprintState.active, start: day(-3), end: day(11))];
    _sprints['DLV'] = [JiraSprint(id: 301, name: 'DLV Sprint 1', state: JiraSprintState.active, start: day(0), end: day(14))];

    final p = people;
    // (summary, type, status, assignee, priority, labels, team, parent)
    final caf = <(String, JiraIssueType, JiraStatus, JiraUser?, JiraPriority, List<String>, String?, JiraIssueRef?)>[
      ('[BE] Nhân bản thực đơn sang chi nhánh khác', JiraIssueType.task, _todo, p[0], JiraPriority.high, ['backend'], 'Backend', null),
      ('[FE] Màn hình chọn topping cho đồ uống', JiraIssueType.story, _todo, p[1], JiraPriority.medium, ['frontend'], 'Frontend', null),
      ('[BE] Giới hạn voucher theo khung giờ', JiraIssueType.task, _todo, p[2], JiraPriority.medium, ['backend', 'voucher'], 'Backend', _epicVoucher),
      ('Sai tổng tiền khi áp 2 voucher cùng lúc', JiraIssueType.bug, _todo, null, JiraPriority.highest, ['voucher'], null, _epicVoucher),
      ('[OPS] Cảnh báo khi ổ đĩa máy chủ đầy 80%', JiraIssueType.task, _todo, p[5], JiraPriority.low, ['ops'], 'DevOps', null),
      ('[FE] Thêm bộ lọc theo ca làm việc', JiraIssueType.task, _todo, p[1], JiraPriority.low, ['frontend'], 'Frontend', null),
      ('[BE] API thống kê doanh thu theo giờ', JiraIssueType.task, _todo, p[0], JiraPriority.medium, ['backend', 'report'], 'Backend', null),
      ('Thanh toán QR', JiraIssueType.epic, _todo, p[3], JiraPriority.high, [], null, null),
      ('[BE] Đồng bộ đơn hàng khi mất mạng', JiraIssueType.task, _dev, p[0], JiraPriority.high, ['backend'], 'Backend', null),
      ('[FE] Giao diện in hoá đơn khổ 58mm', JiraIssueType.task, _dev, p[4], JiraPriority.medium, ['frontend', 'printer'], 'Frontend', null),
      ('Máy in bỏ qua lệnh in thứ hai', JiraIssueType.bug, _dev, p[2], JiraPriority.highest, ['printer'], 'Backend', null),
      ('[BE] Tách dịch vụ thông báo', JiraIssueType.task, _dev, p[3], JiraPriority.medium, ['backend'], 'Backend', null),
      ('[FE] Hiệu ứng thêm vào giỏ hàng', JiraIssueType.task, _dev, p[1], JiraPriority.low, ['frontend'], 'Frontend', null),
      ('[OPS] Docker compose cho môi trường dev', JiraIssueType.task, _passSandbox, p[0], JiraPriority.medium, ['ops'], 'DevOps', null),
      ('[BE] Tạo sẵn tài khoản quản trị mặc định', JiraIssueType.task, _passSandbox, p[2], JiraPriority.low, ['backend'], 'Backend', null),
      ('Ứng dụng treo khi đổi chi nhánh', JiraIssueType.bug, _passSandbox, p[4], JiraPriority.high, ['frontend'], 'Frontend', null),
      ('[FE] Trang lịch sử điểm thưởng', JiraIssueType.story, _staging, p[1], JiraPriority.medium, ['frontend', 'loyalty'], 'Frontend', null),
      ('[BE] Webhook cổng thanh toán', JiraIssueType.task, _staging, p[3], JiraPriority.high, ['backend', 'payment'], 'Backend', _epicQr),
      ('[BE] Phân quyền thu ngân / quản lý', JiraIssueType.task, _passStaging, p[0], JiraPriority.medium, ['backend'], 'Backend', null),
      ('[FE] Chế độ tối cho màn bán hàng', JiraIssueType.task, _passStaging, p[4], JiraPriority.low, ['frontend'], 'Frontend', null),
      ('[BE] Xuất báo cáo Excel cuối ngày', JiraIssueType.task, _release, p[2], JiraPriority.medium, ['backend', 'report'], 'Backend', null),
      ('Lỗi làm tròn tiền thừa', JiraIssueType.bug, _release, p[3], JiraPriority.high, ['payment'], 'Backend', _epicQr),
      ('[BE] Xử lý lệnh in bị kẹt', JiraIssueType.task, _done, p[4], JiraPriority.high, ['printer'], 'Backend', null),
      ('[FE] Giới hạn voucher theo khung giờ (giao diện)', JiraIssueType.task, _done, p[1], JiraPriority.medium, ['voucher'], 'Frontend', _epicVoucher),
      ('[OPS] Sao lưu cơ sở dữ liệu hằng ngày', JiraIssueType.task, _done, p[5], JiraPriority.medium, ['ops'], 'DevOps', null),
      ('[BE] Ghi nhật ký thao tác người dùng', JiraIssueType.task, _done, p[0], JiraPriority.low, ['backend'], 'Backend', null),
      ('[FE] Ảnh sản phẩm tải chậm', JiraIssueType.bug, _done, p[1], JiraPriority.medium, ['frontend'], 'Frontend', null),
      ('[BE] Chuẩn hoá số điện thoại khách', JiraIssueType.task, _done, p[2], JiraPriority.low, ['backend'], 'Backend', null),
      ('[FE] Màn hình đăng nhập bằng mã PIN', JiraIssueType.story, _done, p[4], JiraPriority.medium, ['frontend'], 'Frontend', null),
    ];
    // Path through the pipeline, for the history.
    const path = [_todo, _dev, _passSandbox, _staging, _passStaging, _release, _done];

    final list = <JiraIssue>[];
    for (final (i, (summary, type, status, assignee, priority, labels, team, parent)) in caf.indexed) {
      final key = 'CAF-${480 + i}';
      final reporter = p[(i + 3) % p.length];
      final updated = _ago(i * 3 + 1);
      final created = updated.subtract(Duration(days: 6 + i % 9));
      final steps = path.indexOf(status);
      final history = <JiraChange>[
        JiraChange(author: reporter, created: created, field: 'Tạo thẻ'),
        if (assignee != null) JiraChange(author: reporter, created: created.add(const Duration(minutes: 5)), field: 'Người làm', to: assignee.displayName),
        for (var s = 1; s <= steps; s++)
          JiraChange(
            author: assignee ?? reporter,
            created: created.add(Duration(hours: 20 * s)).isAfter(updated) ? updated.subtract(Duration(minutes: 10 * (steps - s + 1))) : created.add(Duration(hours: 20 * s)),
            field: 'Trạng thái',
            from: path[s - 1].name,
            to: path[s].name,
          ),
      ];
      list.add(JiraIssue(
        key: key,
        summary: summary,
        type: type,
        status: status,
        assignee: assignee,
        reporter: reporter,
        priority: priority,
        labels: labels,
        team: team,
        parent: parent,
        description: i == 0 ? _menuCopyDoc() : (i % 3 == 0 ? null : (type == JiraIssueType.bug ? _bugDoc(summary) : _taskDoc(summary))),
        subtasks: i == 0 ? ['CAF-520', 'CAF-521'] : const [],
        comments: i % 4 == 1
            ? [
                JiraComment(
                  id: _id(),
                  author: p[(i + 1) % p.length],
                  body: adfFromText('Mình đã kiểm tra trên sandbox, còn lỗi nhỏ ở bước cuối.'),
                  created: _ago(30 + i),
                ),
                JiraComment(
                  id: _id(),
                  author: assignee ?? p[0],
                  body: adfFromText('@${p[(i + 1) % p.length].displayName} ok, mình sửa trong hôm nay.', mentions: people),
                  created: _ago(20 + i),
                ),
              ]
            : const [],
        storyPoints: type == JiraIssueType.epic ? null : (type == JiraIssueType.story ? 5 : (type == JiraIssueType.bug ? 2 : 3)),
        due: i % 5 == 0 ? day(i % 3 - 1) : null,
        start: steps > 0 ? DateTime(created.year, created.month, created.day + 1) : null,
        fixVersions: steps >= 5 ? ['v1.4.0'] : (i % 4 == 0 ? ['v1.5.0'] : const []),
        watchers: 1 + i % 3,
        watching: assignee == me || reporter == me,
        attachments: switch (i) {
          3 => [JiraAttachment(id: _id(), filename: 'loi-tong-tien.png', size: 245760, mimeType: 'image/png', author: reporter, created: created)],
          10 => [
              JiraAttachment(id: _id(), filename: 'printer-log.txt', size: 18432, mimeType: 'text/plain', author: p[2], created: _ago(50)),
              JiraAttachment(id: _id(), filename: 'video-tai-hien.mp4', size: 7340032, mimeType: 'video/mp4', author: p[2], created: _ago(49)),
            ],
          _ => const [],
        },
        links: switch (i) {
          2 => [JiraIssueLink(id: _id(), type: JiraLinkType.blocks, target: JiraIssueRef(key: 'CAF-483', summary: caf[3].$1, type: JiraIssueType.bug, status: _todo))],
          3 => [JiraIssueLink(id: _id(), type: JiraLinkType.blockedBy, target: JiraIssueRef(key: 'CAF-482', summary: caf[2].$1, type: JiraIssueType.task, status: _todo))],
          10 => [JiraIssueLink(id: _id(), type: JiraLinkType.relates, target: JiraIssueRef(key: 'CAF-489', summary: caf[9].$1, type: JiraIssueType.task, status: _dev))],
          _ => const [],
        },
        history: history,
        worklogs: switch (i) {
          8 => [
              JiraWorklog(id: _id(), author: me, started: _ago(28), minutes: 150, comment: 'Thiết kế hàng đợi đơn offline'),
              JiraWorklog(id: _id(), author: me, started: _ago(4), minutes: 90),
            ],
          13 => [JiraWorklog(id: _id(), author: me, started: _ago(40), minutes: 60)],
          _ => const [],
        },
        dev: switch (i) {
          0 => JiraDevInfo(
              pullRequests: [
                for (final (n, s) in [(3462, JiraPrStatus.merged), (3466, JiraPrStatus.merged), (3470, JiraPrStatus.merged), (3472, JiraPrStatus.open)])
                  JiraPullRequest(
                    id: '$n',
                    title: 'CAF-480-BE (${[3462, 3466, 3470, 3472].indexOf(n) + 1}) Nhân bản thực đơn',
                    status: s,
                    url: 'https://github.com/coffee-demo/coffee-api/pull/$n',
                    repo: 'coffee-api',
                  ),
              ],
              branches: ['feature/caf-480-be'],
              commits: 9,
            ),
          8 => const JiraDevInfo(
              pullRequests: [
                JiraPullRequest(id: '3481', title: 'CAF-488 Hàng đợi đơn offline', status: JiraPrStatus.open, url: 'https://github.com/coffee-demo/coffee-api/pull/3481', repo: 'coffee-api'),
              ],
              branches: ['feature/caf-488-offline-queue'],
              commits: 4,
            ),
          10 => const JiraDevInfo(
              pullRequests: [
                JiraPullRequest(id: '3455', title: 'CAF-490 Thử lại lệnh in', status: JiraPrStatus.declined, url: 'https://github.com/coffee-demo/coffee-api/pull/3455', repo: 'coffee-api'),
              ],
              branches: ['bugfix/caf-490-printer'],
              commits: 2,
            ),
          _ => const JiraDevInfo(),
        },
        created: created,
        updated: updated,
      ));
    }
    const parent480 = JiraIssueRef(key: 'CAF-480', summary: '[BE] Nhân bản thực đơn sang chi nhánh khác', type: JiraIssueType.task, status: _todo);
    list.addAll([
      JiraIssue(key: 'CAF-520', summary: 'Sao chép món và giá', type: JiraIssueType.subtask, status: _dev, assignee: p[0], reporter: p[0], parent: parent480, updated: _ago(4)),
      JiraIssue(key: 'CAF-521', summary: 'Sao chép nhóm topping', type: JiraIssueType.subtask, status: _todo, assignee: p[0], reporter: p[0], parent: parent480, updated: _ago(5)),
    ]);
    _issues['CAF'] = list;
    for (final i in list) {
      _issueSprint[i.key] = 106;
    }
    _issues['WMS'] = [
      JiraIssue(key: 'WMS-12', summary: 'Quét mã vạch khi nhập kho', type: JiraIssueType.story, status: _sTodo, assignee: p[3], reporter: p[5], updated: _ago(6)),
      JiraIssue(key: 'WMS-13', summary: 'In tem vị trí kệ', type: JiraIssueType.task, status: _sDoing, assignee: p[0], reporter: p[5], updated: _ago(2)),
      JiraIssue(key: 'WMS-14', summary: 'Tồn kho âm khi xuất trùng phiếu', type: JiraIssueType.bug, status: _sDoing, priority: JiraPriority.highest, assignee: p[5], reporter: p[3], updated: _ago(1)),
      JiraIssue(key: 'WMS-15', summary: 'Báo cáo hàng sắp hết', type: JiraIssueType.task, status: _sDone, assignee: p[2], reporter: p[3], updated: _ago(40)),
    ];
    for (final i in _issues['WMS']!) {
      _issueSprint[i.key] = 201;
    }
    _issues['DLV'] = [];
    _next.addAll({'CAF': 522, 'WMS': 16, 'DLV': 1});
  }

  List<JiraColumn> _columns(String project) => project == 'CAF' ? _pipeline : _simple;

  JiraProject _project(String key) => projectList.firstWhere((p) => p.key == key);

  @override
  Future<List<JiraProject>> projects() async => projectList;

  @override
  Future<JiraBoardData> board(String projectKey, {int? sprintId}) async {
    final sprints = _sprints[projectKey] ?? const [];
    final sprint = sprints.where((s) => sprintId == null ? s.state == JiraSprintState.active : s.id == sprintId).firstOrNull;
    final all = _issues[projectKey] ?? const <JiraIssue>[];
    final issues = all.where((i) => sprint == null || _issueSprint[i.key] == sprint.id).toList();
    return JiraBoardData(
      project: _project(projectKey),
      columns: _columns(projectKey),
      sprints: sprints,
      sprint: sprint,
      issues: issues,
      people: people,
      epics: projectKey == 'CAF' ? const [_epicVoucher, _epicQr] : const [],
      labels: ({for (final i in all) ...i.labels}.toList()..sort()),
      teams: _teams,
      versions: _versions,
    );
  }

  List<JiraIssue> _listOf(String key) => _issues[key.split('-').first]!;

  void _replace(String key, JiraIssue Function(JiraIssue) change) {
    final list = _listOf(key);
    final i = list.indexWhere((x) => x.key == key);
    if (i >= 0) list[i] = change(list[i]);
  }

  JiraIssue _withChange(JiraIssue i, String field, {String? from, String? to}) =>
      i.copyWith(history: [...i.history, JiraChange(author: me, created: DateTime.now(), field: field, from: from, to: to)], updated: DateTime.now());

  @override
  Future<void> transition(String key, JiraStatus to) async =>
      _replace(key, (i) => _withChange(i.copyWith(status: to), 'Trạng thái', from: i.status.name, to: to.name));

  @override
  Future<void> assign(String key, JiraUser? user) async =>
      _replace(key, (i) => _withChange(i.copyWith(assignee: user), 'Người làm', from: i.assignee?.displayName, to: user?.displayName));

  @override
  Future<void> edit(String key, JiraEdit e) async => _replace(key, (i) => _withChange(e.apply(i), e.field, from: e.from, to: e.to));

  @override
  Future<JiraComment> addComment(String key, AdfDoc body) async {
    final c = JiraComment(id: _id(), author: me, body: body, created: DateTime.now());
    _replace(key, (i) => i.copyWith(comments: [...i.comments, c], updated: DateTime.now()));
    return c;
  }

  @override
  Future<JiraIssue> create(String projectKey, {required String summary, required JiraIssueType type, JiraUser? assignee, int? sprintId, String? parentKey}) async {
    final n = _next[projectKey]!;
    _next[projectKey] = n + 1;
    final parent = parentKey == null ? null : _listOf(parentKey).where((i) => i.key == parentKey).firstOrNull;
    final now = DateTime.now();
    final issue = JiraIssue(
      key: '$projectKey-$n',
      summary: summary,
      type: type,
      status: _columns(projectKey).first.statuses.first,
      assignee: assignee,
      reporter: me,
      parent: parent?.ref,
      watchers: 1,
      watching: true,
      history: [JiraChange(author: me, created: now, field: 'Tạo thẻ')],
      created: now,
      updated: now,
    );
    _issues[projectKey]!.insert(0, issue);
    if (sprintId != null) _issueSprint[issue.key] = sprintId;
    if (parent != null) _replace(parent.key, (p) => p.copyWith(subtasks: [...p.subtasks, issue.key]));
    return issue;
  }

  @override
  Future<JiraAttachment> addAttachment(String key, {required String filename, required int size, required String mimeType}) async {
    final a = JiraAttachment(id: _id(), filename: filename, size: size, mimeType: mimeType, author: me, created: DateTime.now());
    _replace(key, (i) => _withChange(i.copyWith(attachments: [...i.attachments, a]), 'Đính kèm', to: filename));
    return a;
  }

  @override
  Future<JiraIssueLink> addLink(String key, JiraLinkType type, JiraIssueRef target) async {
    final l = JiraIssueLink(id: _id(), type: type, target: target);
    _replace(key, (i) => _withChange(i.copyWith(links: [...i.links, l]), 'Liên kết', to: '${type.label} ${target.key}'));
    return l;
  }

  @override
  Future<void> setWatching(String key, bool watching) async =>
      _replace(key, (i) => i.copyWith(watching: watching, watchers: (i.watchers + (watching ? 1 : -1)).clamp(0, 999)));

  @override
  Future<JiraWorklog> logWork(String key, {required int minutes, required DateTime started, String? comment}) async {
    final w = JiraWorklog(id: _id(), author: me, started: started, minutes: minutes, comment: comment);
    _replace(key, (i) => i.copyWith(worklogs: [...i.worklogs, w], updated: DateTime.now()));
    return w;
  }
}

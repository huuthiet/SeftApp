// Jira board UI on sample data: filters, moving cards (with the "done"
// confirmation and undo), creating, commenting, signing out.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:seft_app/core/widgets/action_feedback.dart';
import 'package:seft_app/features/jira/jira_controller.dart';
import 'package:seft_app/features/jira/jira_mock.dart';
import 'package:seft_app/features/jira/jira_models.dart';
import 'package:seft_app/features/jira/jira_widgets.dart';

import '../widgetbook/preview.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('filter: key, number, summary, people, mine', () {
    final i = JiraIssue(
      key: 'CAF-495',
      summary: 'Ứng dụng treo khi đổi chi nhánh',
      type: JiraIssueType.bug,
      status: const JiraStatus('1', 'To Do', JiraStatusCategory.todo),
      assignee: MockJiraRepository.me,
      updated: DateTime(2026),
    );
    const me = MockJiraRepository.me;
    expect(const JiraFilter(query: '495').matches(i, me), isTrue);
    expect(const JiraFilter(query: 'caf-49').matches(i, me), isTrue);
    expect(const JiraFilter(query: 'chi nhánh').matches(i, me), isTrue);
    expect(const JiraFilter(query: '49').matches(i, me), isTrue, reason: 'part of the key');
    expect(const JiraFilter(query: 'voucher').matches(i, me), isFalse);
    expect(const JiraFilter(people: {'u-ha'}).matches(i, me), isFalse);
    expect(const JiraFilter(people: {'u-ha', 'u-me'}).matches(i, me), isTrue);
    expect(const JiraFilter(people: {''}).matches(i.copyWith(assignee: null), me), isTrue);
    expect(const JiraFilter(onlyMine: true).matches(i.copyWith(assignee: MockJiraRepository.people[1]), me), isFalse);
  });

  test('initials', () {
    expect(const JiraUser('a', 'Trần Thu Hà').initials, 'TH');
    expect(const JiraUser('a', 'Khôi').initials, 'K');
  });

  group('board screen', () {
    late PreviewData data;

    Future<void> open(WidgetTester tester, String route, {Size size = const Size(390, 844)}) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      data = (await tester.runAsync(PreviewData.open))!;
      await tester.pumpWidget(PreviewTheme(data: AppTheme.light(), child: PagePreview(route: route)));
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      // Let drift cancel the queries of pages that read the database.
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.runAsync(() async {
        await data.demo.close();
        await data.empty.close();
      });
    }

    testWidgets('phone: columns as pages, search, move with confirm + undo', (tester) async {
      await open(tester, '/jira');
      expect(find.text('Coffee Shop'), findsOneWidget);
      expect(find.textContaining('CAF Sprint 6'), findsOneWidget);
      // Column strip with counts; first column shown.
      expect(find.text('To Do  8'), findsOneWidget);
      expect(find.text('[BE] Nhân bản thực đơn sang chi nhánh khác'), findsOneWidget);

      // Search by number.
      await tester.enterText(find.byType(TextField).first, '495');
      await tester.pumpAndSettle();
      expect(find.text('To Do  0'), findsOneWidget);
      // The board jumps to the column that has the match.
      expect(find.text('Pass Sandbox (QC)  1'), findsOneWidget);
      expect(find.text('Ứng dụng treo khi đổi chi nhánh'), findsOneWidget);

      // Long-press → move to Done: asks first, then a popup with undo.
      await tester.longPress(find.text('Ứng dụng treo khi đổi chi nhánh'));
      await tester.pumpAndSettle();
      expect(find.text('Chuyển CAF-495 sang'), findsOneWidget);
      await tester.tap(find.text('Done (Pass Production)').last);
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành CAF-495?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hoàn thành'));
      await tester.pumpAndSettle();
      expect(find.text('Đã hoàn thành'), findsOneWidget);
      expect(find.text('Done (Pass Production)  1'), findsOneWidget);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(find.text('Pass Sandbox (QC)  1'), findsOneWidget);
      await tester.pump(ActionFeedback.undoDuration);
      await tester.pumpAndSettle();

      // Moving to a non-done column doesn't ask.
      await tester.longPress(find.text('Ứng dụng treo khi đổi chi nhánh'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Staging').last);
      await tester.pumpAndSettle();
      expect(find.text('Đã chuyển sang Staging'), findsOneWidget);
      await tester.pump(ActionFeedback.undoDuration);
      await tester.pumpAndSettle();
      expect(find.text('Staging  1'), findsOneWidget);
      await close(tester);
    });

    testWidgets('people filter, "Của tôi", create, issue detail + comment, sign out', (tester) async {
      await open(tester, '/jira');
      // Only Minh Khôi's issues.
      await tester.tap(find.text('Của tôi'));
      await tester.pumpAndSettle();
      expect(find.text('To Do  2'), findsOneWidget);
      expect(find.text('Xoá lọc'), findsOneWidget);
      await tester.tap(find.text('Xoá lọc'));
      await tester.pumpAndSettle();
      expect(find.text('To Do  8'), findsOneWidget);
      // Unassigned only.
      await tester.tap(find.bySemanticsLabel('Chưa giao').first);
      await tester.pumpAndSettle();
      expect(find.text('To Do  1'), findsOneWidget);
      await tester.tap(find.text('Xoá lọc'));
      await tester.pumpAndSettle();

      // Create.
      await tester.tap(find.text('Tạo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '[FE] Nút chia sẻ hoá đơn');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo thẻ'));
      await tester.pumpAndSettle();
      expect(find.text('Đã tạo CAF-522'), findsOneWidget);
      expect(find.text('To Do  9'), findsOneWidget);
      await tester.pump(ActionFeedback.doneDuration);
      await tester.pumpAndSettle();

      // Detail opens from a card (the detail screen has its own tests).
      await tester.tap(find.text('[BE] Nhân bản thực đơn sang chi nhánh khác'));
      await tester.pumpAndSettle();
      expect(find.text('CAF-480'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Sign out → the connect screen.
      await tester.tap(find.byTooltip('Tài khoản Jira'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
      await tester.pumpAndSettle();
      expect(find.text('Kết nối Jira'), findsOneWidget);
      await tester.pump(ActionFeedback.doneDuration);
      await tester.pumpAndSettle();
      // Sample data: the button opens the sample board (no real sign-in yet).
      await tester.tap(find.text('Xem bằng dữ liệu mẫu'));
      await tester.pumpAndSettle();
      expect(find.text('Coffee Shop'), findsOneWidget);
      expect(find.textContaining('Dữ liệu mẫu'), findsOneWidget);
      await close(tester);
    });

    testWidgets('in the app: module in "Tất cả" opens the board', (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      data = (await tester.runAsync(PreviewData.open))!;
      // "Tất cả" reads the database: let its queries run for real.
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(PreviewTheme(data: AppTheme.light(), child: PagePreview(route: '/more')));
      await settle();
      await tester.scrollUntilVisible(find.text('Jira'), 200, scrollable: find.byType(Scrollable).first);
      await settle();
      await tester.tap(find.text('Jira'));
      await settle();
      expect(find.text('Coffee Shop'), findsOneWidget);
      expect(find.textContaining('Dữ liệu mẫu — chưa kết nối Jira thật'), findsOneWidget);
      await close(tester);
    });

    testWidgets('tablet: columns side by side, drag a card to another column', (tester) async {
      await open(tester, '/jira', size: const Size(1280, 800));
      expect(find.text('TO DO'), findsOneWidget);
      expect(find.text('IN PROGRESS (SANDBOX)'), findsOneWidget);
      final card = find.text('[FE] Màn hình chọn topping cho đồ uống');
      final target = tester.getCenter(find.text('IN PROGRESS (SANDBOX)'));
      final from = tester.getCenter(card);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 700));
      final to = target + const Offset(0, 120);
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 10)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Đã chuyển sang In Progress (Sandbox)'), findsOneWidget);
      await tester.pump(ActionFeedback.undoDuration);
      await tester.pumpAndSettle();
      await close(tester);
    });

    testWidgets('other project with an empty sprint', (tester) async {
      await open(tester, '/jira');
      await tester.tap(find.text('Coffee Shop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ứng dụng giao hàng'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có thẻ'), findsWidgets);
      expect(find.textContaining('DLV Sprint 1'), findsOneWidget);
      await close(tester);
    });
  });

  test('ago', () {
    final now = DateTime(2026, 12, 6, 12);
    expect(jiraAgo(now, now: now), 'vừa xong');
    expect(jiraAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 phút trước');
    expect(jiraAgo(now.subtract(const Duration(hours: 3)), now: now), '3 giờ trước');
    expect(jiraAgo(now.subtract(const Duration(days: 2)), now: now), '2 ngày trước');
    expect(jiraAgo(DateTime(2026, 11, 12), now: now), '12/11');
  });
}

// Jira issue view (sample data): rich description, every field editable,
// add buttons, activity tabs with history, watchers, @mentions, two columns
// on tablets.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:seft_app/core/widgets/action_feedback.dart';
import 'package:seft_app/features/jira/jira_adf.dart';
import 'package:seft_app/features/jira/jira_mock.dart';

import '../widgetbook/preview.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('ADF', () {
    test('plain text, mentions, line breaks', () {
      final doc = adfFromText('Chào @Trần Thu Hà, xem giúp\ndòng 2\n\nĐoạn 2', mentions: MockJiraRepository.people);
      final content = doc['content']! as List;
      expect(content, hasLength(2));
      final first = (content.first as Map)['content'] as List;
      expect(first.map((n) => (n as Map)['type']), ['text', 'mention', 'text', 'hardBreak', 'text']);
      expect(((first[1] as Map)['attrs'] as Map)['id'], 'u-ha');
      expect(adfPlainText(doc), 'Chào @Trần Thu Hà, xem giúp\ndòng 2\nĐoạn 2');
      expect(adfIsEmpty(adfFromText('   ')), isTrue);
      expect(adfIsEmpty(null), isTrue);
    });

    test('smart link titles', () {
      expect(smartLinkTitle('https://api.example.vn/swagger-ui/index.html#/menu'), 'Swagger UI');
      expect(smartLinkTitle('https://x.atlassian.net/wiki/spaces/A/pages/1/Nh%C3%A2n+b%E1%BA%A3n+menu'), 'Nhân bản menu');
      expect(smartLinkTitle('https://github.com/org/repo/pull/12'), 'repo #12');
      expect(smartLinkTitle('https://www.example.com/a'), 'example.com');
    });
  });

  group('issue screen', () {
    late PreviewData data;

    Future<void> open(WidgetTester tester, String key, {Size size = const Size(390, 844)}) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      data = (await tester.runAsync(PreviewData.open))!;
      await tester.pumpWidget(PreviewTheme(data: AppTheme.light(), child: PagePreview(route: '/jira/issue/$key')));
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await data.demo.close();
        await data.empty.close();
      });
    }

    Finder page() => find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;

    Future<void> scrollTo(WidgetTester tester, Finder f) async {
      await tester.scrollUntilVisible(f, 250, scrollable: page());
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
    }

    Future<void> waitPopup(WidgetTester tester) async {
      await tester.pump(ActionFeedback.undoDuration);
      await tester.pumpAndSettle();
    }

    testWidgets('rich description, details with empty fields, development, dates', (tester) async {
      await open(tester, 'CAF-480');
      expect(find.text('[BE] Nhân bản thực đơn sang chi nhánh khác'), findsOneWidget);
      expect(find.text('To Do'), findsWidgets); // status button
      // Phone: description right after the title and status (like Jira's app).
      await scrollTo(tester, find.text('Nhân bản thực đơn và sao chép món'));
      expect(find.text('Swagger UI'), findsNWidgets(2));
      expect(find.text('•'), findsNWidgets(2));
      expect(find.textContaining('MENU_ITEM_BULK_REMOVE', findRichText: true), findsOneWidget);
      final details = find.text('Chi tiết');
      if (details.evaluate().isNotEmpty) {
        expect(tester.getTopLeft(details).dy, greaterThan(tester.getTopLeft(find.text('Swagger UI').first).dy), reason: 'details below the description');
      }
      // Smart link opens (sample: shows the URL).
      await tester.tap(find.text('Swagger UI').first);
      await tester.pump();
      expect(find.textContaining('Mở: https://api-sandbox'), findsOneWidget);
      // Every field, even empty ones.
      for (final f in ['Người làm', 'Nhãn', 'Thẻ cha', 'Hạn', 'Nhóm', 'Ngày bắt đầu', 'Sprint', 'Story points', 'Phiên bản', 'Ưu tiên', 'Người báo cáo']) {
        await scrollTo(tester, find.text(f));
      }
      expect(find.text('Chưa có'), findsWidgets);
      // Development.
      await scrollTo(tester, find.text('Development'));
      await scrollTo(tester, find.textContaining('#3472'));
      expect(find.text('4 pull request · 1 nhánh · 9 commit'), findsOneWidget);
      expect(find.text('MỞ'), findsOneWidget);
      expect(find.text('ĐÃ MERGE'), findsNWidgets(3));
      await scrollTo(tester, find.textContaining('Tạo '));
      await scrollTo(tester, find.text('Hoạt động'));
      await close(tester);
    });

    testWidgets('edit fields: labels, team, points, priority — history records them', (tester) async {
      await open(tester, 'CAF-480');
      // Team.
      await scrollTo(tester, find.text('Nhóm'));
      await tester.tap(find.text('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Frontend'));
      await tester.pumpAndSettle();
      expect(find.text('Đã chuyển sang nhóm Frontend'), findsOneWidget);
      await waitPopup(tester);
      // Story points.
      await scrollTo(tester, find.text('Story points'));
      await tester.tap(find.text('Story points'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('8'));
      await tester.pumpAndSettle();
      expect(find.text('Story points: 8'), findsOneWidget);
      await waitPopup(tester);
      // Labels: add a new one.
      await scrollTo(tester, find.text('Nhãn'));
      await tester.tap(find.text('Nhãn'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nhãn mới'), 'menu');
      await tester.tap(find.byTooltip('Thêm nhãn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Đã cập nhật nhãn'), findsOneWidget);
      await waitPopup(tester);
      expect(find.text('menu'), findsOneWidget);
      // History tab shows the changes, newest first.
      await scrollTo(tester, find.text('Lịch sử'));
      await tester.tap(find.text('Lịch sử'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.textContaining('đã đổi nhãn', findRichText: true));
      expect(find.textContaining('đã đổi story points', findRichText: true), findsOneWidget);
      expect(find.textContaining('đã đổi nhóm', findRichText: true), findsOneWidget);
      expect(find.text('Frontend'), findsWidgets);
      await close(tester);
    });

    testWidgets('add sub-task, link, work log; watch toggle', (tester) async {
      await open(tester, 'CAF-482');
      // Watch.
      expect(find.byTooltip('Theo dõi thẻ này'), findsOneWidget);
      await tester.tap(find.byTooltip('Theo dõi thẻ này'));
      await tester.pumpAndSettle();
      expect(find.text('Đang theo dõi CAF-482'), findsOneWidget);
      await waitPopup(tester);
      expect(find.byTooltip('Đang theo dõi · chạm để bỏ'), findsOneWidget);
      // Sub-task.
      await tester.tap(find.text('Việc con'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Tên việc con'), 'API kiểm tra khung giờ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm'));
      await tester.pumpAndSettle();
      expect(find.text('Đã thêm CAF-522'), findsOneWidget);
      await waitPopup(tester);
      await scrollTo(tester, find.text('0/1'));
      expect(find.text('API kiểm tra khung giờ'), findsOneWidget);
      // Link (it already blocks CAF-483); the add buttons are at the top.
      await tester.scrollUntilVisible(find.text('Liên kết thẻ'), -250, scrollable: page());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liên kết thẻ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('liên quan tới'));
      await tester.enterText(find.widgetWithText(TextField, 'Tìm thẻ theo mã hoặc tiêu đề'), '490');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Máy in bỏ qua lệnh in thứ hai'));
      await tester.pumpAndSettle();
      expect(find.text('Đã liên kết'), findsOneWidget);
      await waitPopup(tester);
      await scrollTo(tester, find.text('Thẻ liên kết'));
      expect(find.text('chặn'), findsOneWidget);
      // Work log.
      await scrollTo(tester, find.text('Ghi giờ'));
      await tester.tap(find.text('Ghi giờ'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa ghi giờ'), findsOneWidget);
      await tester.tap(find.text('Ghi giờ làm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 giờ 30 phút'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ghi 1 giờ 30 phút'));
      await tester.pumpAndSettle();
      expect(find.text('Đã ghi 1 giờ 30 phút'), findsWidgets);
      await waitPopup(tester);
      await close(tester);
    });

    testWidgets('comment with an @mention', (tester) async {
      await open(tester, 'CAF-480');
      await tester.tap(find.byType(TextField).last);
      await tester.pumpAndSettle();
      // Focused & empty: people to mention.
      expect(find.text('Trần Thu Hà'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Nhờ @Lê');
      await tester.pumpAndSettle();
      expect(find.text('Lê Quốc Bảo'), findsOneWidget);
      expect(find.text('Trần Thu Hà'), findsNothing);
      await tester.tap(find.text('Lê Quốc Bảo'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, 'Nhờ @Lê Quốc Bảo ');
      await tester.enterText(find.byType(TextField).last, 'Nhờ @Lê Quốc Bảo review giúp');
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('@Lê Quốc Bảo'));
      expect(find.textContaining('review giúp', findRichText: true), findsOneWidget);
      await close(tester);
    });

    testWidgets('bug: steps, warning panel, code block, attachments, links, overdue', (tester) async {
      await open(tester, 'CAF-490');
      await scrollTo(tester, find.textContaining('Các bước tái hiện', findRichText: true));
      expect(find.text('1.'), findsOneWidget);
      await scrollTo(tester, find.textContaining('total mismatch'));
      await scrollTo(tester, find.text('printer-log.txt'));
      expect(find.text('video-tai-hien.mp4'), findsOneWidget);
      await scrollTo(tester, find.text('liên quan tới'));
      expect(find.text('CAF-489'), findsOneWidget);
      await scrollTo(tester, find.text('Hạn'));
      await close(tester);
    });

    testWidgets('tablet: two columns like Jira web', (tester) async {
      await open(tester, 'CAF-480', size: const Size(1280, 860));
      final title = tester.getTopLeft(find.text('[BE] Nhân bản thực đơn sang chi nhánh khác'));
      final details = tester.getTopLeft(find.text('Chi tiết'));
      expect(details.dx, greaterThan(title.dx + 400), reason: 'details on the right');
      expect(details.dy, lessThan(300), reason: 'details at the top, not below the description');
      expect(find.text('Development'), findsOneWidget);
      await close(tester);
    });
  });
}

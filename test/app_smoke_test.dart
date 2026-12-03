import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/features/finance/txn_edit_screen.dart';
import 'package:seft_app/main.dart';

void main() {
  testWidgets('navigates tabs and adds an expense via quick add', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    // closeStreamsSynchronously avoids drift waiting on timers that never
    // fire under the widget tester's fake clock.
    final db = AppDatabase(
      executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
      seedDemoData: true,
    );

    // Drift does real async work; let it complete outside the fake clock.
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const SeftApp(),
    ));
    await settle();
    expect(find.text('Việc cần làm'), findsOneWidget);
    expect(find.text('Gọi điện cho mẹ'), findsOneWidget); // from DB demo seed

    // Overdue demo task was rolled to today on launch.
    final rolled = await tester.runAsync(
      () => (db.select(db.tasks)..where((t) => t.title.equals('Nộp báo cáo tháng'))).getSingle(),
    );
    expect(rolled!.postponedCount, 4);

    await tester.tap(find.text('Việc').last);
    await settle();
    expect(find.text('Công việc'), findsOneWidget);

    // Open a task's detail page, add a subtask, go back.
    await tester.tap(find.text('Đi chợ cuối tuần'));
    await settle();
    expect(find.text('Chi tiết việc'), findsOneWidget);
    expect(find.text('Sữa tươi'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Thêm việc con'), 'Bánh mì');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle();
    expect(find.text('Bánh mì'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle();
    expect(find.text('Công việc'), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget); // subtask progress on the row

    await tester.tap(find.text('Thói quen').last);
    await settle();
    expect(find.text('Kỷ lục chuỗi'), findsOneWidget);
    expect(find.textContaining('/3 tuần này'), findsOneWidget); // weekly demo habit

    // Create a habit.
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await settle();
    expect(find.text('Thói quen mới'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Thiền');
    await tester.tap(find.text('Chọn thứ'));
    await settle();
    await tester.tap(find.text('Tạo thói quen'));
    await settle();
    expect(find.text('Thiền'), findsWidgets);
    final created = await tester.runAsync(
      () => (db.select(db.habits)..where((h) => h.name.equals('Thiền'))).getSingle(),
    );
    expect(created!.schedule, 'weekdays:1,2,3,4,5');

    // Open a habit's detail page and come back.
    await tester.tap(find.text('Uống nước'));
    await settle();
    expect(find.textContaining('ngày hoàn thành'), findsOneWidget); // month calendar
    await tester.tap(find.byType(BackButton));
    await settle();

    await tester.tap(find.text('Tài chính').last);
    await settle();
    expect(find.text('Tổng số dư'), findsOneWidget);

    // Add an expense with the keypad: 5 · 0 · 000 → 50.000đ in "Cà phê & giải trí".
    await tester.tap(find.text('Giao dịch'));
    await settle();
    expect(find.text('Thêm giao dịch'), findsOneWidget);
    for (final k in ['5', '0', '000']) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    expect(find.text('−50.000đ'), findsOneWidget);
    await tester.tap(find.text('Cà phê & giải trí'));
    final noteField = find.descendant(of: find.byType(TxnEditScreen), matching: find.byType(TextField));
    await tester.scrollUntilVisible(
      noteField,
      150,
      scrollable: find.descendant(of: find.byType(TxnEditScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.enterText(noteField, 'trà sữa');
    await settle();
    await tester.tap(find.text('Lưu'));
    await settle();
    final tea = await tester.runAsync(() => (db.select(db.transactions)..where((t) => t.note.equals('trà sữa'))).getSingle());
    expect(tea!.amount, -50000);

    // Monthly report.
    await tester.tap(find.text('Báo cáo'));
    await settle();
    expect(find.text('Chi theo danh mục'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle();

    // Quick add an expense
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await settle();
    await tester.enterText(find.byType(TextField), '-30k bánh mì');
    await settle();
    expect(find.text('Lưu giao dịch'), findsOneWidget);
    await tester.tap(find.text('Lưu giao dịch'));
    await settle();
    expect(find.text('Lưu giao dịch'), findsNothing); // sheet closed

    final txns = await tester.runAsync(() => db.select(db.transactions).get());
    expect(txns!.any((t) => t.note == 'bánh mì' && t.amount == -30000), isTrue);

    // Quick add with an @account picked from the suggestions.
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await settle();
    await tester.enterText(find.byType(TextField), '-20k gửi xe @vi');
    await settle();
    await tester.tap(find.widgetWithText(ActionChip, 'Ví điện tử'));
    await settle();
    expect(find.text('-20k gửi xe @ví-điện-tử '), findsOneWidget);
    await tester.tap(find.text('Lưu giao dịch'));
    await settle();
    final parking = await tester.runAsync(() => (db.select(db.transactions)..where((t) => t.note.equals('gửi xe'))).getSingle());
    final wallet = await tester.runAsync(() => (db.select(db.accounts)..where((a) => a.name.equals('Ví điện tử'))).getSingle());
    expect(parking!.accountId, wallet!.id);

    // Quick add a note, then find it on the notes screen.
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await settle();
    await tester.enterText(find.byType(TextField), 'note: ý tưởng app');
    await settle();
    await tester.tap(find.text('Lưu ghi chú'));
    await settle();
    expect((await tester.runAsync(() => db.select(db.notes).get()))!.single.body, 'ý tưởng app');
    await tester.tap(find.text('Việc').last);
    await settle();
    await tester.tap(find.text('Ghi chú'));
    await settle();
    expect(find.text('ý tưởng app'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle();

    // Dispose the widget tree (cancels stream subscriptions) before closing the DB.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}

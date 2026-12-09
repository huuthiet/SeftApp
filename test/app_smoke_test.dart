import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/widgets/action_feedback.dart';
import 'package:seft_app/core/widgets/primitives.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/lock/app_lock.dart';
import 'package:seft_app/features/finance/txn_edit_screen.dart';
import 'package:seft_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const SeftApp(),
    ));
    await settle();
    expect(find.text('Hôm nay bạn thế nào?'), findsOneWidget);
    expect(find.text('Cà phê với Minh'), findsOneWidget); // demo event today
    // Tasks sit below the mood card, events and goals now.
    await tester.scrollUntilVisible(find.text('Gọi điện cho mẹ'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Việc cần làm'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await settle();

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

    // Completing a subtask asks first: "Không" changes nothing…
    Finder subtaskBox(String title) =>
        find.descendant(of: find.ancestor(of: find.text(title), matching: find.byType(Row)).first, matching: find.byType(AppCheckbox));
    await tester.tap(subtaskBox('Trứng'));
    await settle();
    expect(find.text('Hoàn thành việc con?'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Không'));
    await settle();
    Future<bool> eggsDone() async => (await tester.runAsync(
          () => (db.select(db.tasks)..where((t) => t.title.equals('Trứng'))).getSingle(),
        ))!
            .completedAt !=
        null;
    expect(await eggsDone(), isFalse);
    // …"Hoàn thành" does it, then a centred popup closes by itself.
    await tester.tap(subtaskBox('Trứng'));
    await settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hoàn thành'));
    await settle();
    expect(find.text('Đã hoàn thành'), findsOneWidget);
    expect(await eggsDone(), isTrue);
    await tester.pump(ActionFeedback.undoDuration + const Duration(milliseconds: 100));
    await settle();
    expect(find.text('Đã hoàn thành'), findsNothing);

    await tester.tap(find.byType(BackButton));
    await settle();
    expect(find.text('Công việc'), findsOneWidget);
    expect(find.text('2/4'), findsOneWidget); // subtask progress on the row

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
    final form = find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first;
    // Three fixed times a day (07:00, 12:00, 21:00 by default).
    await tester.scrollUntilVisible(find.text('Chọn mốc giờ'), 200, scrollable: form);
    await tester.tap(find.text('Chọn mốc giờ'));
    await settle();
    expect(find.text('3 lần mỗi ngày'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tạo thói quen'), 200, scrollable: form);
    await settle();
    await tester.tap(find.text('Tạo thói quen'));
    await settle();
    expect(find.text('Bật nhắc nhở?'), findsOneWidget);
    await tester.tap(find.text('Để sau'));
    await settle();
    expect(find.text('Thiền'), findsWidgets);
    final created = await tester.runAsync(
      () => (db.select(db.habits)..where((h) => h.name.equals('Thiền'))).getSingle(),
    );
    expect(created!.schedule, 'weekdays:1,2,3,4,5');
    expect([created.daySlots, created.target, created.unit], ['at:420,720,1260', 3, 'lần']);
    expect(find.text('Đã tạo thói quen'), findsOneWidget);
    await tester.pump(ActionFeedback.doneDuration);
    await settle();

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

    // Settings: dark theme, then turn on the PIN lock.
    await tester.tap(find.text('Hôm nay').last);
    await settle();
    // Today: one-tap mood, then Settings through the "Tất cả" hub.
    await tester.tap(find.bySemanticsLabel('Tâm trạng: Vui'));
    await settle();
    final logs = await tester.runAsync(() => db.select(db.dailyLogs).get());
    expect(logs!.where((l) => l.mood == 4), isNotEmpty);
    await tester.tap(find.byIcon(Icons.apps_rounded));
    await settle();
    await tester.tap(find.text('Cài đặt'));
    await settle();
    expect(find.text('Cài đặt'), findsOneWidget);
    await tester.tap(find.text('Tối'));
    await settle();
    expect(Theme.of(tester.element(find.text('Cài đặt'))).brightness, Brightness.dark);
    await tester.scrollUntilVisible(find.text('Khoá bằng mã PIN'), 300, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('Khoá bằng mã PIN'));
    await settle();
    await tester.tap(find.text('Khoá bằng mã PIN'));
    await settle();
    for (final pass in [1, 2]) {
      for (final d in ['1', '2', '3', '4']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 200));
      await settle();
      if (pass == 1) expect(find.text('Nhập lại mã PIN'), findsOneWidget);
    }
    final container = ProviderScope.containerOf(tester.element(find.byType(SeftApp)));
    expect(container.read(settingsProvider).checkPin('1234'), isTrue);
    expect(prefs.getString('settings.v1'), isNot(contains('1234')));

    // Lock (as after leaving the app): wrong PIN, then the right one.
    container.read(appLockProvider.notifier).lock();
    await settle();
    expect(find.text('SeftApp đang khoá'), findsOneWidget);
    Future<void> enter(String pin) async {
      for (final d in pin.split('')) {
        await tester.tap(find.descendant(of: find.byType(LockScreen), matching: find.text(d)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 200));
      await settle();
    }

    await enter('0000');
    expect(find.textContaining('Sai mã PIN'), findsOneWidget);
    await enter('1234');
    expect(find.text('SeftApp đang khoá'), findsNothing);
    expect(find.text('Cài đặt'), findsOneWidget);

    // Dispose the widget tree (cancels stream subscriptions) before closing the DB.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}

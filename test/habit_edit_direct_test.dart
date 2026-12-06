import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/app/router.dart';
import 'package:seft_app/core/widgets/action_feedback.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/main.dart';
import 'package:seft_app/features/reminders/reminder_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On web the app can (re)start straight on `#/habit/new`: there is no page
/// below to pop back to, saving must still close the form.
void main() {
  testWidgets('creating a habit opened straight from the URL goes to the list', (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = AppDatabase(executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const SeftApp(),
    ));
    await settle();
    appRouter.go('/habit/new'); // replaces the stack, like opening the URL
    await settle();
    expect(appRouter.canPop(), isFalse);

    await tester.enterText(find.byType(TextField).first, 'Uống nước');
    final form = find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Chọn mốc giờ'), 200, scrollable: form);
    await tester.tap(find.text('Chọn mốc giờ'));
    await settle();
    await tester.scrollUntilVisible(find.text('Tạo thói quen'), 200, scrollable: form);
    await tester.tap(find.text('Tạo thói quen'));
    await settle();
    // Reminder times set while notifications are off: offered once.
    expect(find.text('Bật nhắc nhở?'), findsOneWidget);
    await tester.tap(find.text('Để sau'));
    await settle();

    expect(find.text('Đã tạo thói quen'), findsOneWidget);
    expect(prefs.getBool(ReminderPrompt.askedKey), isTrue);
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/habits');
    final rows = await tester.runAsync(() => db.select(db.habits).get());
    expect(rows!.map((h) => (h.name, h.daySlots)), [('Uống nước', 'at:420,720,1260')]);

    await tester.pump(ActionFeedback.doneDuration);
    await settle();
    appRouter.go('/today');
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}

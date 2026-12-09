import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/quick_add/quick_add_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bug videos _4/_5: with the keyboard open, the save button was cut off
/// under it and taps did nothing.
void main() {
  testWidgets('save button stays tappable above the keyboard on a small phone', (tester) async {
    tester.view.physicalSize = const Size(375 * 3, 667 * 3); // iPhone SE size
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3); // keyboard
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    final db = AppDatabase(executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp.router(
        theme: AppTheme.dark(),
        routerConfig: GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Center(
                child: TextButton(onPressed: () => showQuickAddSheet(context), child: const Text('open')),
              ),
            ),
          ),
        ]),
      ),
    ));
    await tester.tap(find.text('open'));
    await settle();

    await tester.enterText(find.byType(TextField), '-50k grab @ví');
    await settle();
    final save = find.widgetWithText(FilledButton, 'Lưu giao dịch');
    expect(save, findsOneWidget);

    // Fully on screen, above the keyboard.
    final rect = tester.getRect(save);
    expect(rect.bottom, lessThanOrEqualTo(667 - 300));

    await tester.tap(save); // warns (and fails the hit test) if covered
    await tester.tap(save, warnIfMissed: false); // a second tap must not add twice
    await settle();

    final txns = (await tester.runAsync(() => db.select(db.transactions).get()))!;
    expect(txns.where((t) => t.amount == -50000), hasLength(1));
    expect(find.textContaining('Đã lưu giao dịch'), findsOneWidget);
  });
}

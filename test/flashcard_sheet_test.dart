import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/repositories/phase3_repository.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/modules/flashcards_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bug video _7: the "Thẻ mới" sheet had no visible add button (a full-width
/// button inside a Row is not drawn) and a tap outside lost the card.
void main() {
  testWidgets('new card sheet shows its button and a tap outside keeps the card', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    final db = AppDatabase(executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final deck = (await tester.runAsync(() => FlashcardRepository(db).addDeck('Day 1')))!;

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
        routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => DeckScreen(id: deck))]),
      ),
    ));
    await settle();

    await tester.tap(find.text('Thẻ'));
    await settle();
    expect(find.text('Thẻ mới'), findsOneWidget);
    expect(tester.takeException(), isNull); // no "infinite width" layout error
    final add = find.widgetWithText(FilledButton, 'Thêm');
    expect(add, findsOneWidget);
    expect(tester.getSize(add).width, greaterThan(0));

    await tester.enterText(find.widgetWithText(TextField, 'Mặt trước (câu hỏi)'), 'admire');
    await tester.enterText(find.widgetWithText(TextField, 'Mặt sau (đáp án)'), 'tôn trọng');
    // Tap outside the sheet (on the barrier).
    await tester.tapAt(const Offset(195, 40));
    await settle();

    final cards = (await tester.runAsync(() => db.select(db.flashcards).get()))!;
    expect(cards.map((c) => (c.front, c.back)), [('admire', 'tôn trọng')]);
    expect(find.text('Thẻ mới'), findsNothing); // closed, not reopened
  });
}

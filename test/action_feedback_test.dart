import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:seft_app/core/widgets/action_feedback.dart';
import 'package:seft_app/data/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late BuildContext ctx;

  Future<void> pumpHost(WidgetTester tester, {bool enabled = true}) async {
    SharedPreferences.setMockInitialValues({if (!enabled) 'settings.v1': '{"confirmActions":false}'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: Builder(builder: (context) {
          ctx = context;
          return const SizedBox.expand();
        })),
      ),
    ));
  }

  testWidgets('runs the action only after "Xác nhận", then a popup that closes itself', (tester) async {
    await pumpHost(tester);
    var runs = 0;
    Future<bool> run() => ActionFeedback.of(ctx).run(
          title: 'Trả hoá đơn này?',
          confirmLabel: 'Trả',
          action: () async => runs++,
          doneMessage: 'Đã trả',
        );

    final cancelled = run();
    await tester.pumpAndSettle();
    expect(find.text('Trả hoá đơn này?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(await cancelled, isFalse);
    expect(runs, 0);

    final confirmed = run();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trả'));
    await tester.pumpAndSettle();
    expect(await confirmed, isTrue);
    expect(runs, 1);
    expect(find.text('Đã trả'), findsOneWidget);
    await tester.pump(ActionFeedback.doneDuration);
    await tester.pumpAndSettle();
    expect(find.text('Đã trả'), findsNothing);
  });

  testWidgets('tapping outside the confirm dialog cancels; undo in the popup', (tester) async {
    await pumpHost(tester);
    final fb = ActionFeedback.of(ctx);
    final asked = fb.confirm(title: 'Xoá?', destructive: true);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(await asked, isFalse);

    var undone = false;
    fb.done('Đã xoá', onUndo: () => undone = true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(undone, isTrue);
    expect(find.text('Đã xoá'), findsNothing);
    await tester.pump(ActionFeedback.undoDuration); // let the timer finish
  });

  testWidgets('setting off: no ask (except deletes), snackbar instead of popup', (tester) async {
    await pumpHost(tester, enabled: false);
    final fb = ActionFeedback.of(ctx);
    expect(await fb.confirm(title: 'Hoàn thành?'), isTrue);

    final del = fb.confirm(title: 'Xoá việc này?', confirmLabel: 'Xoá', destructive: true);
    await tester.pumpAndSettle();
    expect(find.text('Xoá việc này?'), findsOneWidget);
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    expect(await del, isTrue);

    fb.done('Đã hoàn thành');
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
  });
}

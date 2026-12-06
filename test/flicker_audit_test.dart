// Flicker audit (opt-in): drives the real app and writes every 16 ms frame
// of each interaction (tabs, every page push/back, sheets, chips, month
// switch, confirm dialog + popup, theme…) to build/audit/<scenario>/NN.png.
//
//   AUDIT=1 flutter test test/flicker_audit_test.dart
//   python tool/flicker_audit.py build/audit     # flags flashes / blank frames
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/app/router.dart';
import 'package:seft_app/core/widgets/primitives.dart';
import 'package:seft_app/core/widgets/rows.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/finance/finance_widgets.dart';
import 'package:seft_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pages = [
  '/finance/accounts', '/finance/categories', '/finance/recurring', '/finance/report', '/finance/transactions',
  '/notes', '/settings', '/task/2', '/habit/1', '/habit/new', '/txn/new', '/more', '/calendar', '/goals', '/goal/1',
  '/journal', '/review', '/insights', '/focus', '/achievements', '/m/health', '/m/gym', '/m/flashcards', '/m/books',
  '/m/shopping', '/m/vehicle', '/m/split', '/m/split/1',
];

void main() {
  testWidgets('flicker audit', (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await tester.runAsync(() async {
      final vn = FontLoader('BeVietnamPro');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        vn.addFont(rootBundle.load('assets/fonts/BeVietnamPro-$w.ttf'));
      }
      await vn.load();
      await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase(executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true), seedDemoData: true);
    const modules = '"modules":["books","flashcards","gym","health","shopping","split","vehicle","jira"]';
    SharedPreferences.setMockInitialValues({'settings.v1': '{"themeMode":"dark",$modules}'});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const SeftApp(),
      ),
    ));
    await settle();

    Future<void> shot(String dir, String n) async {
      final img = await tester.runAsync(() async {
        final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final i = await ro.toImage(pixelRatio: 0.5);
        return (await i.toByteData(format: ui.ImageByteFormat.png))!;
      });
      File('build/audit/$dir/$n.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(img!.buffer.asUint8List());
    }

    final failed = <String>[];
    var seq = 0;
    /// Runs [action] and records 26 frames (~420 ms) plus the frame before.
    Future<void> rec(String name, Future<void> Function() action, {int frames = 26}) async {
      final dir = '${(seq++).toString().padLeft(3, '0')}_${name.replaceAll(RegExp(r'[^\w]+'), '_')}';
      try {
        await shot(dir, 'b');
        await action();
        for (var i = 0; i < frames; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
          await tester.pump(const Duration(milliseconds: 16));
          await shot(dir, i.toString().padLeft(2, '0'));
        }
        await settle();
      } catch (e) {
        failed.add('$name: $e'.split('\n').first);
        await settle();
      }
    }

    Future<void> tapText(String t, {bool last = false}) async {
      final f = find.text(t);
      await tester.tap(last ? f.last : f.first);
    }

    // ---- tabs
    for (final t in ['Việc', 'Thói quen', 'Tài chính', 'Hôm nay']) {
      await rec('tab $t', () => tapText(t, last: true));
    }
    // ---- every page: push + back
    for (final p in _pages) {
      appRouter.go(p.startsWith('/finance') ? '/finance' : (p.startsWith('/task') ? '/tasks' : '/today'));
      await settle();
      await rec('push $p', () async {
        appRouter.push(p); // completes only when popped: don't await
      });
      await rec('back $p', () async {
        final back = find.byType(BackButton);
        if (back.evaluate().isNotEmpty) {
          await tester.tap(back.first);
        } else {
          appRouter.pop();
        }
      });
    }
    // ---- finance
    appRouter.go('/finance');
    await settle();
    final sw = find.byType(MonthSwitcher);
    await rec('month prev', () => tester.tap(find.descendant(of: sw, matching: find.byIcon(Icons.chevron_left_rounded))));
    await rec('month next', () => tester.tap(find.descendant(of: sw, matching: find.byIcon(Icons.chevron_right_rounded))));
    appRouter.push('/finance/categories');
    await settle();
    await rec('categories Thu nhập', () => tapText('Thu nhập'));
    await rec('categories Chi tiêu', () => tapText('Chi tiêu'));
    await rec('category sheet open', () => tapText('Ăn uống'));
    await rec('category sheet barrier close', () => tester.tapAt(const Offset(195, 30)));
    appRouter.pop();
    await settle();
    appRouter.push('/finance/recurring');
    await settle();
    await rec('recurring sheet open', () => tapText('Netflix'));
    await rec('recurring Khoản thu', () => tapText('Khoản thu'));
    await rec('recurring Khoản chi', () => tapText('Khoản chi'));
    await rec('recurring Hằng năm', () => tapText('Hằng năm'));
    await rec('recurring sheet barrier close', () => tester.tapAt(const Offset(195, 30)));
    appRouter.pop();
    await settle();
    appRouter.push('/finance/accounts');
    await settle();
    await rec('account sheet open', () => tapText('Tiền mặt'));
    await rec('account sheet barrier close', () => tester.tapAt(const Offset(195, 30)));
    appRouter.pop();
    await settle();
    // ---- tasks
    appRouter.go('/tasks');
    await settle();
    for (final f in ['Sắp tới', 'Inbox', 'Đã xong', 'Hôm nay']) {
      await rec('tasks filter $f', () => tapText(f));
    }
    await rec('task check -> confirm', () => tester.tap(find.byType(AppCheckbox).first));
    await rec('confirm Huỷ', () => tapText('Huỷ'));
    await rec('task check -> confirm 2', () => tester.tap(find.byType(AppCheckbox).first));
    await rec('confirm Hoàn thành + popup', () => tester.tap(find.widgetWithText(FilledButton, 'Hoàn thành')), frames: 40);
    await rec('popup auto close', () async => tester.pump(const Duration(milliseconds: 1000)), frames: 30);
    // ---- habits
    appRouter.go('/habits');
    await settle();
    await rec('habit check', () => tester.tap(find.byType(HabitCheckButton).first));
    await rec('habit confirm/close', () async {
      final ok = find.widgetWithText(FilledButton, 'Hoàn thành');
      if (ok.evaluate().isNotEmpty) await tester.tap(ok);
    }, frames: 40);
    await tester.pump(const Duration(seconds: 4));
    await settle();
    appRouter.push('/habit/new');
    await settle();
    await rec('habit edit Số lượng', () => tapText('Số lượng'));
    await rec('habit edit Chọn thứ', () => tapText('Chọn thứ'));
    await rec('habit edit Tuỳ chỉnh', () => tapText('Tuỳ chỉnh'));
    appRouter.pop();
    await settle();
    // ---- calendar
    appRouter.push('/calendar');
    await settle();
    for (final v in ['Tuần', 'Ngày', 'Tháng']) {
      await rec('calendar $v', () => tapText(v));
    }
    await rec('calendar prev', () => tester.tap(find.byIcon(Icons.chevron_left_rounded).first));
    appRouter.pop();
    await settle();
    // ---- quick add
    appRouter.go('/today');
    await settle();
    await rec('quick add open', () => tester.tap(find.byIcon(Icons.add_rounded).last));
    await rec('quick add close', () => tester.tapAt(const Offset(195, 30)));
    // ---- settings
    appRouter.push('/settings');
    await settle();
    await rec('settings switch', () => tester.tap(find.byType(Switch).first));
    await rec('settings theme Sáng', () => tapText('Sáng'));
    await rec('settings theme Tối', () => tapText('Tối'));
    appRouter.go('/today');
    await settle();

    File('build/audit/failed.txt').writeAsStringSync(failed.join('\n'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  }, timeout: const Timeout(Duration(minutes: 10)), skip: Platform.environment['AUDIT'] != '1');
}

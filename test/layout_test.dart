// Renders every screen at the sizes that tend to break layouts — a small
// phone, very large text, a tablet — with demo data and with an empty
// database. Any overflow or layout exception fails the test.
//
// Screenshots: `SCREENSHOTS=1 flutter test test/layout_test.dart` writes
// PNGs to build/screens/ (real fonts are loaded so they look like the app).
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
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _routes = [
  '/today',
  '/tasks',
  '/habits',
  '/finance',
  '/finance/accounts',
  '/finance/categories',
  '/finance/recurring',
  '/finance/report',
  '/finance/transactions',
  '/notes',
  '/settings',
  '/task/2',
  '/habit/1',
  '/habit/new',
  '/txn/new',
  '/more',
  '/calendar',
  '/goals',
  '/goal/new',
  '/goal/1',
  '/journal',
  '/journal/2026-12-01',
  '/review',
  '/review?kind=month',
  '/insights',
  '/focus',
  '/achievements',
  '/m/health',
  '/m/gym',
  '/m/flashcards',
  '/m/flashcards/1',
  '/m/flashcards/1/review',
  '/m/books',
  '/m/shopping',
  '/m/vehicle',
  '/m/split',
  '/m/split/1',
  '/jira',
  '/jira/issue/CAF-480',
  '/jira/issue/CAF-490',
  '/jira/login',
];

class _Variant {
  const _Variant(this.name, this.size, {this.textScale = 1.0, this.dark = false});
  final String name;
  final Size size;
  final double textScale;
  final bool dark;
}

const _variants = [
  _Variant('phone', Size(390, 844)),
  _Variant('small', Size(320, 568)),
  _Variant('large-text', Size(360, 780), textScale: 1.6),
  _Variant('tablet', Size(1024, 768)),
  _Variant('dark', Size(390, 844), dark: true),
];

final _shots = Platform.environment['SCREENSHOTS'] == '1';

Future<void> _loadFonts() async {
  final vn = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    vn.addFont(rootBundle.load('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await vn.load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async {
    if (_shots) await _loadFonts();
  });

  for (final demo in [true, false]) {
    for (final v in _variants) {
      if (!demo && v.name != 'phone' && v.name != 'small') continue;
      final label = '${demo ? 'demo' : 'empty'}-${v.name}';
      testWidgets('all screens · $label', (tester) async {
        tester.view.physicalSize = v.size * 2;
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = v.textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final db = AppDatabase(
          executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
          seedDemoData: demo,
        );
        // Every optional module on, so "Tất cả" lists them all.
        const modules = '"modules":["books","flashcards","gym","health","shopping","split","vehicle","jira"]';
        SharedPreferences.setMockInitialValues({
          'settings.v1': v.dark ? '{"themeMode":"dark",$modules}' : '{$modules}',
        });
        final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

        Future<void> settle() async {
          for (var i = 0; i < 4; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
            await tester.pump();
          }
          await tester.pumpAndSettle();
        }

        final boundary = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
            child: const SeftApp(),
          ),
        ));
        await settle();

        // Collect every layout error with its route instead of stopping at the first.
        final errors = <String>[];
        var current = '/today';
        final original = FlutterError.onError;
        FlutterError.onError = (d) {
          final where = RegExp(r'lib/[\w/]+\.dart:\d+').allMatches(d.toString()).map((m) => m.group(0)).toSet().join(', ');
          errors.add('$label $current: ${d.exceptionAsString().split('\n').first} [$where]');
        };
        addTearDown(() => FlutterError.onError = original);

        Future<void> shot(String name) async {
          if (!_shots) return;
          final image = await tester.runAsync(() async {
            final ro = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final img = await ro.toImage(pixelRatio: 1);
            return (await img.toByteData(format: ui.ImageByteFormat.png))!;
          });
          File('build/screens/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(image!.buffer.asUint8List());
        }

        for (final route in _routes) {
          current = route;
          if (!demo && (route.startsWith('/task/') || route == '/goal/1' || route.startsWith('/m/flashcards/') || route == '/m/split/1' || route.startsWith('/habit/') && route != '/habit/new')) continue;
          appRouter.go(route);
          await settle();
          await shot('$label${route.replaceAll(RegExp('[/?=]'), '_')}');
          // New habit: custom interval + each "within the day" mode.
          if (route == '/habit/new') {
            for (final option in ['Tuỳ chỉnh', 'Lặp theo giờ', 'Chọn mốc giờ']) {
              // The form is a lazy ListView: scroll until the option is built.
      await tester.scrollUntilVisible(find.text(option), 200,
          scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
              await tester.tap(find.text(option));
              await settle();
              await shot('${label}_habit_new_$option');
            }
          }
          // The calendar's week and day (timeline) views.
          if (route == '/calendar') {
            for (final view in ['Tuần', 'Ngày']) {
              await tester.tap(find.text(view));
              await settle();
              await shot('${label}_calendar_$view');
            }
          }
        }

        FlutterError.onError = original;
        expect(errors, isEmpty, reason: errors.join('\n'));
        appRouter.go('/today');
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(db.close);
      });
    }
  }
}

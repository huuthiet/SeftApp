// The Widgetbook catalog (widgetbook/): every page of the router is listed,
// and every listed page opens without errors, with demo and empty data.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/app/router.dart';
import 'package:seft_app/core/theme/app_theme.dart';

import '../widgetbook/main.dart';
import '../widgetbook/pages.dart';
import '../widgetbook/preview.dart';

/// Full path patterns of [routes] ("/habit/:id/edit"…).
Iterable<String> _paths(List<RouteBase> routes, [String parent = '']) sync* {
  for (final r in routes) {
    if (r is GoRoute) {
      final path = r.path.startsWith('/') ? r.path : '$parent/${r.path}';
      yield path;
      yield* _paths(r.routes, path);
    } else if (r is StatefulShellRoute) {
      for (final b in r.branches) {
        yield* _paths(b.routes, parent);
      }
    } else if (r is ShellRouteBase) {
      yield* _paths(r.routes, parent);
    }
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final routes = [for (final g in pageGroups()) for (final p in g.pages) for (final (_, route) in p.variants) route];

  test('every page of the app is in the catalog', () {
    final missing = [
      for (final pattern in _paths(appRoutes()))
        if (!routes.any((r) => RegExp('^${pattern.replaceAll(RegExp(r':\w+'), r'[^/]+')}\$').hasMatch(Uri.parse(r).path))) pattern,
    ];
    expect(missing, isEmpty, reason: 'Add these to widgetbook/pages.dart');
  });

  testWidgets('every catalog page opens (demo + empty data)', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(PreviewData.open))!;

    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    final errors = <String>[];
    var current = '';
    final original = FlutterError.onError;
    FlutterError.onError = (d) => errors.add('$current: ${d.exceptionAsString().split('\n').first}');
    addTearDown(() => FlutterError.onError = original);

    for (final empty in [false, true]) {
      for (final route in routes) {
        // Pages of one record (task 2, habit 1…) only exist in the demo data.
        if (empty && RegExp(r'/\d+(/|$|\?)').hasMatch(route)) continue;
        current = '${empty ? 'empty' : 'demo'} $route';
        await tester.pumpWidget(PreviewTheme(data: AppTheme.dark(), child: PagePreview(route: route, empty: empty)));
        await settle();
        if (find.byType(Scaffold).evaluate().isEmpty) errors.add('$current: no page shown');
      }
    }
    FlutterError.onError = original;
    expect(errors, isEmpty, reason: errors.join('\n'));

    // The Widgetbook app itself starts (its UI animates: pump, don't settle).
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const SeftWidgetbook());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining(RegExp('trang', caseSensitive: false), findRichText: true), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await data.demo.close();
      await data.empty.close();
    });
  });
}

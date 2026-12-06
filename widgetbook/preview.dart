import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/app/router.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/providers.dart';
import 'package:seft_app/data/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_db.dart';

/// The two data sets every page can be shown with, opened once at start-up.
class PreviewData {
  PreviewData._(this.demo, this.empty, this.prefs);

  /// Sample tasks, habits, transactions… (same as the debug app).
  final AppDatabase demo;

  /// Fresh install: only default categories & accounts.
  final AppDatabase empty;

  /// In-memory preferences with every optional module turned on.
  final SharedPreferences prefs;

  static late PreviewData instance;

  static Future<PreviewData> open() async {
    // Not the browser's storage: previews never touch the real app's settings.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({
      'settings.v1': '{"modules":["books","flashcards","gym","health","shopping","split","vehicle","jira"]}',
    });
    final prefs = await SharedPreferences.getInstance();
    final demo = AppDatabase(executor: await memoryExecutor(), seedDemoData: true);
    final empty = AppDatabase(executor: await memoryExecutor());
    // Create both now so the first preview doesn't wait for the seed.
    await demo.customSelect('SELECT 1').get();
    await empty.customSelect('SELECT 1').get();
    return instance = PreviewData._(demo, empty, prefs);
  }
}

/// The app's theme chosen in Widgetbook's "Theme" addon.
class PreviewTheme extends InheritedWidget {
  const PreviewTheme({super.key, required this.data, required super.child});
  final ThemeData data;

  static ThemeData? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PreviewTheme>()?.data;

  @override
  bool updateShouldNotify(PreviewTheme old) => old.data != data;
}

/// A page of the app, opened at [route] with the app's own router: taps,
/// back buttons, sheets and dialogs work as in the app, inside the frame.
///
/// Uses the app's (material_ui) `MaterialApp.router`; it takes the frame's
/// size and text scale from Widgetbook (a `WidgetsApp` adds no MediaQuery).
class PagePreview extends StatefulWidget {
  const PagePreview({super.key, required this.route, this.empty = false});

  final String route;

  /// Show with an empty database instead of the demo data.
  final bool empty;

  @override
  State<PagePreview> createState() => _PagePreviewState();
}

class _PagePreviewState extends State<PagePreview> {
  late GoRouter _router = _create();

  GoRouter _create() => GoRouter(initialLocation: widget.route, routes: appRoutes());

  @override
  void didUpdateWidget(PagePreview old) {
    super.didUpdateWidget(old);
    if (old.route != widget.route || old.empty != widget.empty) {
      _router.dispose();
      _router = _create();
    }
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = PreviewData.instance;
    final theme = PreviewTheme.maybeOf(context);
    return ProviderScope(
      key: ValueKey(widget.empty),
      overrides: [
        databaseProvider.overrideWithValue(widget.empty ? data.empty : data.demo),
        sharedPreferencesProvider.overrideWithValue(data.prefs),
      ],
      child: MaterialApp.router(
        key: ObjectKey(_router),
        debugShowCheckedModeBanner: false,
        theme: theme,
        themeAnimationDuration: Duration.zero,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // Not `routerConfig`: the page's location must not replace
        // Widgetbook's own address in the browser.
        routerDelegate: _router.routerDelegate,
        routeInformationParser: _router.routeInformationParser,
        routeInformationProvider: _NoBrowserUrl(_router.routeInformationProvider),
        backButtonDispatcher: _router.backButtonDispatcher,
      ),
    );
  }
}

/// The router's location provider, minus writing the location to the
/// browser's address bar (Widgetbook keeps the selected page there).
class _NoBrowserUrl extends RouteInformationProvider {
  _NoBrowserUrl(this._inner);
  final RouteInformationProvider _inner;

  @override
  RouteInformation get value => _inner.value;

  @override
  void addListener(VoidCallback listener) => _inner.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _inner.removeListener(listener);

  @override
  void routerReportsNewRouteInformation(RouteInformation routeInformation, {RouteInformationReportingType type = RouteInformationReportingType.none}) {}
}

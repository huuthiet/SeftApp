import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/router.dart';
import 'core/theme/app_theme.dart';
import 'data/db/database.dart';
import 'data/providers.dart';
import 'data/settings.dart';
import 'features/home_widgets/home_widget_sync.dart';
import 'features/lock/app_lock.dart';
import 'features/quick_add/quick_add_sheet.dart';
import 'features/reminders/reminder_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase(seedDemoData: kDebugMode);
  // Before any query: on web the DB may already be open in a shared worker
  // by older code, which skips migrations (see AppDatabase.healSchema).
  try {
    await db.healSchema();
  } catch (e) {
    debugPrint('Schema check failed: $e');
  }
  runApp(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs), databaseProvider.overrideWithValue(db)],
    child: const SeftApp(),
  ));
}

class SeftApp extends ConsumerWidget {
  const SeftApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'SeftApp',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(settingsProvider.select((s) => s.themeMode)),
      // Switch light/dark at once: animating the colours passed through a
      // washed-out grey for a few frames.
      themeAnimationDuration: Duration.zero,
      // Vietnamese date/time pickers & system strings.
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: appRouter,
      // Above the navigator: the lock covers every page and dialog.
      builder: (context, child) => ReminderSync(
        openRoute: (route) => appRouter.push(route),
        child: HomeWidgetSync(
          openRoute: appRouter.go,
          openQuickAdd: () {
            final navigator = appRouter.routerDelegate.navigatorKey.currentContext;
            if (navigator != null) showQuickAddSheet(navigator);
          },
          child: AppLockGate(child: child!),
        ),
      ),
    );
  }
}

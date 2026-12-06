import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../data/settings.dart';
import '../focus/focus_controller.dart';
import 'reminder_actions.dart';
import 'reminder_planner.dart';
import 'reminder_service.dart';

/// Keeps scheduled notifications in step with the data: re-plans whenever
/// tasks, habits, bills or settings change and when the app comes back to
/// the foreground. Also opens the route of a tapped notification.
class ReminderSync extends ConsumerStatefulWidget {
  const ReminderSync({super.key, required this.child, required this.openRoute});
  final Widget child;
  final void Function(String route) openRoute;

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> with WidgetsBindingObserver {
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final service = ref.read(reminderServiceProvider)
      ..onOpen = widget.openRoute
      ..onAction = _onAction;
    if (ref.read(settingsProvider).notificationsEnabled) {
      service.launchRoute().then((r) {
        if (r != null) widget.openRoute(r);
      }).catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshFromBackground().whenComplete(_schedule);
  }

  /// Buttons on a notification may have changed data from the background
  /// isolate (own DB connection, own preferences): reload both.
  Future<void> _refreshFromBackground() async {
    try {
      await ref.read(sharedPreferencesProvider).reload();
      final db = ref.read(databaseProvider);
      db.markTablesUpdated([db.habitLogs, db.habits, db.tasks]);
    } catch (_) {}
  }

  /// A notification button pressed while the app is open (iOS).
  Future<void> _onAction(String actionId, String? payload) async {
    final service = ref.read(reminderServiceProvider);
    try {
      final note = await ReminderActions.handle(
        actionId: actionId,
        payload: payload,
        db: ref.read(databaseProvider),
        prefs: ref.read(sharedPreferencesProvider),
      );
      if (note != null) await service.showFeedback(note);
    } catch (e) {
      debugPrint('Reminder action failed: $e');
    }
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _sync);
  }

  Future<void> _sync() async {
    if (!mounted || !ReminderService.supported) return;
    final settings = ref.read(settingsProvider);
    final plan = ReminderPlanner.plan(
      now: DateTime.now(),
      settings: settings,
      tasks: ref.read(tasksProvider).value ?? const [],
      habits: ref.read(habitsProvider).value ?? const [],
      recurrings: ref.read(recurringsProvider).value ?? const [],
      focusEndsAt: ref.read(focusControllerProvider).endsAt,
      focusTitle: ref.read(focusControllerProvider).phase == FocusPhase.rest ? 'Hết giờ nghỉ' : 'Hết phiên tập trung',
      snoozed: ReminderActions.loadSnoozed(ref.read(sharedPreferencesProvider), DateTime.now()),
    );
    try {
      await ref.read(reminderServiceProvider).apply(plan, sound: settings.reminderSound, snoozeMinutes: settings.snoozeMinutes);
    } catch (e) {
      debugPrint('Reminder scheduling failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Any change re-plans (debounced). Nothing is scheduled while the master
    // switch is off, but turning it off still clears pending notifications.
    ref.listen(settingsProvider, (_, _) => _schedule());
    ref.listen(focusControllerProvider, (_, _) => _schedule());
    if (ref.watch(settingsProvider).notificationsEnabled) {
      ref.listen(tasksProvider, (_, _) => _schedule());
      ref.listen(habitsProvider, (_, _) => _schedule());
      ref.listen(recurringsProvider, (_, _) => _schedule());
    }
    return widget.child;
  }
}

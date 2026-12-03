import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../calendar/google_calendar_sync.dart';

/// Runs once-a-day housekeeping on launch and whenever the app returns to the
/// foreground (so leaving the app open past midnight still works):
/// - rolls unfinished overdue tasks to today (counting the postponement),
/// - records due auto-renew recurring transactions.
class DailyMaintenance extends ConsumerStatefulWidget {
  const DailyMaintenance({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<DailyMaintenance> createState() => _DailyMaintenanceState();
}

class _DailyMaintenanceState extends ConsumerState<DailyMaintenance> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  Future<void> _run() async {
    try {
      await ref.read(taskRepositoryProvider).rollOverdue();
      await ref.read(financeRepositoryProvider).processDueRecurrings();
      // Google Calendar (at most every 15 minutes, no prompts).
      unawaited(ref.read(googleCalendarProvider.notifier).syncIfDue());
    } catch (e, st) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: st, library: 'daily maintenance'));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

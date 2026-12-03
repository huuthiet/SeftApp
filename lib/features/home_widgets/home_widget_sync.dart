import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Text shown by the Android home-screen widgets (`android/.../widget/`).
/// Pure so it can be tested; the native side only displays these strings.
abstract final class WidgetSnapshot {
  static const maxTasks = 4;
  static const maxHabits = 5;

  static Map<String, String> build({required DateTime now, required List<Task> tasks, required List<Habit> habits}) {
    final t0 = dayOf(now);
    final todayTasks = tasks.where((t) => t.due != null && !dayOf(t.due!).isAfter(t0) && (!t.done || dayOf(t.due!) == t0)).toList();
    final open = todayTasks.where((t) => !t.done).toList()
      ..sort((a, b) {
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        return a.due!.compareTo(b.due!);
      });
    final todayHabits = habits.where((h) => h.active && h.schedule.showOn(now)).toList()
      ..sort((a, b) => (a.doneToday ? 1 : 0).compareTo(b.doneToday ? 1 : 0));
    final done = todayTasks.where((t) => t.done).length + todayHabits.where((h) => h.doneToday).length;
    final total = todayTasks.length + todayHabits.length;

    String taskLine(Task t) => '○  ${t.title}${t.hasTime ? ' · ${formatTime(t.due!)}' : ''}';
    String habitLine(Habit h) {
      if (h.doneToday) return '✓  ${h.name}';
      final progress = h.kind == HabitKind.check ? '' : ' · ${h.value}/${h.target} ${h.unit}';
      return '○  ${h.name}$progress';
    }

    final moreTasks = open.length - maxTasks;
    final moreHabits = todayHabits.length - maxHabits;
    return {
      'day': '${t0.year}-${t0.month.toString().padLeft(2, '0')}-${t0.day.toString().padLeft(2, '0')}',
      'date_label': formatLongDate(now),
      'progress': total == 0 ? 'Chưa có gì cho hôm nay' : '$done/$total hoàn thành',
      'percent': '${total == 0 ? 0 : (done * 100 / total).round()}',
      'tasks': open.isEmpty
          ? (todayTasks.isEmpty ? 'Không có việc hôm nay' : 'Xong hết việc hôm nay 🎉')
          : [...open.take(maxTasks).map(taskLine), if (moreTasks > 0) '+$moreTasks việc nữa'].join('\n'),
      'habits_summary': todayHabits.isEmpty ? '' : '${todayHabits.where((h) => h.doneToday).length}/${todayHabits.length}',
      'habits': todayHabits.isEmpty
          ? 'Hôm nay không có thói quen'
          : [...todayHabits.take(maxHabits).map(habitLine), if (moreHabits > 0) '+$moreHabits thói quen nữa'].join('\n'),
    };
  }
}

/// Keeps the Android home-screen widgets up to date and opens the screen a
/// widget was tapped for (`seftapp://open/<today|tasks|habits|quickadd>`).
class HomeWidgetSync extends ConsumerStatefulWidget {
  const HomeWidgetSync({super.key, required this.child, required this.openRoute, required this.openQuickAdd});
  final Widget child;
  final void Function(String route) openRoute;
  final VoidCallback openQuickAdd;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const providers = ['TodayWidgetProvider', 'HabitsWidgetProvider'];

  @override
  ConsumerState<HomeWidgetSync> createState() => _HomeWidgetSyncState();
}

class _HomeWidgetSyncState extends ConsumerState<HomeWidgetSync> with WidgetsBindingObserver {
  Timer? _debounce;
  StreamSubscription<Uri?>? _clicks;
  String _last = '';

  @override
  void initState() {
    super.initState();
    if (!HomeWidgetSync.supported) return;
    WidgetsBinding.instance.addObserver(this);
    _guard(() async {
      _handle(await HomeWidget.initiallyLaunchedFromHomeWidget());
      _clicks = HomeWidget.widgetClicked.listen(_handle, onError: (Object _) {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _clicks?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app is a good moment to refresh (e.g. after midnight).
    if (state == AppLifecycleState.paused || state == AppLifecycleState.resumed) _schedule();
  }

  void _handle(Uri? uri) {
    if (uri == null || uri.scheme != 'seftapp') return;
    final target = uri.pathSegments.firstOrNull ?? uri.host;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (target) {
        case 'quickadd':
          widget.openRoute('/today');
          // After the route change settles, or the rebuild drops the sheet.
          Future<void>.delayed(const Duration(milliseconds: 400), widget.openQuickAdd);
        case 'today' || 'tasks' || 'habits':
          widget.openRoute('/$target');
      }
    });
    // Resuming onto the same screen draws no new frame by itself, so the
    // callback above would never run (found on a device).
    WidgetsBinding.instance.scheduleFrame();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _sync);
  }

  Future<void> _sync() async {
    if (!mounted) return;
    final tasks = ref.read(tasksProvider).value;
    final habits = ref.read(habitsProvider).value;
    if (tasks == null || habits == null) return;
    final data = WidgetSnapshot.build(now: DateTime.now(), tasks: tasks, habits: habits);
    final key = data.entries.map((e) => '${e.key}=${e.value}').join('|');
    if (key == _last) return;
    await _guard(() async {
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      for (final p in HomeWidgetSync.providers) {
        await HomeWidget.updateWidget(qualifiedAndroidName: 'com.seftapp.seft_app.widget.$p');
      }
      _last = key;
    });
  }

  static Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('Home widget update failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (HomeWidgetSync.supported) {
      ref.listen(tasksProvider, (_, _) => _schedule());
      ref.listen(habitsProvider, (_, _) => _schedule());
    }
    return widget.child;
  }
}

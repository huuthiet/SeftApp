import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../data/db/database.dart';
import '../../data/models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../data/repositories/habit_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/settings.dart';
import '../focus/focus_controller.dart';
import 'reminder_planner.dart';
import 'reminder_service.dart';

/// Buttons on a reminder ("✓ Đã xong" / "+1 cốc" / "Để sau 10 phút"),
/// handled without opening the app.
///
/// Android runs [reminderActionBackground] in a background isolate with its
/// own DB connection; the app picks the change up when it resumes
/// (`ReminderSync`). After every action the reminders are re-planned from
/// the DB, so later reminders for a habit that is now done go quiet.
abstract final class ReminderActions {
  static const done = 'done';
  static const snooze = 'snooze';

  /// Pending "Để sau" reminders (JSON list), merged into every plan.
  static const snoozedKey = 'reminders.snoozed.v1';

  /// Short "Đã ghi" confirmation shown after an action.
  static const feedbackId = 900;

  static List<PlannedReminder> loadSnoozed(SharedPreferences prefs, DateTime now) {
    final raw = prefs.getString(snoozedKey);
    if (raw == null) return const [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          if (PlannedReminder.fromJson(j) case final p? when p.at.isAfter(now)) p,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _saveSnoozed(SharedPreferences prefs, List<PlannedReminder> list) =>
      prefs.setString(snoozedKey, jsonEncode([for (final p in list) p.toJson()]));

  /// Runs [actionId] for the reminder whose route is [payload]. Returns the
  /// confirmation text (null when nothing changed).
  static Future<String?> handle({
    required String actionId,
    required String? payload,
    required AppDatabase db,
    required SharedPreferences prefs,
    DateTime? now,
  }) async {
    final t = now ?? DateTime.now();
    final route = payload ?? '';
    final id = int.tryParse(route.split('/').last.split('?').first);
    if (id == null) return null;
    final isHabit = route.startsWith('/habit/');
    final isTask = route.startsWith('/task/');
    if (!isHabit && !isTask) return null;

    if (isHabit) {
      final habit = (await HabitRepository(db).watchAll().first).where((h) => h.id == id).firstOrNull;
      if (habit == null) return null;
      if (actionId == snooze) return _snooze(prefs, t, _habitSnooze(habit, t, SettingsNotifier.load(prefs).snoozeMinutes));
      if (actionId != done) return null;
      final repo = HabitRepository(db);
      final day = dayOf(t);
      final current = habit.logs[day];
      final before = current == null || current.skipped ? 0 : current.value;
      if (before >= habit.target) return '${habit.name} · đã xong hôm nay';
      final step = habitQuickDone(habit).step;
      final after = step == null ? habit.target : (before + step).clamp(0, habit.target);
      await repo.setValue(habit.id, day, after);
      if (after >= habit.target) return '✓ ${habit.name} · xong hôm nay';
      return '✓ ${habit.name} · $after/${habit.target} ${habit.unit}';
    }

    final task = (await TaskRepository(db).watchAll().first).where((x) => x.id == id).firstOrNull;
    if (task == null) return null;
    if (actionId == snooze) {
      final at = t.add(Duration(minutes: SettingsNotifier.load(prefs).snoozeMinutes));
      return _snooze(
        prefs,
        t,
        PlannedReminder(
          at: at,
          channel: ReminderChannel.tasks,
          title: task.title,
          body: task.due != null && task.hasTime ? 'Nhắc lại · hạn ${formatTime(task.due!)}' : 'Nhắc lại',
          route: route,
          action: ReminderAction.task,
          doneLabel: '✓ Hoàn thành',
        ),
      );
    }
    if (actionId != done) return null;
    if (task.done) return '${task.title} · đã xong';
    final res = await TaskRepository(db).toggleDone(task.id);
    return res.nextDue != null ? '✓ ${task.title} · lần tới ${formatDue(res.nextDue!, hasTime: task.hasTime)}' : '✓ Đã hoàn thành ${task.title}';
  }

  static PlannedReminder _habitSnooze(Habit h, DateTime now, int minutes) {
    final day = h.logs[dayOf(now)];
    final value = day == null || day.skipped ? 0 : day.value;
    return PlannedReminder(
      at: now.add(Duration(minutes: minutes)),
      channel: ReminderChannel.habits,
      title: h.name,
      body: value > 0 ? 'Nhắc lại · đã làm $value/${h.target} ${h.unit}' : 'Nhắc lại',
      route: '/habit/${h.id}',
      action: ReminderAction.habit,
      doneLabel: habitQuickDone(h).label,
    );
  }

  static Future<String?> _snooze(SharedPreferences prefs, DateTime now, PlannedReminder p) async {
    // One pending snooze per habit / task: the newest wins.
    final list = [...loadSnoozed(prefs, now).where((x) => x.route != p.route), p];
    await _saveSnoozed(prefs, list);
    return null;
  }

  /// The full plan from what is stored (DB + preferences). Used where no
  /// Riverpod scope exists (background isolate).
  static Future<List<PlannedReminder>> planFromStore(AppDatabase db, SharedPreferences prefs, DateTime now) async {
    final settings = SettingsNotifier.load(prefs);
    var focus = const FocusState();
    final raw = prefs.getString(FocusController.storageKey);
    if (raw != null) {
      try {
        focus = FocusState.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
      } catch (_) {}
    }
    return ReminderPlanner.plan(
      now: now,
      settings: settings,
      tasks: await TaskRepository(db).watchAll().first,
      habits: await HabitRepository(db).watchAll().first,
      recurrings: await FinanceRepository(db).watchRecurrings().first,
      focusEndsAt: focus.running ? focus.endsAt : null,
      focusTitle: focus.phase == FocusPhase.rest ? 'Hết giờ nghỉ' : 'Hết phiên tập trung',
      snoozed: loadSnoozed(prefs, now),
    );
  }
}

/// Entry point for notification buttons tapped while the app is closed or
/// in the background (Android: separate isolate; iOS: background launch).
@pragma('vm:entry-point')
Future<void> reminderActionBackground(NotificationResponse r) async {
  final actionId = r.actionId;
  if (actionId == null || actionId.isEmpty) return;
  DartPluginRegistrant.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase();
  final service = ReminderService();
  try {
    final note = await ReminderActions.handle(actionId: actionId, payload: r.payload, db: db, prefs: prefs);
    final settings = SettingsNotifier.load(prefs);
    await service.apply(await ReminderActions.planFromStore(db, prefs, DateTime.now()), sound: settings.reminderSound, snoozeMinutes: settings.snoozeMinutes);
    if (note != null) await service.showFeedback(note);
  } catch (e) {
    debugPrint('Reminder action failed: $e');
  } finally {
    await db.close();
  }
}

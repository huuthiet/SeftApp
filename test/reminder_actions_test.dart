import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/utils/dates.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/repositories/habit_repository.dart';
import 'package:seft_app/data/repositories/task_repository.dart';
import 'package:seft_app/features/reminders/reminder_actions.dart';
import 'package:seft_app/features/reminders/reminder_planner.dart';
import 'package:seft_app/features/reminders/reminder_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _settings = '{"notificationsEnabled":true,"dailyDigest":false,"reviewReminder":false,"billReminders":false,"snoozeMinutes":15}';

Habit _habit({int target = 1, String unit = '', DaySlots slots = const DaySlots.once()}) => Habit(
      id: 7,
      name: 'Uống nước',
      iconKey: 'water',
      icon: Icons.water_drop,
      target: target,
      unit: unit,
      createdAt: DateTime(2026, 1, 1),
      logs: const {},
      value: 0,
      streak: 0,
      bestStreak: 0,
      week: const [],
      schedule: const HabitSchedule.daily(),
      slots: slots,
    );

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('button label ("done" step)', () {
    test('yes/no habit: whole day', () {
      expect(habitQuickDone(_habit()), (step: null, label: '✓ Đã xong'));
    });
    test('count habit: +1 unit', () {
      expect(habitQuickDone(_habit(target: 8, unit: 'cốc')), (step: 1, label: '✓ +1 cốc'));
    });
    test('several times a day: one slot share', () {
      expect(habitQuickDone(_habit(target: 4, unit: 'lần', slots: const DaySlots.at([480, 720, 960, 1200]))), (step: 1, label: '✓ Xong lần này'));
      expect(habitQuickDone(_habit(target: 2000, unit: 'ml', slots: const DaySlots.at([480, 720, 960, 1200]))).step, 500);
    });
  });

  group('notification look', () {
    PlannedReminder p(ReminderAction a, String? label) =>
        PlannedReminder(at: DateTime(2026, 12, 3, 9), channel: ReminderChannel.habits, title: 'Uống nước', body: 'Đến giờ', route: '/habit/7', action: a, doneLabel: label);

    test('habit reminders carry "done" and "snooze" buttons', () {
      final d = ReminderService.details(p(ReminderAction.habit, '✓ +1 cốc'), sound: true, snoozeMinutes: 10).android!;
      expect(d.actions!.map((a) => (a.id, a.title)), [('done', '✓ +1 cốc'), ('snooze', 'Để sau 10 phút')]);
      expect(d.actions!.every((a) => !a.showsUserInterface), isTrue, reason: 'handled without opening the app');
      expect(d.importance, Importance.high);
      expect(d.playSound, isTrue);
      expect(d.channelId, 'habits_v2');
      expect(ReminderService.details(p(ReminderAction.habit, 'x'), sound: true, snoozeMinutes: 10).iOS!.categoryIdentifier, 'habit');
    });

    test('silent setting uses the quiet channel', () {
      final d = ReminderService.details(p(ReminderAction.habit, 'x'), sound: false, snoozeMinutes: 10).android!;
      expect(d.channelId, 'habits_quiet');
      expect(d.playSound, isFalse);
      expect(d.enableVibration, isFalse);
    });

    test('no buttons on info reminders', () {
      final d = ReminderService.details(p(ReminderAction.none, null), sound: true, snoozeMinutes: 10);
      expect(d.android!.actions, isEmpty);
      expect(d.iOS!.categoryIdentifier, isNull);
    });
  });

  group('handling a button (background)', () {
    late AppDatabase db;
    late SharedPreferences prefs;
    // Today at 09:01: habits created in the test are dated today, and the
    // planner skips days before a habit existed.
    final d = DateTime.now();
    final now = DateTime(d.year, d.month, d.day, 9, 1);

    setUp(() async {
      db = AppDatabase(executor: DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
      SharedPreferences.setMockInitialValues({'settings.v1': _settings});
      prefs = await SharedPreferences.getInstance();
    });
    tearDown(() => db.close());

    Future<int?> value(int id) async => (await HabitRepository(db).watchAll().first).firstWhere((h) => h.id == id).logs[dayOf(now)]?.value;

    test('"✓ Đã xong" completes a yes/no habit for the day', () async {
      final id = await HabitRepository(db).add(name: 'Thiền', reminderMinutes: 9 * 60);
      final note = await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now);
      expect(await value(id), 1);
      expect(note, '✓ Thiền · xong hôm nay');
    });

    test('"+1 cốc" adds one; the last one completes; more does nothing', () async {
      final id = await HabitRepository(db).add(name: 'Uống nước', target: 2, unit: 'cốc', reminderMinutes: 9 * 60);
      expect(await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now), '✓ Uống nước · 1/2 cốc');
      expect(await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now), '✓ Uống nước · xong hôm nay');
      expect(await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now), 'Uống nước · đã xong hôm nay');
      expect(await value(id), 2);
    });

    test('done on a slot reminder silences the slots already covered', () async {
      final id = await HabitRepository(db).add(name: 'Uống nước', target: 3, unit: 'lần', slots: const DaySlots.at([9 * 60 + 30, 12 * 60, 15 * 60]));
      var plan = await ReminderActions.planFromStore(db, prefs, now);
      expect(plan.where((p) => p.route == '/habit/$id' && dayOf(p.at) == dayOf(now)), hasLength(3));
      await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now);
      plan = await ReminderActions.planFromStore(db, prefs, now);
      final today = plan.where((p) => p.route == '/habit/$id' && dayOf(p.at) == dayOf(now)).toList();
      expect(today.map((p) => p.at.hour), [12, 15], reason: '1/3 done: the 09:30 slot is covered');
      expect(today.first.doneLabel, '✓ Xong lần này');
    });

    test('"Để sau" asks again after the chosen minutes, until done', () async {
      final id = await HabitRepository(db).add(name: 'Đi bộ', reminderMinutes: 9 * 60);
      await ReminderActions.handle(actionId: 'snooze', payload: '/habit/$id', db: db, prefs: prefs, now: now);
      var plan = await ReminderActions.planFromStore(db, prefs, now);
      final again = plan.where((p) => p.route == '/habit/$id' && p.at == now.add(const Duration(minutes: 15)));
      expect(again, hasLength(1));
      expect(again.single.doneLabel, '✓ Đã xong');
      // Snoozing twice keeps one.
      await ReminderActions.handle(actionId: 'snooze', payload: '/habit/$id', db: db, prefs: prefs, now: now);
      expect(ReminderActions.loadSnoozed(prefs, now), hasLength(1));
      // Done → the snoozed one goes quiet.
      await ReminderActions.handle(actionId: 'done', payload: '/habit/$id', db: db, prefs: prefs, now: now);
      plan = await ReminderActions.planFromStore(db, prefs, now);
      expect(plan.where((p) => p.route == '/habit/$id' && dayOf(p.at) == dayOf(now)), isEmpty);
    });

    test('"✓ Hoàn thành" completes a task; snooze works for tasks', () async {
      final repo = TaskRepository(db);
      final id = await repo.add(title: 'Gọi khách', due: DateTime(now.year, now.month, now.day, 9, 30), hasTime: true);
      await ReminderActions.handle(actionId: 'snooze', payload: '/task/$id', db: db, prefs: prefs, now: now);
      var plan = await ReminderActions.planFromStore(db, prefs, now);
      expect(plan.where((p) => p.route == '/task/$id').map((p) => p.action), everyElement(ReminderAction.task));
      expect(plan.where((p) => p.route == '/task/$id'), hasLength(2), reason: 'at 09:30 + snoozed at 09:16');
      final note = await ReminderActions.handle(actionId: 'done', payload: '/task/$id', db: db, prefs: prefs, now: now);
      expect(note, '✓ Đã hoàn thành Gọi khách');
      expect((await repo.byId(id))!.done, isTrue);
      plan = await ReminderActions.planFromStore(db, prefs, now);
      expect(plan.where((p) => p.route == '/task/$id'), isEmpty);
    });

    test('unknown payloads are ignored', () async {
      expect(await ReminderActions.handle(actionId: 'done', payload: '/finance/recurring', db: db, prefs: prefs, now: now), isNull);
      expect(await ReminderActions.handle(actionId: 'done', payload: '/habit/999', db: db, prefs: prefs, now: now), isNull);
      expect(await ReminderActions.handle(actionId: 'done', payload: null, db: db, prefs: prefs, now: now), isNull);
    });
  });
}

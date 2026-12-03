import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/core/utils/dates.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/repositories/finance_repository.dart';
import 'package:seft_app/data/repositories/habit_repository.dart';
import 'package:seft_app/data/repositories/task_repository.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(executor: NativeDatabase.memory());
  });
  tearDown(() => db.close());

  group('seed', () {
    test('creates default accounts and categories', () async {
      expect(await db.select(db.accounts).get(), hasLength(4));
      final cats = await db.select(db.categories).get();
      expect(cats.where((c) => !c.isIncome), isNotEmpty);
      expect(cats.where((c) => c.isIncome), isNotEmpty);
      expect(await db.select(db.tasks).get(), isEmpty); // no demo data by default
    });

    test('demo data seeds without errors', () async {
      final demo = AppDatabase(executor: NativeDatabase.memory(), seedDemoData: true);
      addTearDown(demo.close);
      expect(await demo.select(demo.tasks).get(), isNotEmpty);
      expect(await demo.select(demo.habitLogs).get(), isNotEmpty);
      expect(await demo.select(demo.recurrings).get(), hasLength(3));
    });
  });

  group('TaskRepository', () {
    late TaskRepository repo;
    setUp(() => repo = TaskRepository(db));

    test('add, toggle, delete', () async {
      final id = await repo.add(title: 'Mua sữa', tags: const ['nhà'], priority: Priority.p2);
      var t = (await repo.byId(id))!;
      expect(t.title, 'Mua sữa');
      expect(t.tags, ['nhà']);
      expect(t.priority, Priority.p2);
      expect(t.done, isFalse);

      await repo.toggleDone(id);
      expect((await repo.byId(id))!.done, isTrue);
      await repo.toggleDone(id);
      expect((await repo.byId(id))!.done, isFalse);

      await repo.delete(id);
      expect(await repo.byId(id), isNull);
    });

    test('step clamps measured progress', () async {
      final id = await repo.add(title: 'Đọc', measure: const Measure(current: 18, target: 20, unit: 'trang'));
      await repo.step(id, 5);
      expect((await repo.byId(id))!.measure!.current, 20);
      await repo.step(id, -30);
      expect((await repo.byId(id))!.measure!.current, 0);
    });

    test('snooze overdue task moves it to tomorrow, keeps time, counts', () async {
      final yesterday17 = addDays(today(), -1).add(const Duration(hours: 17));
      final id = await repo.add(title: 'Báo cáo', due: yesterday17, hasTime: true);
      await repo.snooze(id);
      final t = (await repo.byId(id))!;
      expect(t.due, addDays(today(), 1).add(const Duration(hours: 17)));
      expect(t.postponedCount, 1);
    });

    test('watchAll emits updates', () async {
      final stream = repo.watchAll();
      expect(await stream.first, isEmpty);
      await repo.add(title: 'A');
      expect((await stream.first).map((t) => t.title), ['A']);
    });

    test('subtasks are nested under their parent, not listed at top level', () async {
      final p = await repo.add(title: 'Chuẩn bị chuyến đi');
      final s1 = await repo.addSubtask(p, 'Đặt vé');
      await repo.addSubtask(p, 'Xếp đồ');
      await repo.toggleDone(s1);
      final all = await repo.watchAll().first;
      expect(all.map((t) => t.title), ['Chuẩn bị chuyến đi']);
      expect(all.single.subtasks.map((s) => s.title), ['Đặt vé', 'Xếp đồ']);
      expect(all.single.subtasksDone, 1);
    });

    test('completing a recurring task spawns the next occurrence; undo reverts', () async {
      final due = today().add(const Duration(hours: 7));
      final id = await repo.add(title: 'Uống thuốc', due: due, hasTime: true, recurrence: 'daily',
          measure: const Measure(current: 2, target: 3, unit: 'viên'));
      await repo.addSubtask(id, 'Sáng');

      final res = await repo.toggleDone(id);
      expect(res.nextId, isNotNull);
      final next = (await repo.byId(res.nextId!))!;
      expect(next.due, addDays(today(), 1).add(const Duration(hours: 7)));
      expect(next.recurrence, 'daily');
      expect(next.done, isFalse);
      expect(next.measure!.current, 0);
      expect(next.subtasks.single.title, 'Sáng');
      final old = (await repo.byId(id))!;
      expect(old.done, isTrue);
      expect(old.recurrence, isNull); // rule moved to the new occurrence

      await repo.undoComplete(id, res);
      expect(await repo.byId(res.nextId!), isNull);
      final restored = (await repo.byId(id))!;
      expect(restored.done, isFalse);
      expect(restored.recurrence, 'daily');
    });

    test('rollOverdue moves unfinished overdue tasks to today once', () async {
      final a = await repo.add(title: 'Quá hạn', due: addDays(today(), -3).add(const Duration(hours: 9)), hasTime: true);
      final b = await repo.add(title: 'Đã xong', due: addDays(today(), -2));
      await repo.toggleDone(b);
      await repo.add(title: 'Mai', due: addDays(today(), 1));

      expect(await repo.rollOverdue(), 1);
      expect(await repo.rollOverdue(), 0); // idempotent within the day
      final t = (await repo.byId(a))!;
      expect(t.due, today().add(const Duration(hours: 9)));
      expect(t.postponedCount, 1);
      expect((await repo.byId(b))!.due, addDays(today(), -2)); // done tasks untouched
    });

    test('snoozeTo counts postponement only when moving later', () async {
      final id = await repo.add(title: 'X', due: today());
      await repo.snoozeTo(id, addDays(today(), 7));
      expect((await repo.byId(id))!.postponedCount, 1);
      await repo.snoozeTo(id, today());
      expect((await repo.byId(id))!.postponedCount, 1);
      final inbox = await repo.add(title: 'Inbox');
      await repo.snoozeTo(inbox, today()); // scheduling an inbox item is not a postponement
      expect((await repo.byId(inbox))!.postponedCount, 0);
    });

    test('edit fields', () async {
      final id = await repo.add(title: 'Cũ');
      await repo.rename(id, 'Mới');
      await repo.setNote(id, 'ghi chú');
      await repo.setDue(id, DateTime(2026, 12, 24, 19, 30), hasTime: true);
      await repo.setPriority(id, Priority.p1);
      await repo.setTags(id, ['nhà', 'lễ']);
      var t = (await repo.byId(id))!;
      expect([t.title, t.note, t.due, t.hasTime, t.priority, t.tags],
          ['Mới', 'ghi chú', DateTime(2026, 12, 24, 19, 30), true, Priority.p1, ['nhà', 'lễ']]);
      await repo.setDue(id, null);
      await repo.setNote(id, '  ');
      t = (await repo.byId(id))!;
      expect(t.due, isNull);
      expect(t.hasTime, isFalse);
      expect(t.note, isNull);
    });

    test('delete with subtasks, then restore', () async {
      final p = await repo.add(title: 'Cha', tags: const ['a']);
      await repo.addSubtask(p, 'Con');
      final snap = await repo.delete(p);
      expect(await db.select(db.tasks).get(), isEmpty); // cascade
      await repo.restore(snap!);
      final t = (await repo.byId(p))!;
      expect(t.tags, ['a']);
      expect(t.subtasks.single.title, 'Con');
    });
  });

  group('HabitRepository', () {
    late HabitRepository repo;
    setUp(() => repo = HabitRepository(db));

    test('toggle today completes and clears', () async {
      final id = await repo.add(name: 'Uống nước', iconKey: 'water', target: 8, unit: 'ly');
      await repo.toggle(id);
      var h = (await repo.watchAll().first).single;
      expect(h.doneToday, isTrue);
      expect(h.value, 8);
      await repo.toggle(id);
      h = (await repo.watchAll().first).single;
      expect(h.doneToday, isFalse);
    });

    test('streak from logs, skip keeps it', () async {
      final id = await repo.add(name: 'Đọc sách');
      // make the habit old enough
      await (db.update(db.habits)..where((x) => x.id.equals(id)))
          .write(HabitsCompanion(createdAt: Value(addDays(today(), -10))));
      await repo.setValue(id, addDays(today(), -3), 1);
      await repo.skip(id, addDays(today(), -2), note: 'ốm');
      await repo.setValue(id, addDays(today(), -1), 1);
      final h = (await repo.watchAll().first).single;
      expect(h.streak, 2);
      expect(h.logs[dayOf(addDays(today(), -2))]!.skipped, isTrue);
    });

    test('increment for partial progress; skip then increment replaces skip', () async {
      final id = await repo.add(name: 'Uống nước', target: 8, unit: 'ly');
      await repo.increment(id, today(), 3);
      await repo.increment(id, today(), 2);
      var h = (await repo.watchAll().first).single;
      expect(h.value, 5);
      expect(h.doneToday, isFalse);
      await repo.increment(id, today(), -10);
      h = (await repo.watchAll().first).single;
      expect(h.value, 0);
      await repo.skip(id, today(), note: 'đi xa');
      await repo.increment(id, today(), 8);
      h = (await repo.watchAll().first).single;
      expect(h.doneToday, isTrue);
    });

    test('add / update with schedule and kind', () async {
      final id = await repo.add(name: 'Gym', iconKey: 'activity', target: 45, unit: 'phút', schedule: const HabitSchedule.weekdays({1, 3, 5}));
      var h = (await repo.watchAll().first).single;
      expect(h.kind, HabitKind.duration);
      expect(h.schedule.label(), 'T2, T4, T6');
      await repo.update(id, name: 'Gym 2', iconKey: 'run', target: 1, unit: '', schedule: const HabitSchedule.timesPerWeek(3));
      h = (await repo.watchAll().first).single;
      expect([h.name, h.iconKey, h.kind, h.streakUnit], ['Gym 2', 'run', HabitKind.check, 'tuần']);
    });

    test('pause then resume back-fills skipped days and keeps the streak', () async {
      final id = await repo.add(name: 'Thiền');
      await (db.update(db.habits)..where((x) => x.id.equals(id)))
          .write(HabitsCompanion(createdAt: Value(addDays(today(), -20))));
      for (var i = 10; i >= 6; i--) {
        await repo.setValue(id, addDays(today(), -i), 1);
      }
      // paused 5 days ago
      await repo.pause(id);
      await (db.update(db.habits)..where((x) => x.id.equals(id)))
          .write(HabitsCompanion(pausedAt: Value(addDays(today(), -5))));
      var h = (await repo.watchAll().first).single;
      expect(h.paused, isTrue);
      expect(h.active, isFalse);

      await repo.resume(id);
      h = (await repo.watchAll().first).single;
      expect(h.paused, isFalse);
      expect(h.logs[addDays(today(), -1)]!.note, 'tạm dừng');
      expect(h.logs[today()], isNull); // today is left for the user
      expect(h.streak, 5);
    });

    test('archive hides from findByName; delete removes logs', () async {
      final id = await repo.add(name: 'Đọc sách');
      await repo.setValue(id, today(), 1);
      await repo.setArchived(id, true);
      expect(await repo.findByName('đọc'), isNull);
      expect((await repo.watchAll().first).single.archived, isTrue);
      await repo.delete(id);
      expect(await db.select(db.habitLogs).get(), isEmpty);
    });

    test('findByName is case-insensitive', () async {
      final id = await repo.add(name: 'Đọc sách');
      expect(await repo.findByName('đọc SÁCH'), id);
      expect(await repo.findByName('chạy bộ'), isNull);
    });
  });

  group('FinanceRepository', () {
    late FinanceRepository repo;
    setUp(() => repo = FinanceRepository(db));

    test('addTxn updates account balance and month summary', () async {
      await repo.addTxn(amount: -45000, note: 'ăn trưa');
      await repo.addTxn(amount: 1000000, note: 'lương');
      final accounts = await repo.watchAccounts().first;
      expect(accounts.first.balance, 955000); // default account = first
      final s = await repo.watchMonthSummary(DateTime.now()).first;
      expect(s.income, 1000000);
      expect(s.expense, -45000);
      expect(await repo.watchSpentOn(DateTime.now()).first, 45000);
    });

    test('guesses category from keywords', () async {
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Ăn uống'))).getSingle()).id;
      final other = (await (db.select(db.categories)..where((c) => c.name.equals('Khác'))).getSingle()).id;
      expect(await repo.guessCategory('phở bò', isIncome: false), food);
      expect(await repo.guessCategory('linh tinh', isIncome: false), other);
    });

    test('budgets reflect spending in category', () async {
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Ăn uống'))).getSingle()).id;
      await (db.update(db.categories)..where((c) => c.id.equals(food))).write(const CategoriesCompanion(monthlyBudget: Value(1000000)));
      await repo.addTxn(amount: -300000, note: 'cơm', categoryId: food);
      final b = (await repo.watchBudgets(DateTime.now()).first).single;
      expect(b.used, 300000);
      expect(b.limit, 1000000);
    });

    test('payBill records expense and advances due date by a month', () async {
      final acc = (await db.select(db.accounts).get()).first.id;
      final due = DateTime(2026, 1, 31);
      final id = await db.into(db.recurrings).insert(RecurringsCompanion.insert(name: 'Netflix', amount: -260000, accountId: Value(acc), nextDue: due));
      await repo.payBill(id);
      final r = await (db.select(db.recurrings)..where((x) => x.id.equals(id))).getSingle();
      expect(r.nextDue, DateTime(2026, 2, 28)); // clamped
      final txns = await db.select(db.transactions).get();
      expect(txns.single.amount, -260000);
      expect(txns.single.recurringId, id);
    });
  });
}

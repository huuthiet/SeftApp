import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/core/utils/dates.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/finance_period.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/repositories/finance_repository.dart';
import 'package:seft_app/data/repositories/habit_repository.dart';
import 'package:seft_app/data/repositories/note_repository.dart';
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

  group('TaskRepository · cancel & multi-complete', () {
    late TaskRepository repo;
    setUp(() => repo = TaskRepository(db));

    test('cancelled tasks leave the active list and can be restored', () async {
      final id = await repo.add(title: 'Đi tập Gym', due: today().subtract(const Duration(days: 3)));
      await repo.cancel(id);
      expect(await repo.watchAll().first, isEmpty);
      final cancelled = await repo.watchCancelled().first;
      expect(cancelled.single.title, 'Đi tập Gym');
      expect(cancelled.single.cancelled, isTrue);

      // Not rolled over while cancelled.
      expect(await repo.rollOverdue(), 0);

      // Restoring moves an old due date to today (not overdue again).
      await repo.uncancel(id);
      final back = (await repo.watchAll().first).single;
      expect(back.cancelled, isFalse);
      expect(back.due, today());
      expect(await repo.watchCancelled().first, isEmpty);
    });

    test('undoCancel keeps the due date', () async {
      final due = today().add(const Duration(days: 2));
      final id = await repo.add(title: 'Họp', due: due);
      await repo.cancelAll([id]);
      await repo.undoCancel([id]);
      expect((await repo.watchAll().first).single.due, due);
    });

    test('completeAll completes several tasks and can be undone', () async {
      final a = await repo.add(title: 'A');
      final b = await repo.add(title: 'B', recurrence: 'daily', due: today());
      final c = await repo.add(title: 'C');
      await repo.toggleDone(c); // already done: skipped
      final res = await repo.completeAll([a, b, c]);
      expect(res.map((r) => r.$1), [a, b]);
      var all = await repo.watchAll().first;
      expect(all.where((t) => t.done).map((t) => t.title).toSet(), {'A', 'B', 'C'});
      expect(all.where((t) => !t.done).single.title, 'B'); // next occurrence

      await repo.undoCompleteAll(res);
      all = await repo.watchAll().first;
      expect(all.where((t) => !t.done).map((t) => t.title).toList()..sort(), ['A', 'B']);
      expect(all, hasLength(3));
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
      expect(await repo.findByName('doc sach'), id); // without diacritics
    });
  });

  group('FinanceRepository', () {
    late FinanceRepository repo;
    setUp(() => repo = FinanceRepository(db));

    test('totals and lists for a year, several months and everything (video _11)', () async {
      await repo.addTxn(amount: -100000, note: 'a', at: DateTime(2025, 12, 20));
      await repo.addTxn(amount: -200000, note: 'b', at: DateTime(2026, 3, 5));
      await repo.addTxn(amount: -300000, note: 'c', at: DateTime(2026, 6, 30, 23));
      await repo.addTxn(amount: 5000000, note: 'lương', at: DateTime(2026, 7, 1));

      Future<(int, int)> sum(FinancePeriod p) async {
        final s = await repo.watchSummaryBetween(p.from, p.to).first;
        return (s.income, s.expense);
      }

      expect(await sum(FinancePeriod.year(2026)), (5000000, -500000));
      expect(await sum(FinancePeriod.months(DateTime(2026, 3), DateTime(2026, 6))), (0, -500000));
      expect(await sum(FinancePeriod.all), (5000000, -600000));
      final p = FinancePeriod.months(DateTime(2025, 12), DateTime(2026, 3));
      final txns = await repo.watchTxns(from: p.from, to: p.to).first;
      expect(txns.map((t) => t.note), ['b', 'a']);
    });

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

    Future<int> accountId(String name) async => (await (db.select(db.accounts)..where((a) => a.name.equals(name))).getSingle()).id;
    Future<int> categoryId(String name) async => (await (db.select(db.categories)..where((c) => c.name.equals(name))).getSingle()).id;

    test('transfers move balances but are not income/expense', () async {
      final bank = await accountId('Ngân hàng'), cash = await accountId('Tiền mặt');
      await repo.addTxn(amount: 2000000, note: 'lương', accountId: bank);
      final tid = await repo.addTransfer(fromAccountId: bank, toAccountId: cash, amount: 500000, note: 'rút tiền');

      final acc = {for (final a in await repo.watchAccounts().first) a.name: a.balance};
      expect(acc['Ngân hàng'], 1500000);
      expect(acc['Tiền mặt'], 500000);

      final s = await repo.watchMonthSummary(DateTime.now()).first;
      expect([s.income, s.expense], [2000000, 0]);
      expect(await repo.watchSpentOn(DateTime.now()).first, 0);
      expect(await repo.watchCategoryTotals(DateTime.now()).first, isEmpty);

      final legs = await (db.select(db.transactions)..where((t) => t.transferId.equals(tid))).get();
      expect(legs.map((l) => l.amount).toSet(), {-500000, 500000});
      // Listed once, as "from → to".
      final listed = (await repo.watchTxns().first).where((t) => t.isTransfer).toList();
      expect(listed, hasLength(1));
      expect(listed.single.account, 'Ngân hàng → Tiền mặt');
      expect((await repo.transferPeer(listed.single))!.amount, 500000);
    });

    test('updateTransfer and deleteTxn remove both legs; restore brings them back', () async {
      final bank = await accountId('Ngân hàng'), cash = await accountId('Tiền mặt'), wallet = await accountId('Ví điện tử');
      final tid = await repo.addTransfer(fromAccountId: bank, toAccountId: cash, amount: 100000);
      final newTid = await repo.updateTransfer(tid, fromAccountId: bank, toAccountId: wallet, amount: 300000, at: DateTime.now());
      var rows = await db.select(db.transactions).get();
      expect(rows, hasLength(2));
      expect(rows.every((r) => r.transferId == newTid), isTrue);

      final deleted = await repo.deleteTxn(rows.first.id);
      expect(deleted.rows, hasLength(2));
      expect(await db.select(db.transactions).get(), isEmpty);
      await repo.restoreTxns(deleted);
      rows = await db.select(db.transactions).get();
      expect(rows, hasLength(2));
      expect({for (final a in await repo.watchAccounts().first) a.name: a.balance}['Ví điện tử'], 300000);
    });

    test('transfer to the same account is rejected', () async {
      final bank = await accountId('Ngân hàng');
      expect(() => repo.addTransfer(fromAccountId: bank, toAccountId: bank, amount: 1), throwsArgumentError);
    });

    test('updateTxn and category totals by month', () async {
      final food = await categoryId('Ăn uống'), coffee = await categoryId('Cà phê & giải trí');
      final id = await repo.addTxn(amount: -50000, note: 'phở', categoryId: food);
      await repo.addTxn(amount: -30000, note: 'cà phê', categoryId: coffee);
      await repo.addTxn(amount: -70000, note: 'cơm', categoryId: food, at: DateTime.now().subtract(const Duration(days: 45)));
      var totals = await repo.watchCategoryTotals(DateTime.now()).first;
      expect(totals.map((t) => (t.name, t.total)), [('Ăn uống', 50000), ('Cà phê & giải trí', 30000)]);

      final t = (await repo.txnById(id))!;
      await repo.updateTxn(id, amount: -10000, accountId: t.accountId!, categoryId: coffee, note: 'trà', at: t.at);
      totals = await repo.watchCategoryTotals(DateTime.now()).first;
      expect(totals.single.total, 40000);
      expect((await repo.txnById(id))!.note, 'trà');
    });

    test('accounts: add, reconcile current balance, archive, delete only when unused', () async {
      final id = await repo.addAccount('Techcombank', initialBalance: 1000000);
      await repo.addTxn(amount: -200000, accountId: id);
      await repo.setCurrentBalance(id, 750000);
      var a = (await repo.watchAccounts().first).firstWhere((x) => x.id == id);
      expect(a.balance, 750000);
      expect(a.initialBalance, 950000);
      expect(await repo.deleteAccount(id), isFalse); // has transactions
      await repo.setAccountArchived(id, true);
      expect((await repo.watchAccounts().first).any((x) => x.id == id), isFalse);
      expect((await repo.watchAccounts(includeArchived: true).first).firstWhere((x) => x.id == id).archived, isTrue);

      final empty = await repo.addAccount('Trống');
      expect(await repo.deleteAccount(empty), isTrue);
    });

    test('categories: add with keywords, budget, delete un-categorises transactions', () async {
      final id = await repo.addCategory(name: 'Thú cưng', isIncome: false, iconKey: 'pet', colorIndex: 3, monthlyBudget: 500000, keywords: 'Mèo, chó ,  pate');
      expect(await repo.guessCategory('mua pate cho mèo', isIncome: false), id);
      final cat = (await repo.watchCategories().first).firstWhere((c) => c.id == id);
      expect([cat.keywords, cat.colorIndex, cat.monthlyBudget], ['mèo,chó,pate', 3, 500000]);
      await repo.setBudget(id, 0);
      expect((await repo.watchCategories().first).firstWhere((c) => c.id == id).monthlyBudget, isNull);

      final tx = await repo.addTxn(amount: -100000, note: 'pate', categoryId: id);
      await repo.deleteCategory(id);
      expect((await repo.txnById(tx))!.categoryId, isNull);
      final totals = await repo.watchCategoryTotals(DateTime.now()).first;
      expect(totals.single.name, 'Chưa phân loại');
    });

    test('keyword matching is whole-word and Unicode-aware', () {
      expect(FinanceRepository.containsWord('ăn trưa', 'ăn'), isTrue);
      expect(FinanceRepository.containsWord('bánh mì', 'ăn'), isFalse); // inside "bánh"
      expect(FinanceRepository.containsWord('grab về nhà', 'grab'), isTrue);
      expect(FinanceRepository.containsWord('nước', 'nước'), isTrue);
      expect(FinanceRepository.containsWord('nướcmía', 'nước'), isFalse);
    });

    test('auto-renew recurrings catch up every missed occurrence', () async {
      final now = DateTime(2026, 12, 3);
      final id = await repo.addRecurring(name: 'Netflix', amount: -260000, nextDue: DateTime(2026, 10, 5), autoRenew: true);
      await repo.addRecurring(name: 'Tiền nhà', amount: -5000000, nextDue: DateTime(2026, 11, 1)); // manual: untouched

      expect(await repo.processDueRecurrings(now: now), 2); // Oct 5, Nov 5
      expect(await repo.processDueRecurrings(now: now), 0); // idempotent
      final r = (await repo.watchRecurrings().first).firstWhere((x) => x.id == id);
      expect(r.nextDue, DateTime(2026, 12, 5));
      final txns = await (db.select(db.transactions)..where((t) => t.recurringId.equals(id))).get();
      expect(txns.map((t) => t.at.month).toList()..sort(), [10, 11]);
    });

    test('skipOccurrence advances without a transaction; weekly frequency', () async {
      final id = await repo.addRecurring(name: 'Đi chợ', amount: -300000, nextDue: DateTime(2026, 12, 3), frequency: RecurringFrequency.weekly);
      await repo.skipOccurrence(id);
      expect((await repo.watchRecurrings().first).single.nextDue, DateTime(2026, 12, 10));
      expect(await db.select(db.transactions).get(), isEmpty);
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

  group('NoteRepository', () {
    late NoteRepository repo;
    setUp(() => repo = NoteRepository(db));

    test('add, update, title & preview', () async {
      final id = await repo.add('  Ý tưởng app\nGhi chép giọng nói\n');
      var n = (await repo.byId(id))!;
      expect([n.title, n.preview, n.pinned], ['Ý tưởng app', 'Ghi chép giọng nói', false]);
      await repo.update(id, 'Mới');
      n = (await repo.byId(id))!;
      expect([n.body, n.preview], ['Mới', '']);
      expect(n.updatedAt.isBefore(n.createdAt), isFalse);
    });

    test('pinned first, then most recently edited', () async {
      final a = await repo.add('A');
      final b = await repo.add('B');
      final c = await repo.add('C');
      await repo.setPinned(a, true);
      // Make B the most recently edited (timestamps have second precision).
      await (db.update(db.notes)..where((n) => n.id.equals(b))).write(NotesCompanion(updatedAt: Value(DateTime(2030))));
      expect((await repo.watchAll().first).map((n) => n.id), [a, b, c]);
    });

    test('delete returns the row and restore brings it back', () async {
      final id = await repo.add('Xoá tôi');
      final row = await repo.delete(id);
      expect(await repo.byId(id), isNull);
      await repo.restore(row!);
      expect((await repo.byId(id))!.body, 'Xoá tôi');
      expect(await repo.delete(999), isNull);
    });
  });
}

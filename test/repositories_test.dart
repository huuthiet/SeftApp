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

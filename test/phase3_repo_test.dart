import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/core/utils/dates.dart';
import 'package:seft_app/core/utils/format.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/phase3.dart';
import 'package:seft_app/data/repositories/phase3_repository.dart';

void main() {
  late AppDatabase db;
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(executor: NativeDatabase.memory());
  });
  tearDown(() => db.close());

  test('parseMoney understands k / tr / dots', () {
    expect(['80000', '80.000', '80k', '1,5tr', '2 triệu', '', 'abc'].map(parseMoney), [80000, 80000, 80000, 1500000, 2000000, 0, 0]);
  });

  test('vehicle log records an expense in "Đi lại"; deleting removes it', () async {
    final repo = VehicleRepository(db);
    final v = await repo.addVehicle('Vision');
    await repo.addLog(vehicleId: v, kind: 'fuel', day: DateTime(2026, 12, 3), cost: 80000, odometer: 12000, liters: 3.5);
    final log = (await repo.watchLogs(v).first).single;
    final txn = await (db.select(db.transactions)..where((t) => t.id.equals(log.txnId!))).getSingle();
    final cat = await (db.select(db.categories)..where((c) => c.id.equals(txn.categoryId!))).getSingle();
    expect([txn.amount, cat.name], [-80000, 'Đi lại']);
    expect(txn.note, contains('Vision'));
    await repo.deleteLog(log);
    expect(await db.select(db.transactions).get(), isEmpty);
    // Without recording an expense.
    await repo.addLog(vehicleId: v, kind: 'service', day: DateTime(2026, 12, 3), cost: 150000, recordExpense: false);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('split: group always has "Tôi"; my share can go to Finance', () async {
    final repo = SplitRepository(db);
    final g = await repo.addGroup('Đà Lạt', ['An', ' ', 'Tôi', 'Bình', 'An']);
    expect((await repo.watchGroups().first).single.members, ['Tôi', 'An', 'Bình']);
    await repo.addExpense(
      groupId: g,
      title: 'Lẩu',
      amount: 300001,
      payer: 'An',
      participants: const ['Tôi', 'An', 'Bình'],
      day: DateTime(2026, 12, 3),
      recordMyShare: true,
    );
    final t = await db.select(db.transactions).getSingle();
    expect([t.amount, t.note], [-100001, 'Lẩu (phần của tôi)']);
    final b = Splitter.balances(['Tôi', 'An', 'Bình'], await repo.watchExpenses(g).first);
    expect(b, {'Tôi': -100001, 'An': 200001, 'Bình': -100000});
  });

  test('shopping: several items at once with quantities', () async {
    final repo = ShoppingRepository(db);
    expect(ShoppingRepository.parse('sữa x2'), ('sữa', 'x2'));
    expect(ShoppingRepository.parse('1kg táo'), ('táo', '1kg'));
    expect(ShoppingRepository.parse('nước mắm'), ('nước mắm', ''));
    await repo.add('Đi chợ', 'sữa x2, trứng\n1kg táo, ');
    final items = await repo.watchAll().first;
    expect(items.map((i) => (i.name, i.qty)), [('sữa', 'x2'), ('trứng', ''), ('táo', '1kg')]);
    await repo.toggle(items.first);
    expect(await repo.clearDone('Đi chợ'), 1);
  });

  test('flashcards: due counts, review moves the card out', () async {
    final repo = FlashcardRepository(db);
    final deck = await repo.addDeck('Từ vựng');
    final a = await repo.addCard(deck, 'habit', 'thói quen');
    await repo.addCard(deck, 'resilient', 'kiên cường');
    var info = (await repo.watchDecks(today()).first).single;
    expect([info.total, info.due], [2, 2]);
    final card = (await repo.due(deck, today())).firstWhere((c) => c.id == a);
    await repo.saveState(a, FlashcardRepository.stateOf(card).review(Grade.good, today()));
    info = (await repo.watchDecks(today()).first).single;
    expect(info.due, 1);
    await repo.deleteDeck(deck);
    expect(await db.select(db.flashcards).get(), isEmpty);
  });

  test('books: updating the page starts reading; last page finishes', () async {
    final repo = BookRepository(db);
    await repo.add(BooksCompanion.insert(title: 'Deep Work', pages: const Value(300)));
    var b = (await repo.watchAll().first).single;
    await repo.setPage(b, 50);
    b = (await repo.watchAll().first).single;
    expect([b.status, b.currentPage, b.startedAt != null], ['reading', 50, true]);
    await repo.setPage(b, 400);
    b = (await repo.watchAll().first).single;
    expect([b.status, b.currentPage, b.finishedAt != null], ['done', 300, true]);
  });

  test('health: one value per metric and day', () async {
    final repo = HealthRepository(db);
    await repo.log('weight', DateTime(2026, 12, 3, 7), 63.2);
    await repo.log('weight', DateTime(2026, 12, 3, 21), 63.0);
    await repo.log('sleep', DateTime(2026, 12, 3), 7.5);
    expect((await repo.watch('weight').first).map((e) => e.value), [63.0]);
  });

  test('gym and focus round trips', () async {
    final gym = GymRepository(db);
    final w = await gym.addWorkout(DateTime(2026, 12, 3));
    await gym.addSet(w, exercise: 'Squat ', reps: 5, weight: 80);
    await gym.addSet(w, exercise: 'Squat', reps: 5, weight: 85);
    final ws = await gym.watchWorkouts().first;
    expect(ws.single.sets.map((s) => s.weight), [80, 85]);
    expect(GymStats.records(GymRepository.flatten(ws)).single.bestWeight, 85);

    final focus = FocusRepository(db);
    await focus.add(start: DateTime(2026, 12, 3, 9), minutes: 25, plannedMinutes: 25, label: 'Viết', tags: const ['work']);
    expect((await focus.watchAll().first).single.tags, ['work']);
  });
}

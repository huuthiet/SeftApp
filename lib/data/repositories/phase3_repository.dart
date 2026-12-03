import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../phase3.dart';
import 'finance_repository.dart';

// ------------------------------------------------------------------ focus

class FocusRepository {
  FocusRepository(this._db);
  final AppDatabase _db;

  Stream<List<FocusSession>> watchAll() => (_db.select(_db.focusSessions)..orderBy([(f) => OrderingTerm.desc(f.start)]))
      .watch()
      .map((rows) => [
            for (final r in rows)
              FocusSession(
                id: r.id,
                taskId: r.taskId,
                label: r.label,
                tags: r.tags,
                start: r.start,
                minutes: r.minutes,
                plannedMinutes: r.plannedMinutes,
                completed: r.completed,
              ),
          ]);

  Future<int> add({
    int? taskId,
    String label = '',
    List<String> tags = const [],
    required DateTime start,
    required int minutes,
    required int plannedMinutes,
    bool completed = true,
  }) =>
      _db.into(_db.focusSessions).insert(FocusSessionsCompanion.insert(
            taskId: Value(taskId),
            label: Value(label),
            tags: Value(tags),
            start: start,
            minutes: minutes,
            plannedMinutes: plannedMinutes,
            completed: Value(completed),
          ));

  Future<void> delete(int id) => (_db.delete(_db.focusSessions)..where((f) => f.id.equals(id))).go();
}

// ------------------------------------------------------------------ health

class HealthRepository {
  HealthRepository(this._db);
  final AppDatabase _db;

  /// Oldest first.
  Stream<List<HealthEntryRow>> watch(String metric) => (_db.select(_db.healthEntries)
        ..where((h) => h.metric.equals(metric))
        ..orderBy([(h) => OrderingTerm.asc(h.day), (h) => OrderingTerm.asc(h.id)]))
      .watch();

  /// One value per metric and day: logging again replaces it.
  Future<void> log(String metric, DateTime day, double value, {String? note}) => _db.transaction(() async {
        final d = dayOf(day);
        await (_db.delete(_db.healthEntries)..where((h) => h.metric.equals(metric) & h.day.equals(d))).go();
        await _db.into(_db.healthEntries).insert(HealthEntriesCompanion.insert(day: d, metric: metric, value: value, note: Value(note)));
      });

  Future<void> delete(int id) => (_db.delete(_db.healthEntries)..where((h) => h.id.equals(id))).go();
}

// ------------------------------------------------------------------ gym

class Workout {
  const Workout({required this.id, required this.day, this.note, this.sets = const []});
  final int id;
  final DateTime day;
  final String? note;
  final List<WorkoutSetRow> sets;
}

class GymRepository {
  GymRepository(this._db);
  final AppDatabase _db;

  /// Newest first, with sets in order.
  Stream<List<Workout>> watchWorkouts() {
    final q = _db.select(_db.workouts).join([leftOuterJoin(_db.workoutSets, _db.workoutSets.workoutId.equalsExp(_db.workouts.id))])
      ..orderBy([OrderingTerm.desc(_db.workouts.day), OrderingTerm.desc(_db.workouts.id), OrderingTerm.asc(_db.workoutSets.sortOrder)]);
    return q.watch().map((rows) {
      final order = <int>[];
      final w = <int, WorkoutRow>{};
      final sets = <int, List<WorkoutSetRow>>{};
      for (final r in rows) {
        final wr = r.readTable(_db.workouts);
        if (w.putIfAbsent(wr.id, () => wr) == wr && !order.contains(wr.id)) order.add(wr.id);
        final s = r.readTableOrNull(_db.workoutSets);
        sets.putIfAbsent(wr.id, () => []);
        if (s != null) sets[wr.id]!.add(s);
      }
      return [for (final id in order) Workout(id: id, day: w[id]!.day, note: w[id]!.note, sets: sets[id]!)];
    });
  }

  Future<int> addWorkout(DateTime day) => _db.into(_db.workouts).insert(WorkoutsCompanion.insert(day: dayOf(day)));

  Future<void> deleteWorkout(int id) => (_db.delete(_db.workouts)..where((w) => w.id.equals(id))).go();

  Future<int> addSet(int workoutId, {required String exercise, required int reps, required double weight}) async {
    final n = await (_db.select(_db.workoutSets)..where((s) => s.workoutId.equals(workoutId))).get();
    return _db.into(_db.workoutSets).insert(WorkoutSetsCompanion.insert(
          workoutId: workoutId,
          exercise: exercise.trim(),
          reps: reps,
          weight: Value(weight),
          sortOrder: Value(n.length),
        ));
  }

  Future<void> deleteSet(int id) => (_db.delete(_db.workoutSets)..where((s) => s.id.equals(id))).go();

  static List<GymSet> flatten(List<Workout> ws) => [
        for (final w in ws)
          for (final s in w.sets) GymSet(exercise: s.exercise, reps: s.reps, weight: s.weight, day: w.day),
      ];
}

// ------------------------------------------------------------------ flashcards

class DeckInfo {
  const DeckInfo({required this.id, required this.name, required this.total, required this.due});
  final int id;
  final String name;
  final int total;
  final int due;
}

class FlashcardRepository {
  FlashcardRepository(this._db);
  final AppDatabase _db;

  Stream<List<DeckInfo>> watchDecks(DateTime today) => _db
      .customSelect(
        'SELECT d.id, d.name, COUNT(c.id) AS total, '
        'SUM(CASE WHEN c.due < ?1 THEN 1 ELSE 0 END) AS due '
        'FROM decks d LEFT JOIN flashcards c ON c.deck_id = d.id GROUP BY d.id ORDER BY d.name',
        variables: [Variable.withDateTime(addDays(dayOf(today), 1))],
        readsFrom: {_db.decks, _db.flashcards},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              DeckInfo(id: r.read<int>('id'), name: r.read<String>('name'), total: r.read<int>('total'), due: r.readNullable<int>('due') ?? 0),
          ]);

  Future<int> addDeck(String name) => _db.into(_db.decks).insert(DecksCompanion.insert(name: name.trim()));
  Future<void> renameDeck(int id, String name) =>
      (_db.update(_db.decks)..where((d) => d.id.equals(id))).write(DecksCompanion(name: Value(name.trim())));
  Future<void> deleteDeck(int id) => (_db.delete(_db.decks)..where((d) => d.id.equals(id))).go();

  Stream<List<CardRow>> watchCards(int deckId) =>
      (_db.select(_db.flashcards)..where((c) => c.deckId.equals(deckId))..orderBy([(c) => OrderingTerm.asc(c.due)])).watch();

  /// Cards due by the end of [today], oldest due first.
  Future<List<CardRow>> due(int deckId, DateTime today) => (_db.select(_db.flashcards)
        ..where((c) => c.deckId.equals(deckId) & c.due.isSmallerThanValue(addDays(dayOf(today), 1)))
        ..orderBy([(c) => OrderingTerm.asc(c.due), (c) => OrderingTerm.asc(c.id)]))
      .get();

  Future<int> addCard(int deckId, String front, String back) => _db.into(_db.flashcards).insert(
        FlashcardsCompanion.insert(deckId: deckId, front: front.trim(), back: back.trim(), due: today()),
      );

  Future<void> editCard(int id, String front, String back) => (_db.update(_db.flashcards)..where((c) => c.id.equals(id)))
      .write(FlashcardsCompanion(front: Value(front.trim()), back: Value(back.trim())));

  Future<void> deleteCard(int id) => (_db.delete(_db.flashcards)..where((c) => c.id.equals(id))).go();

  Future<void> saveState(int id, SrsState s) => (_db.update(_db.flashcards)..where((c) => c.id.equals(id))).write(FlashcardsCompanion(
        ease: Value(s.ease),
        intervalDays: Value(s.intervalDays),
        reps: Value(s.reps),
        lapses: Value(s.lapses),
        due: Value(s.due),
      ));

  static SrsState stateOf(CardRow c) => SrsState(ease: c.ease, intervalDays: c.intervalDays, reps: c.reps, lapses: c.lapses, due: c.due);
}

// ------------------------------------------------------------------ books

class BookRepository {
  BookRepository(this._db);
  final AppDatabase _db;

  Stream<List<BookRow>> watchAll() => (_db.select(_db.books)..orderBy([(b) => OrderingTerm.desc(b.createdAt), (b) => OrderingTerm.desc(b.id)])).watch();

  Future<int> add(BooksCompanion b) => _db.into(_db.books).insert(b);
  Future<void> update(int id, BooksCompanion b) => (_db.update(_db.books)..where((x) => x.id.equals(id))).write(b);
  Future<void> delete(int id) => (_db.delete(_db.books)..where((x) => x.id.equals(id))).go();

  /// Moves through want -> reading -> done, stamping the dates.
  Future<void> setStatus(BookRow b, String status) => update(
        b.id,
        BooksCompanion(
          status: Value(status),
          startedAt: Value(status == 'want' ? null : (b.startedAt ?? DateTime.now())),
          finishedAt: Value(status == 'done' ? DateTime.now() : null),
          currentPage: Value(status == 'done' && b.pages != null ? b.pages! : b.currentPage),
        ),
      );

  /// Updating the page starts the book; reaching the last page finishes it.
  Future<void> setPage(BookRow b, int page) async {
    final p = b.pages == null ? page : page.clamp(0, b.pages!);
    if (b.pages != null && p >= b.pages!) {
      await setStatus(b.copyWith(currentPage: p), 'done');
      return;
    }
    await update(
      b.id,
      BooksCompanion(
        currentPage: Value(p),
        status: Value(b.status == 'done' ? 'done' : 'reading'),
        startedAt: Value(b.startedAt ?? DateTime.now()),
      ),
    );
  }
}

// ------------------------------------------------------------------ shopping

class ShoppingRepository {
  ShoppingRepository(this._db);
  final AppDatabase _db;

  /// Open items first, then by creation.
  Stream<List<ShoppingItemRow>> watchAll() => (_db.select(_db.shoppingItems)
        ..orderBy([(s) => OrderingTerm.asc(s.done), (s) => OrderingTerm.asc(s.createdAt), (s) => OrderingTerm.asc(s.id)]))
      .watch();

  /// "sữa x2" -> name "sữa", qty "x2"; "2kg táo" -> qty "2kg", name "táo".
  static (String, String) parse(String raw) {
    final t = raw.trim();
    final tail = RegExp(r'^(.+?)\s+(x\s?\d+|\d+(?:[.,]\d+)?\s?(?:kg|g|l|ml|hộp|gói|chai|lon|quả|cái|bó)?)$', caseSensitive: false).firstMatch(t);
    if (tail != null) return (tail.group(1)!.trim(), tail.group(2)!.replaceAll(' ', ''));
    final head = RegExp(r'^(\d+(?:[.,]\d+)?\s?(?:kg|g|l|ml|hộp|gói|chai|lon|quả|cái|bó))\s+(.+)$', caseSensitive: false).firstMatch(t);
    if (head != null) return (head.group(2)!.trim(), head.group(1)!.replaceAll(' ', ''));
    return (t, '');
  }

  Future<void> add(String list, String raw) async {
    for (final line in raw.split(RegExp(r'[,\n]')).map((l) => l.trim()).where((l) => l.isNotEmpty)) {
      final (name, qty) = parse(line);
      await _db.into(_db.shoppingItems).insert(ShoppingItemsCompanion.insert(list: Value(list), name: name, qty: Value(qty)));
    }
  }

  Future<void> toggle(ShoppingItemRow i) =>
      (_db.update(_db.shoppingItems)..where((s) => s.id.equals(i.id))).write(ShoppingItemsCompanion(done: Value(!i.done)));

  Future<void> delete(int id) => (_db.delete(_db.shoppingItems)..where((s) => s.id.equals(id))).go();

  Future<int> clearDone(String list) =>
      (_db.delete(_db.shoppingItems)..where((s) => s.list.equals(list) & s.done.equals(true))).go();

  Future<void> renameList(String from, String to) =>
      (_db.update(_db.shoppingItems)..where((s) => s.list.equals(from))).write(ShoppingItemsCompanion(list: Value(to.trim())));
}

// ------------------------------------------------------------------ vehicles

class VehicleRepository {
  VehicleRepository(this._db);
  final AppDatabase _db;

  Stream<List<VehicleRow>> watchVehicles() => (_db.select(_db.vehicles)..orderBy([(v) => OrderingTerm.asc(v.archived), (v) => OrderingTerm.asc(v.id)])).watch();
  Future<int> addVehicle(String name) => _db.into(_db.vehicles).insert(VehiclesCompanion.insert(name: name.trim()));
  Future<void> renameVehicle(int id, String name) =>
      (_db.update(_db.vehicles)..where((v) => v.id.equals(id))).write(VehiclesCompanion(name: Value(name.trim())));
  Future<void> deleteVehicle(int id) => (_db.delete(_db.vehicles)..where((v) => v.id.equals(id))).go();

  /// Newest first.
  Stream<List<VehicleLogRow>> watchLogs(int vehicleId) => (_db.select(_db.vehicleLogs)
        ..where((l) => l.vehicleId.equals(vehicleId))
        ..orderBy([(l) => OrderingTerm.desc(l.day), (l) => OrderingTerm.desc(l.id)]))
      .watch();

  static const kindLabels = {'fuel': 'Đổ xăng', 'service': 'Bảo dưỡng', 'other': 'Chi phí khác'};

  /// Logs the cost and records it as an expense (category guessed from
  /// "xăng" / "bảo dưỡng" keywords, i.e. usually "Đi lại").
  Future<int> addLog({
    required int vehicleId,
    required String kind,
    required DateTime day,
    required int cost,
    int? odometer,
    double? liters,
    String? note,
    int? accountId,
    bool recordExpense = true,
  }) =>
      _db.transaction(() async {
        int? txnId;
        if (recordExpense && cost > 0) {
          final v = await (_db.select(_db.vehicles)..where((x) => x.id.equals(vehicleId))).getSingle();
          final fin = FinanceRepository(_db);
          final label = '${kindLabels[kind] ?? 'Xe'} ${v.name}${note == null || note.isEmpty ? '' : ' · $note'}';
          txnId = await fin.addTxn(
            amount: -cost,
            note: label,
            accountId: accountId,
            categoryId: await fin.guessCategory(kind == 'fuel' ? 'xăng' : 'xe $label', isIncome: false),
            at: DateTime(day.year, day.month, day.day, DateTime.now().hour, DateTime.now().minute),
          );
        }
        return _db.into(_db.vehicleLogs).insert(VehicleLogsCompanion.insert(
              vehicleId: vehicleId,
              kind: kind,
              day: dayOf(day),
              cost: cost,
              odometer: Value(odometer),
              liters: Value(liters),
              note: Value(note),
              txnId: Value(txnId),
            ));
      });

  /// Deletes the log and its expense.
  Future<void> deleteLog(VehicleLogRow l) => _db.transaction(() async {
        await (_db.delete(_db.vehicleLogs)..where((x) => x.id.equals(l.id))).go();
        if (l.txnId != null) await (_db.delete(_db.transactions)..where((t) => t.id.equals(l.txnId!))).go();
      });

  static List<FuelLog> fuelLogs(List<VehicleLogRow> logs) => [
        for (final l in logs)
          if (l.kind == 'fuel') FuelLog(day: l.day, cost: l.cost, odometer: l.odometer, liters: l.liters),
      ];
}

// ------------------------------------------------------------------ splitting

class SplitRepository {
  SplitRepository(this._db);
  final AppDatabase _db;

  static const me = 'Tôi';

  Stream<List<SplitGroupRow>> watchGroups() => (_db.select(_db.splitGroups)..orderBy([(g) => OrderingTerm.asc(g.archived), (g) => OrderingTerm.desc(g.id)])).watch();

  /// "Tôi" is always a member, first.
  Future<int> addGroup(String name, List<String> others) => _db.into(_db.splitGroups).insert(SplitGroupsCompanion.insert(
        name: name.trim(),
        members: [me, ...others.map((o) => o.trim()).where((o) => o.isNotEmpty && o != me).toSet()],
      ));

  Future<void> updateGroup(int id, {required String name, required List<String> members}) =>
      (_db.update(_db.splitGroups)..where((g) => g.id.equals(id))).write(SplitGroupsCompanion(name: Value(name.trim()), members: Value(members)));

  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_db.splitGroups)..where((g) => g.id.equals(id))).write(SplitGroupsCompanion(archived: Value(archived)));

  Future<void> deleteGroup(int id) => (_db.delete(_db.splitGroups)..where((g) => g.id.equals(id))).go();

  Stream<List<SplitExpense>> watchExpenses(int groupId) => (_db.select(_db.splitExpenses)
        ..where((e) => e.groupId.equals(groupId))
        ..orderBy([(e) => OrderingTerm.desc(e.day), (e) => OrderingTerm.desc(e.id)]))
      .watch()
      .map((rows) => [
            for (final r in rows)
              SplitExpense(
                id: r.id,
                title: r.title,
                amount: r.amount,
                payer: r.payer,
                participants: r.participants,
                day: r.day,
                settlement: r.settlement,
              ),
          ]);

  /// When "Tôi" paid, or shares the cost, [recordMyShare] adds my share as
  /// an expense in Finance.
  Future<int> addExpense({
    required int groupId,
    required String title,
    required int amount,
    required String payer,
    required List<String> participants,
    required DateTime day,
    bool settlement = false,
    bool recordMyShare = false,
  }) =>
      _db.transaction(() async {
        if (recordMyShare && !settlement && participants.contains(me)) {
          final share = Splitter.shares(amount, participants)[me]!;
          await FinanceRepository(_db).addTxn(
            amount: -share,
            note: '$title (phần của tôi)',
            at: DateTime(day.year, day.month, day.day, DateTime.now().hour, DateTime.now().minute),
          );
        }
        return _db.into(_db.splitExpenses).insert(SplitExpensesCompanion.insert(
              groupId: groupId,
              title: title.trim(),
              amount: amount,
              payer: payer,
              participants: participants,
              day: dayOf(day),
              settlement: Value(settlement),
            ));
      });

  Future<void> deleteExpense(int id) => (_db.delete(_db.splitExpenses)..where((e) => e.id.equals(id))).go();
}

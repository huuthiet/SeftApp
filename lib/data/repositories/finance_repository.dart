import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../icon_registry.dart';
import '../models.dart';

class FinanceRepository {
  FinanceRepository(this._db);
  final AppDatabase _db;

  // ---------------------------------------------------------------- reads

  /// Accounts with balance = initial balance + sum of transactions.
  Stream<List<Account>> watchAccounts() => _db
      .customSelect(
        'SELECT a.id, a.name, a.initial_balance + COALESCE(SUM(t.amount), 0) AS balance '
        'FROM accounts a LEFT JOIN transactions t ON t.account_id = a.id '
        'WHERE a.archived = 0 GROUP BY a.id ORDER BY a.sort_order, a.id',
        readsFrom: {_db.accounts, _db.transactions},
      )
      .watch()
      .map((rows) => [
            for (final r in rows) Account(id: r.read<int>('id'), name: r.read<String>('name'), balance: r.read<int>('balance')),
          ]);

  Stream<List<Category>> watchCategories() =>
      (_db.select(_db.categories)..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).watch().map((rows) => [
            for (final c in rows)
              Category(id: c.id, name: c.name, iconKey: c.iconKey, isIncome: c.isIncome, monthlyBudget: c.monthlyBudget),
          ]);

  Stream<List<Txn>> watchRecent({int limit = 20}) {
    final t = _db.transactions, a = _db.accounts, c = _db.categories;
    final q = _db.select(t).join([
      innerJoin(a, a.id.equalsExp(t.accountId)),
      leftOuterJoin(c, c.id.equalsExp(t.categoryId)),
    ])
      ..orderBy([OrderingTerm.desc(t.at), OrderingTerm.desc(t.id)])
      ..limit(limit);
    return q.watch().map((rows) => [
          for (final r in rows)
            () {
              final tx = r.readTable(t);
              final cat = r.readTableOrNull(c);
              return Txn(
                id: tx.id,
                name: tx.note.isNotEmpty ? tx.note : (cat?.name ?? (tx.amount > 0 ? 'Thu nhập' : 'Chi tiêu')),
                amount: tx.amount,
                account: r.readTable(a).name,
                at: tx.at,
                icon: IconRegistry.of(cat?.iconKey ?? (tx.amount > 0 ? 'savings' : 'bill')),
                categoryId: tx.categoryId,
              );
            }(),
        ]);
  }

  Stream<MonthSummary> watchMonthSummary(DateTime month) {
    final t = _db.transactions;
    final income = t.amount.sum(filter: t.amount.isBiggerThanValue(0));
    final expense = t.amount.sum(filter: t.amount.isSmallerThanValue(0));
    final q = _db.selectOnly(t)
      ..addColumns([income, expense])
      ..where(t.at.isBiggerOrEqualValue(startOfMonth(month)) & t.at.isSmallerThanValue(startOfNextMonth(month)));
    return q.watchSingle().map((r) => MonthSummary(income: r.read(income) ?? 0, expense: r.read(expense) ?? 0));
  }

  /// Total spent (positive number) on [day].
  Stream<int> watchSpentOn(DateTime day) {
    final t = _db.transactions;
    final sum = t.amount.sum();
    final d = dayOf(day);
    final q = _db.selectOnly(t)
      ..addColumns([sum])
      ..where(t.amount.isSmallerThanValue(0) & t.at.isBiggerOrEqualValue(d) & t.at.isSmallerThanValue(addDays(d, 1)));
    return q.watchSingle().map((r) => -(r.read(sum) ?? 0));
  }

  /// Categories that have a monthly budget, with this month's spending.
  Stream<List<Budget>> watchBudgets(DateTime month) => _db
      .customSelect(
        'SELECT c.id, c.name, c.icon_key, c.monthly_budget, COALESCE(-SUM(t.amount), 0) AS used '
        'FROM categories c LEFT JOIN transactions t ON t.category_id = c.id '
        'AND t.amount < 0 AND t.at >= ?1 AND t.at < ?2 '
        'WHERE c.monthly_budget IS NOT NULL GROUP BY c.id ORDER BY c.sort_order',
        variables: [Variable.withDateTime(startOfMonth(month)), Variable.withDateTime(startOfNextMonth(month))],
        readsFrom: {_db.categories, _db.transactions},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              Budget(
                categoryId: r.read<int>('id'),
                name: r.read<String>('name'),
                icon: IconRegistry.of(r.read<String>('icon_key')),
                used: r.read<int>('used'),
                limit: r.read<int>('monthly_budget'),
              ),
          ]);

  Stream<List<Bill>> watchUpcomingBills({int limit = 5}) {
    final q = _db.select(_db.recurrings)
      ..where((r) => r.active.equals(true) & r.amount.isSmallerThanValue(0))
      ..orderBy([(r) => OrderingTerm.asc(r.nextDue)])
      ..limit(limit);
    return q.watch().map((rows) => [
          for (final r in rows) Bill(id: r.id, name: r.name, amount: -r.amount, due: r.nextDue, autoRenew: r.autoRenew),
        ]);
  }

  // --------------------------------------------------------------- writes

  /// Adds a transaction. Without [accountId] the first account is used;
  /// without [categoryId] the category is guessed from [note] keywords.
  Future<int> addTxn({required int amount, String note = '', int? accountId, int? categoryId, DateTime? at}) async {
    accountId ??= await _defaultAccountId();
    categoryId ??= await guessCategory(note, isIncome: amount > 0);
    return _db.into(_db.transactions).insert(TransactionsCompanion.insert(
          amount: amount,
          accountId: accountId,
          categoryId: Value(categoryId),
          note: Value(note),
          at: at ?? DateTime.now(),
        ));
  }

  /// Records the bill as paid and advances its next due date.
  Future<void> payBill(int recurringId) => _db.transaction(() async {
        final r = await (_db.select(_db.recurrings)..where((x) => x.id.equals(recurringId))).getSingle();
        await _db.into(_db.transactions).insert(TransactionsCompanion.insert(
              amount: r.amount,
              accountId: r.accountId ?? await _defaultAccountId(),
              categoryId: Value(r.categoryId),
              note: Value(r.name),
              at: DateTime.now(),
              recurringId: Value(r.id),
            ));
        final next = switch (r.frequency) {
          'weekly' => addDays(r.nextDue, 7),
          'yearly' => addMonths(r.nextDue, 12),
          _ => addMonths(r.nextDue, 1),
        };
        await (_db.update(_db.recurrings)..where((x) => x.id.equals(recurringId))).write(RecurringsCompanion(nextDue: Value(next)));
      });

  Future<void> deleteTxn(int id) => (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();

  /// Matches category keywords against [note]; falls back to "Khác"/"Thu khác".
  Future<int?> guessCategory(String note, {required bool isIncome}) async {
    final cats = await (_db.select(_db.categories)
          ..where((c) => c.isIncome.equals(isIncome))
          ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
        .get();
    final text = note.toLowerCase();
    if (text.isNotEmpty) {
      for (final c in cats) {
        final kws = (c.keywords ?? '').split(',').map((k) => k.trim()).where((k) => k.isNotEmpty);
        if (kws.any(text.contains)) return c.id;
      }
    }
    return cats.where((c) => c.keywords == null).firstOrNull?.id ?? cats.lastOrNull?.id;
  }

  Future<int> _defaultAccountId() async {
    final a = await (_db.select(_db.accounts)
          ..where((x) => x.archived.equals(false))
          ..orderBy([(x) => OrderingTerm.asc(x.sortOrder)])
          ..limit(1))
        .getSingle();
    return a.id;
  }
}

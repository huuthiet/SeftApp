import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../icon_registry.dart';
import '../models.dart';

/// Deleted transaction rows (1 row, or both legs of a transfer) for undo.
class DeletedTxn {
  const DeletedTxn(this.rows);
  final List<TxnRow> rows;
}

class FinanceRepository {
  FinanceRepository(this._db);
  final AppDatabase _db;

  $TransactionsTable get _t => _db.transactions;

  // ================================================================ reads

  /// Accounts with balance = initial balance + all transactions (incl.
  /// transfers). Archived accounts only when [includeArchived].
  Stream<List<Account>> watchAccounts({bool includeArchived = false}) => _db
      .customSelect(
        'SELECT a.id, a.name, a.initial_balance, a.archived, '
        'a.initial_balance + COALESCE(SUM(t.amount), 0) AS balance '
        'FROM accounts a LEFT JOIN transactions t ON t.account_id = a.id '
        '${includeArchived ? '' : 'WHERE a.archived = 0 '}'
        'GROUP BY a.id ORDER BY a.archived, a.sort_order, a.id',
        readsFrom: {_db.accounts, _t},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              Account(
                id: r.read<int>('id'),
                name: r.read<String>('name'),
                balance: r.read<int>('balance'),
                initialBalance: r.read<int>('initial_balance'),
                archived: r.read<bool>('archived'),
              ),
          ]);

  Stream<List<TxnCategory>> watchCategories() =>
      (_db.select(_db.categories)..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.id)]))
          .watch()
          .map((rows) => rows.map(_toCategory).toList());

  /// Transactions, newest first. [month] limits to that calendar month,
  /// [from]/[to] to a range [from, to).
  Stream<List<Txn>> watchTxns({DateTime? month, DateTime? from, DateTime? to, int? limit, int? categoryId}) {
    final a = _db.accounts, c = _db.categories;
    final q = _db.select(_t).join([
      innerJoin(a, a.id.equalsExp(_t.accountId)),
      leftOuterJoin(c, c.id.equalsExp(_t.categoryId)),
    ]);
    Expression<bool>? where;
    void and(Expression<bool> e) => where = where == null ? e : where! & e;
    if (month != null) {
      and(_t.at.isBiggerOrEqualValue(startOfMonth(month)) & _t.at.isSmallerThanValue(startOfNextMonth(month)));
    }
    if (from != null) and(_t.at.isBiggerOrEqualValue(from));
    if (to != null) and(_t.at.isSmallerThanValue(to));
    if (categoryId != null) and(_t.categoryId.equals(categoryId));
    // Only the outgoing leg of a transfer is listed; the incoming leg is
    // folded into it ("Ngân hàng → Tiền mặt").
    final notIncomingLeg = _t.transferId.isNull() | _t.amount.isSmallerThanValue(0);
    q.where(where == null ? notIncomingLeg : where! & notIncomingLeg);
    q.orderBy([OrderingTerm.desc(_t.at), OrderingTerm.desc(_t.id)]);
    if (limit != null) q.limit(limit);
    return q.watch().asyncMap((rows) async {
      final transferIds = [for (final r in rows) r.readTable(_t).transferId].whereType<int>().toList();
      final toAccount = <int, String>{};
      if (transferIds.isNotEmpty) {
        final legs = await (_db.select(_t).join([innerJoin(a, a.id.equalsExp(_t.accountId))])
              ..where(_t.transferId.isIn(transferIds) & _t.amount.isBiggerThanValue(0)))
            .get();
        for (final l in legs) {
          toAccount[l.readTable(_t).transferId!] = l.readTable(a).name;
        }
      }
      return [
        for (final r in rows)
          _toTxn(r.readTable(_t), r.readTable(a), r.readTableOrNull(c), toAccount: toAccount[r.readTable(_t).transferId]),
      ];
    });
  }

  Stream<List<Txn>> watchRecent({int limit = 20}) => watchTxns(limit: limit);

  Future<Txn?> txnById(int id) async {
    final a = _db.accounts, c = _db.categories;
    final r = await (_db.select(_t).join([
      innerJoin(a, a.id.equalsExp(_t.accountId)),
      leftOuterJoin(c, c.id.equalsExp(_t.categoryId)),
    ])
          ..where(_t.id.equals(id)))
        .getSingleOrNull();
    return r == null ? null : _toTxn(r.readTable(_t), r.readTable(a), r.readTableOrNull(c));
  }

  /// The other leg of a transfer.
  Future<TxnRow?> transferPeer(Txn txn) async {
    if (txn.transferId == null) return null;
    return (_db.select(_t)..where((x) => x.transferId.equals(txn.transferId!) & x.id.equals(txn.id).not())).getSingleOrNull();
  }

  /// Income / expense of a month. Transfers between accounts are excluded.
  Stream<MonthSummary> watchMonthSummary(DateTime month) => watchSummaryBetween(startOfMonth(month), startOfNextMonth(month));

  /// Income / expense in [from, to). Transfers excluded.
  Stream<MonthSummary> watchSummaryBetween(DateTime from, DateTime to) {
    final income = _t.amount.sum(filter: _t.amount.isBiggerThanValue(0));
    final expense = _t.amount.sum(filter: _t.amount.isSmallerThanValue(0));
    final q = _db.selectOnly(_t)
      ..addColumns([income, expense])
      ..where(_t.transferId.isNull() &
          _t.at.isBiggerOrEqualValue(from) &
          _t.at.isSmallerThanValue(to));
    return q.watchSingle().map((r) => MonthSummary(income: r.read(income) ?? 0, expense: r.read(expense) ?? 0));
  }

  /// Total spent (positive) on [day], transfers excluded.
  Stream<int> watchSpentOn(DateTime day) {
    final sum = _t.amount.sum();
    final d = dayOf(day);
    final q = _db.selectOnly(_t)
      ..addColumns([sum])
      ..where(_t.transferId.isNull() &
          _t.amount.isSmallerThanValue(0) &
          _t.at.isBiggerOrEqualValue(d) &
          _t.at.isSmallerThanValue(addDays(d, 1)));
    return q.watchSingle().map((r) => -(r.read(sum) ?? 0));
  }

  /// Spending (positive) per day in [from, to), transfers excluded.
  Stream<Map<DateTime, int>> watchDailySpending(DateTime from, DateTime to) {
    final q = _db.select(_t)
      ..where((x) =>
          x.transferId.isNull() & x.amount.isSmallerThanValue(0) & x.at.isBiggerOrEqualValue(from) & x.at.isSmallerThanValue(to));
    return q.watch().map((rows) {
      final out = <DateTime, int>{};
      for (final r in rows) {
        final d = dayOf(r.at);
        out[d] = (out[d] ?? 0) - r.amount;
      }
      return out;
    });
  }

  /// Totals per category for a month (expense by default), largest first.
  /// Uncategorised transactions are grouped as "Chưa phân loại".
  Stream<List<CategoryTotal>> watchCategoryTotals(DateTime month, {bool income = false}) =>
      watchCategoryTotalsBetween(startOfMonth(month), startOfNextMonth(month), income: income);

  /// Totals per category in [from, to), largest first.
  Stream<List<CategoryTotal>> watchCategoryTotalsBetween(DateTime from, DateTime to, {bool income = false}) => _db
      .customSelect(
        'SELECT t.category_id AS cid, c.name AS name, c.icon_key AS icon_key, c.color_index AS color_index, '
        'ABS(SUM(t.amount)) AS total FROM transactions t LEFT JOIN categories c ON c.id = t.category_id '
        'WHERE t.transfer_id IS NULL AND t.amount ${income ? '> 0' : '< 0'} AND t.at >= ?1 AND t.at < ?2 '
        'GROUP BY t.category_id ORDER BY total DESC',
        variables: [Variable.withDateTime(from), Variable.withDateTime(to)],
        readsFrom: {_t, _db.categories},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              CategoryTotal(
                categoryId: r.readNullable<int>('cid'),
                name: r.readNullable<String>('name') ?? 'Chưa phân loại',
                iconKey: r.readNullable<String>('icon_key') ?? 'other',
                colorIndex: r.readNullable<int>('color_index'),
                total: r.read<int>('total'),
              ),
          ]);

  /// Categories that have a monthly budget, with this month's spending.
  Stream<List<Budget>> watchBudgets(DateTime month) => _db
      .customSelect(
        'SELECT c.id, c.name, c.icon_key, c.color_index, c.monthly_budget, COALESCE(-SUM(t.amount), 0) AS used '
        'FROM categories c LEFT JOIN transactions t ON t.category_id = c.id '
        'AND t.transfer_id IS NULL AND t.amount < 0 AND t.at >= ?1 AND t.at < ?2 '
        'WHERE c.monthly_budget IS NOT NULL GROUP BY c.id ORDER BY c.sort_order',
        variables: [Variable.withDateTime(startOfMonth(month)), Variable.withDateTime(startOfNextMonth(month))],
        readsFrom: {_db.categories, _t},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              Budget(
                categoryId: r.read<int>('id'),
                name: r.read<String>('name'),
                iconKey: r.read<String>('icon_key'),
                colorIndex: r.readNullable<int>('color_index'),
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

  Stream<List<Recurring>> watchRecurrings() =>
      (_db.select(_db.recurrings)..orderBy([(r) => OrderingTerm.desc(r.active), (r) => OrderingTerm.asc(r.nextDue)]))
          .watch()
          .map((rows) => rows.map(_toRecurring).toList());

  // ========================================================= transactions

  /// Adds a transaction. Without [accountId] the first account is used;
  /// without [categoryId] the category is guessed from [note] keywords.
  Future<int> addTxn({required int amount, String note = '', int? accountId, int? categoryId, DateTime? at}) async {
    accountId ??= await _defaultAccountId();
    categoryId ??= await guessCategory(note, isIncome: amount > 0);
    return _db.into(_t).insert(TransactionsCompanion.insert(
          amount: amount,
          accountId: accountId,
          categoryId: Value(categoryId),
          note: Value(note.trim()),
          at: at ?? DateTime.now(),
        ));
  }

  Future<void> updateTxn(int id, {required int amount, required int accountId, int? categoryId, String note = '', required DateTime at}) =>
      (_db.update(_t)..where((x) => x.id.equals(id))).write(TransactionsCompanion(
        amount: Value(amount),
        accountId: Value(accountId),
        categoryId: Value(categoryId),
        note: Value(note.trim()),
        at: Value(at),
      ));

  /// Moves [amount] (positive) from one account to another as two linked
  /// rows that don't count as income or expense. Returns the transfer id.
  Future<int> addTransfer({required int fromAccountId, required int toAccountId, required int amount, String note = '', DateTime? at}) {
    if (fromAccountId == toAccountId) throw ArgumentError('Cannot transfer to the same account');
    return _db.transaction(() async {
      final when = at ?? DateTime.now();
      final outId = await _db.into(_t).insert(TransactionsCompanion.insert(
            amount: -amount.abs(),
            accountId: fromAccountId,
            note: Value(note.trim()),
            at: when,
          ));
      await (_db.update(_t)..where((x) => x.id.equals(outId))).write(TransactionsCompanion(transferId: Value(outId)));
      await _db.into(_t).insert(TransactionsCompanion.insert(
            amount: amount.abs(),
            accountId: toAccountId,
            note: Value(note.trim()),
            at: when,
            transferId: Value(outId),
          ));
      return outId;
    });
  }

  /// Replaces a transfer (both legs) with new values.
  Future<int> updateTransfer(int transferId,
          {required int fromAccountId, required int toAccountId, required int amount, String note = '', required DateTime at}) =>
      _db.transaction(() async {
        await (_db.delete(_t)..where((x) => x.transferId.equals(transferId))).go();
        return addTransfer(fromAccountId: fromAccountId, toAccountId: toAccountId, amount: amount, note: note, at: at);
      });

  /// Deletes a transaction (both legs for a transfer). Returns rows for undo.
  Future<DeletedTxn> deleteTxn(int id) => _db.transaction(() async {
        final row = await (_db.select(_t)..where((x) => x.id.equals(id))).getSingleOrNull();
        if (row == null) return const DeletedTxn([]);
        final rows = row.transferId == null
            ? [row]
            : await (_db.select(_t)..where((x) => x.transferId.equals(row.transferId!))).get();
        await (_db.delete(_t)..where((x) => x.id.isIn(rows.map((r) => r.id)))).go();
        return DeletedTxn(rows);
      });

  Future<void> restoreTxns(DeletedTxn d) => _db.batch((b) {
        for (final r in d.rows) {
          b.insert(_t, r.toCompanion(true), mode: InsertMode.insertOrReplace);
        }
      });

  /// Matches category keywords against [note] as whole words; the longest
  /// matching keyword wins ("pate" beats "mua" in "mua pate cho mèo").
  /// Falls back to the default ("Khác" / "Thu khác": the one without
  /// keywords).
  Future<int?> guessCategory(String note, {required bool isIncome}) async {
    final cats = await (_db.select(_db.categories)
          ..where((c) => c.isIncome.equals(isIncome))
          ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
        .get();
    final text = note.toLowerCase();
    int? best;
    var bestLen = 0;
    if (text.isNotEmpty) {
      for (final c in cats) {
        for (final kw in (c.keywords ?? '').split(',').map((k) => k.trim().toLowerCase()).where((k) => k.isNotEmpty)) {
          if (kw.length > bestLen && containsWord(text, kw)) {
            best = c.id;
            bestLen = kw.length;
          }
        }
      }
    }
    return best ?? cats.where((c) => c.keywords == null || c.keywords!.trim().isEmpty).firstOrNull?.id ?? cats.lastOrNull?.id;
  }

  static final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Whether [word] occurs in [text] not glued to other letters/digits
  /// (Unicode-aware, so Vietnamese diacritics count as letters).
  static bool containsWord(String text, String word) {
    var from = 0;
    while (true) {
      final i = text.indexOf(word, from);
      if (i < 0) return false;
      final before = i == 0 || !_letter.hasMatch(text[i - 1]);
      final end = i + word.length;
      final after = end >= text.length || !_letter.hasMatch(text[end]);
      if (before && after) return true;
      from = i + 1;
    }
  }

  // ============================================================= accounts

  Future<int> addAccount(String name, {int initialBalance = 0}) async {
    final maxOrder = _db.accounts.sortOrder.max();
    final row = await (_db.selectOnly(_db.accounts)..addColumns([maxOrder])).getSingle();
    return _db.into(_db.accounts).insert(AccountsCompanion.insert(
          name: name.trim(),
          initialBalance: Value(initialBalance),
          sortOrder: Value((row.read(maxOrder) ?? -1) + 1),
        ));
  }

  Future<void> updateAccount(int id, {required String name, required int initialBalance}) =>
      (_db.update(_db.accounts)..where((a) => a.id.equals(id)))
          .write(AccountsCompanion(name: Value(name.trim()), initialBalance: Value(initialBalance)));

  /// Sets the initial balance so the current balance equals [balance]
  /// (handy when reconciling with the bank app).
  Future<void> setCurrentBalance(int id, int balance) async {
    final sum = _t.amount.sum();
    final r = await (_db.selectOnly(_t)
          ..addColumns([sum])
          ..where(_t.accountId.equals(id)))
        .getSingle();
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id)))
        .write(AccountsCompanion(initialBalance: Value(balance - (r.read(sum) ?? 0))));
  }

  Future<void> setAccountArchived(int id, bool archived) =>
      (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(AccountsCompanion(archived: Value(archived)));

  /// Deletes an account that has no transactions. Returns false otherwise
  /// (archive it instead).
  Future<bool> deleteAccount(int id) => _db.transaction(() async {
        final used = await (_db.select(_t)
              ..where((x) => x.accountId.equals(id))
              ..limit(1))
            .getSingleOrNull();
        if (used != null) return false;
        await (_db.delete(_db.accounts)..where((a) => a.id.equals(id))).go();
        return true;
      });

  // =========================================================== categories

  Future<int> addCategory({
    required String name,
    required bool isIncome,
    String iconKey = 'other',
    int? colorIndex,
    int? monthlyBudget,
    String? keywords,
  }) async {
    final maxOrder = _db.categories.sortOrder.max();
    final row = await (_db.selectOnly(_db.categories)..addColumns([maxOrder])).getSingle();
    return _db.into(_db.categories).insert(CategoriesCompanion.insert(
          name: name.trim(),
          isIncome: Value(isIncome),
          iconKey: Value(iconKey),
          colorIndex: Value(colorIndex),
          monthlyBudget: Value(isIncome ? null : monthlyBudget),
          keywords: Value(_cleanKeywords(keywords)),
          sortOrder: Value((row.read(maxOrder) ?? -1) + 1),
        ));
  }

  Future<void> updateCategory(
    int id, {
    required String name,
    required String iconKey,
    int? colorIndex,
    int? monthlyBudget,
    String? keywords,
  }) =>
      (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(CategoriesCompanion(
        name: Value(name.trim()),
        iconKey: Value(iconKey),
        colorIndex: Value(colorIndex),
        monthlyBudget: Value(monthlyBudget),
        keywords: Value(_cleanKeywords(keywords)),
      ));

  Future<void> setBudget(int categoryId, int? monthlyBudget) => (_db.update(_db.categories)..where((c) => c.id.equals(categoryId)))
      .write(CategoriesCompanion(monthlyBudget: Value(monthlyBudget == null || monthlyBudget <= 0 ? null : monthlyBudget)));

  /// Deletes a category; its transactions become uncategorised.
  Future<void> deleteCategory(int id) => (_db.delete(_db.categories)..where((c) => c.id.equals(id))).go();

  static String? _cleanKeywords(String? k) {
    final parts = (k ?? '').split(',').map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toSet();
    return parts.isEmpty ? null : parts.join(',');
  }

  // =========================================================== recurrings

  Future<int> addRecurring({
    required String name,
    required int amount,
    required DateTime nextDue,
    RecurringFrequency frequency = RecurringFrequency.monthly,
    int? accountId,
    int? categoryId,
    bool autoRenew = false,
  }) =>
      _db.into(_db.recurrings).insert(RecurringsCompanion.insert(
            name: name.trim(),
            amount: amount,
            nextDue: dayOf(nextDue),
            frequency: Value(frequency.name),
            accountId: Value(accountId),
            categoryId: Value(categoryId),
            autoRenew: Value(autoRenew),
          ));

  Future<void> updateRecurring(
    int id, {
    required String name,
    required int amount,
    required DateTime nextDue,
    required RecurringFrequency frequency,
    int? accountId,
    int? categoryId,
    bool autoRenew = false,
    bool active = true,
  }) =>
      (_db.update(_db.recurrings)..where((r) => r.id.equals(id))).write(RecurringsCompanion(
        name: Value(name.trim()),
        amount: Value(amount),
        nextDue: Value(dayOf(nextDue)),
        frequency: Value(frequency.name),
        accountId: Value(accountId),
        categoryId: Value(categoryId),
        autoRenew: Value(autoRenew),
        active: Value(active),
      ));

  Future<void> deleteRecurring(int id) => (_db.delete(_db.recurrings)..where((r) => r.id.equals(id))).go();

  /// Records the bill as paid (now) and advances its next due date.
  Future<void> payBill(int recurringId) => _db.transaction(() async {
        final r = await (_db.select(_db.recurrings)..where((x) => x.id.equals(recurringId))).getSingle();
        await _recordOccurrence(r, DateTime.now());
        await _advance(r);
      });

  /// Skips one occurrence without recording a transaction.
  Future<void> skipOccurrence(int recurringId) => _db.transaction(() async {
        final r = await (_db.select(_db.recurrings)..where((x) => x.id.equals(recurringId))).getSingle();
        await _advance(r);
      });

  /// Records every due occurrence of active auto-renew items (dated on
  /// their due day) and advances them past today. Returns how many were
  /// recorded. Safe to call repeatedly.
  Future<int> processDueRecurrings({DateTime? now}) => _db.transaction(() async {
        final t = dayOf(now ?? DateTime.now());
        final due = await (_db.select(_db.recurrings)
              ..where((r) => r.active.equals(true) & r.autoRenew.equals(true) & r.nextDue.isSmallerOrEqualValue(t)))
            .get();
        var count = 0;
        for (var r in due) {
          // Cap catch-up at 2 years of occurrences.
          for (var i = 0; i < 104 && !r.nextDue.isAfter(t); i++) {
            await _recordOccurrence(r, r.nextDue.add(const Duration(hours: 8)));
            r = r.copyWith(nextDue: _nextDate(r));
            count++;
          }
          await (_db.update(_db.recurrings)..where((x) => x.id.equals(r.id))).write(RecurringsCompanion(nextDue: Value(r.nextDue)));
        }
        return count;
      });

  Future<void> _recordOccurrence(RecurringRow r, DateTime at) async {
    await _db.into(_t).insert(TransactionsCompanion.insert(
          amount: r.amount,
          accountId: r.accountId ?? await _defaultAccountId(),
          categoryId: Value(r.categoryId),
          note: Value(r.name),
          at: at,
          recurringId: Value(r.id),
        ));
  }

  Future<void> _advance(RecurringRow r) =>
      (_db.update(_db.recurrings)..where((x) => x.id.equals(r.id))).write(RecurringsCompanion(nextDue: Value(_nextDate(r))));

  static DateTime _nextDate(RecurringRow r) => switch (r.frequency) {
        'weekly' => addDays(r.nextDue, 7),
        'yearly' => addMonths(r.nextDue, 12),
        _ => addMonths(r.nextDue, 1),
      };

  // ============================================================== helpers

  Future<int> _defaultAccountId() async {
    final a = await (_db.select(_db.accounts)
          ..where((x) => x.archived.equals(false))
          ..orderBy([(x) => OrderingTerm.asc(x.sortOrder)])
          ..limit(1))
        .getSingle();
    return a.id;
  }

  static TxnCategory _toCategory(CategoryRow c) => TxnCategory(
        id: c.id,
        name: c.name,
        iconKey: c.iconKey,
        isIncome: c.isIncome,
        monthlyBudget: c.monthlyBudget,
        colorIndex: c.colorIndex,
        keywords: c.keywords,
      );

  /// [toAccount]: for a transfer's outgoing leg, the receiving account name.
  static Txn _toTxn(TxnRow tx, AccountRow acc, CategoryRow? cat, {String? toAccount}) {
    final transfer = tx.transferId != null;
    return Txn(
      id: tx.id,
      name: tx.note.isNotEmpty
          ? tx.note
          : transfer
              ? 'Chuyển khoản'
              : (cat?.name ?? (tx.amount > 0 ? 'Thu nhập' : 'Chi tiêu')),
      amount: tx.amount,
      account: transfer && toAccount != null ? '${acc.name} → $toAccount' : acc.name,
      accountId: acc.id,
      at: tx.at,
      icon: transfer ? IconRegistry.of('transfer') : IconRegistry.of(cat?.iconKey ?? (tx.amount > 0 ? 'savings' : 'bill')),
      categoryId: tx.categoryId,
      categoryName: cat?.name,
      colorIndex: cat?.colorIndex,
      note: tx.note,
      transferId: tx.transferId,
      recurringId: tx.recurringId,
    );
  }

  static Recurring _toRecurring(RecurringRow r) => Recurring(
        id: r.id,
        name: r.name,
        amount: r.amount,
        frequency: RecurringFrequency.values.where((f) => f.name == r.frequency).firstOrNull ?? RecurringFrequency.monthly,
        nextDue: r.nextDue,
        accountId: r.accountId,
        categoryId: r.categoryId,
        autoRenew: r.autoRenew,
        active: r.active,
      );
}

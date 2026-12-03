import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/dates.dart';
import 'db/database.dart';
import 'models.dart';
import 'repositories/finance_repository.dart';
import 'repositories/habit_repository.dart';
import 'repositories/note_repository.dart';
import 'repositories/task_repository.dart';

/// The single database instance. Overridden in tests with an in-memory DB.
/// Debug builds seed demo data on first creation; release builds start clean.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(seedDemoData: kDebugMode);
  ref.onDispose(db.close);
  return db;
});

// ------------------------------------------------------------ repositories

final taskRepositoryProvider = Provider((ref) => TaskRepository(ref.watch(databaseProvider)));
final habitRepositoryProvider = Provider((ref) => HabitRepository(ref.watch(databaseProvider)));
final financeRepositoryProvider = Provider((ref) => FinanceRepository(ref.watch(databaseProvider)));
final noteRepositoryProvider = Provider((ref) => NoteRepository(ref.watch(databaseProvider)));

// ------------------------------------------------------------ streams

final tasksProvider = StreamProvider<List<Task>>((ref) => ref.watch(taskRepositoryProvider).watchAll());

/// A single top-level task (with subtasks) from [tasksProvider].
final taskByIdProvider = Provider.family<Task?, int>(
  (ref, id) => ref.watch(tasksProvider).value?.where((t) => t.id == id).firstOrNull,
);

final notesProvider = StreamProvider<List<Note>>((ref) => ref.watch(noteRepositoryProvider).watchAll());

/// Tags used by tasks, most used first (for Quick Add suggestions).
final usedTagsProvider = Provider<List<String>>((ref) {
  final counts = <String, int>{};
  void visit(Task t) {
    for (final tag in t.tags) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
    t.subtasks.forEach(visit);
  }

  (ref.watch(tasksProvider).value ?? const <Task>[]).forEach(visit);
  return (counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!)));
});

final habitsProvider = StreamProvider<List<Habit>>((ref) => ref.watch(habitRepositoryProvider).watchAll());

final accountsProvider = StreamProvider<List<Account>>((ref) => ref.watch(financeRepositoryProvider).watchAccounts());

/// Including archived accounts (for the accounts screen).
final allAccountsProvider =
    StreamProvider<List<Account>>((ref) => ref.watch(financeRepositoryProvider).watchAccounts(includeArchived: true));

final categoriesProvider = StreamProvider<List<TxnCategory>>((ref) => ref.watch(financeRepositoryProvider).watchCategories());

final recentTxnsProvider = StreamProvider<List<Txn>>((ref) => ref.watch(financeRepositoryProvider).watchRecent());

final recurringsProvider = StreamProvider<List<Recurring>>((ref) => ref.watch(financeRepositoryProvider).watchRecurrings());

final billsProvider = StreamProvider<List<Bill>>((ref) => ref.watch(financeRepositoryProvider).watchUpcomingBills());

final spentTodayProvider = StreamProvider<int>((ref) => ref.watch(financeRepositoryProvider).watchSpentOn(today()));

// ------------------------------------------------------------ by month

/// Month shown on the finance screens (first day of the month).
class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => startOfMonth(DateTime.now());

  void set(DateTime month) => state = startOfMonth(month);
  void previous() => state = DateTime(state.year, state.month - 1);
  void next() => state = DateTime(state.year, state.month + 1);
}

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

/// Keys are the first day of a month.
final monthSummaryProvider =
    StreamProvider.family<MonthSummary, DateTime>((ref, month) => ref.watch(financeRepositoryProvider).watchMonthSummary(month));

final budgetsProvider =
    StreamProvider.family<List<Budget>, DateTime>((ref, month) => ref.watch(financeRepositoryProvider).watchBudgets(month));

final monthTxnsProvider =
    StreamProvider.family<List<Txn>, DateTime>((ref, month) => ref.watch(financeRepositoryProvider).watchTxns(month: month));

/// (month, income?) → totals per category, largest first.
final categoryTotalsProvider = StreamProvider.family<List<CategoryTotal>, (DateTime, bool)>(
  (ref, key) => ref.watch(financeRepositoryProvider).watchCategoryTotals(key.$1, income: key.$2),
);

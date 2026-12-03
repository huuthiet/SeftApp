import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/dates.dart';
import 'db/database.dart';
import 'models.dart';
import 'repositories/finance_repository.dart';
import 'repositories/habit_repository.dart';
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

// ------------------------------------------------------------ streams

final tasksProvider = StreamProvider<List<Task>>((ref) => ref.watch(taskRepositoryProvider).watchAll());

/// A single top-level task (with subtasks) from [tasksProvider].
final taskByIdProvider = Provider.family<Task?, int>(
  (ref, id) => ref.watch(tasksProvider).value?.where((t) => t.id == id).firstOrNull,
);

final habitsProvider = StreamProvider<List<Habit>>((ref) => ref.watch(habitRepositoryProvider).watchAll());

final accountsProvider = StreamProvider<List<Account>>((ref) => ref.watch(financeRepositoryProvider).watchAccounts());

final recentTxnsProvider = StreamProvider<List<Txn>>((ref) => ref.watch(financeRepositoryProvider).watchRecent());

final monthSummaryProvider =
    StreamProvider<MonthSummary>((ref) => ref.watch(financeRepositoryProvider).watchMonthSummary(DateTime.now()));

final budgetsProvider = StreamProvider<List<Budget>>((ref) => ref.watch(financeRepositoryProvider).watchBudgets(DateTime.now()));

final billsProvider = StreamProvider<List<Bill>>((ref) => ref.watch(financeRepositoryProvider).watchUpcomingBills());

final spentTodayProvider = StreamProvider<int>((ref) => ref.watch(financeRepositoryProvider).watchSpentOn(today()));

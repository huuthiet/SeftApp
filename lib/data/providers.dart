import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/dates.dart';
import 'db/database.dart';
import 'finance_period.dart';
import 'goals.dart';
import 'insights.dart';
import 'models.dart';
import 'phase3.dart';
import 'repositories/finance_repository.dart';
import 'repositories/habit_repository.dart';
import 'repositories/note_repository.dart';
import 'repositories/phase2_repository.dart';
import 'repositories/phase3_repository.dart';
import 'repositories/task_repository.dart';
import 'review.dart';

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

/// Cancelled tasks ("Đã huỷ"), newest first. Not part of [tasksProvider].
final cancelledTasksProvider = StreamProvider<List<Task>>((ref) => ref.watch(taskRepositoryProvider).watchCancelled());

/// A single top-level task (with subtasks) from [tasksProvider].
final taskByIdProvider = Provider.family<Task?, int>(
  (ref, id) =>
      ref.watch(tasksProvider).value?.where((t) => t.id == id).firstOrNull ??
      ref.watch(cancelledTasksProvider).value?.where((t) => t.id == id).firstOrNull,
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

/// Period shown on the finance screens: a month (default: this one), a
/// range of months, a year or everything.
class SelectedPeriod extends Notifier<FinancePeriod> {
  @override
  FinancePeriod build() => FinancePeriod.thisMonth();

  void set(FinancePeriod p) => state = p;
  void setMonth(DateTime month) => state = FinancePeriod.month(month);
  void previous() => state = state.previous ?? state;
  void next() => state = state.next ?? state;
}

final selectedPeriodProvider = NotifierProvider<SelectedPeriod, FinancePeriod>(SelectedPeriod.new);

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

/// Same data for the period picked in [selectedPeriodProvider]. Changing it
/// re-runs the *same* provider, which keeps showing the previous numbers
/// until the new ones arrive — a family keyed by period starts empty for
/// each new one (a flash of "0đ").
final selectedSummaryProvider = StreamProvider<MonthSummary>((ref) {
  final p = ref.watch(selectedPeriodProvider);
  return ref.watch(financeRepositoryProvider).watchSummaryBetween(p.from, p.to);
});

/// The same length right before (for "vs last period"); zero for "Tất cả".
final selectedPrevSummaryProvider = StreamProvider<MonthSummary>((ref) {
  final prev = ref.watch(selectedPeriodProvider).previous;
  if (prev == null) return Stream.value(const MonthSummary(income: 0, expense: 0));
  return ref.watch(financeRepositoryProvider).watchSummaryBetween(prev.from, prev.to);
});

/// Budgets are monthly: only for a single month (empty otherwise).
final selectedBudgetsProvider = StreamProvider<List<Budget>>((ref) {
  final p = ref.watch(selectedPeriodProvider);
  if (!p.isMonth) return Stream.value(const <Budget>[]);
  return ref.watch(financeRepositoryProvider).watchBudgets(p.from);
});

final selectedTxnsProvider = StreamProvider<List<Txn>>((ref) {
  final p = ref.watch(selectedPeriodProvider);
  return ref.watch(financeRepositoryProvider).watchTxns(from: p.from, to: p.to);
});

/// income? → totals per category for the selected period, largest first.
final selectedCategoryTotalsProvider = StreamProvider.family<List<CategoryTotal>, bool>((ref, income) {
  final p = ref.watch(selectedPeriodProvider);
  return ref.watch(financeRepositoryProvider).watchCategoryTotalsBetween(p.from, p.to, income: income);
});

// ------------------------------------------------------------ phase 2

final goalRepositoryProvider = Provider((ref) => GoalRepository(ref.watch(databaseProvider)));
final journalRepositoryProvider = Provider((ref) => JournalRepository(ref.watch(databaseProvider)));
final eventRepositoryProvider = Provider((ref) => EventRepository(ref.watch(databaseProvider)));
final reviewRepositoryProvider = Provider((ref) => ReviewRepository(ref.watch(databaseProvider)));

final goalsProvider = StreamProvider<List<Goal>>((ref) => ref.watch(goalRepositoryProvider).watchAll());

/// Every goal with its live progress (habits, tasks and balances included).
final goalProgressProvider = Provider<List<GoalProgress>>((ref) {
  final goals = ref.watch(goalsProvider).value ?? const <Goal>[];
  final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
  final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
  final accounts = ref.watch(allAccountsProvider).value ?? const <Account>[];
  final now = DateTime.now();
  return [for (final g in goals) GoalProgress.of(g, now: now, habits: habits, tasks: tasks, accounts: accounts)];
});

/// Daily mood / energy / journal, newest first.
final dailyLogsProvider = StreamProvider<List<DailyLog>>((ref) => ref.watch(journalRepositoryProvider).watchAll());

final todayLogProvider = Provider<DailyLog?>((ref) {
  final t = today();
  return ref.watch(dailyLogsProvider).value?.where((l) => l.day == t).firstOrNull;
});

/// Events overlapping [from, to).
final eventsProvider = StreamProvider.family<List<CalendarEvent>, (DateTime, DateTime)>(
  (ref, range) => ref.watch(eventRepositoryProvider).watchRange(range.$1, range.$2),
);

/// Spending per day in [from, to).
final dailySpendingProvider = StreamProvider.family<Map<DateTime, int>, (DateTime, DateTime)>(
  (ref, range) => ref.watch(financeRepositoryProvider).watchDailySpending(range.$1, range.$2),
);

final reviewNotesProvider =
    StreamProvider.family<ReviewNotes, ReviewPeriod>((ref, p) => ref.watch(reviewRepositoryProvider).watch(p));

/// Income / expense and top spending categories in [from, to).
final summaryBetweenProvider = StreamProvider.family<MonthSummary, (DateTime, DateTime)>(
  (ref, r) => ref.watch(financeRepositoryProvider).watchSummaryBetween(r.$1, r.$2),
);
final categoryTotalsBetweenProvider = StreamProvider.family<List<CategoryTotal>, (DateTime, DateTime)>(
  (ref, r) => ref.watch(financeRepositoryProvider).watchCategoryTotalsBetween(r.$1, r.$2),
);

// ------------------------------------------------------------ phase 3

final focusRepositoryProvider = Provider((ref) => FocusRepository(ref.watch(databaseProvider)));
final healthRepositoryProvider = Provider((ref) => HealthRepository(ref.watch(databaseProvider)));
final gymRepositoryProvider = Provider((ref) => GymRepository(ref.watch(databaseProvider)));
final flashcardRepositoryProvider = Provider((ref) => FlashcardRepository(ref.watch(databaseProvider)));
final bookRepositoryProvider = Provider((ref) => BookRepository(ref.watch(databaseProvider)));
final shoppingRepositoryProvider = Provider((ref) => ShoppingRepository(ref.watch(databaseProvider)));
final vehicleRepositoryProvider = Provider((ref) => VehicleRepository(ref.watch(databaseProvider)));
final splitRepositoryProvider = Provider((ref) => SplitRepository(ref.watch(databaseProvider)));

final focusSessionsProvider = StreamProvider<List<FocusSession>>((ref) => ref.watch(focusRepositoryProvider).watchAll());

/// XP, level and badges from every module.
final progressionProvider = Provider<Progression>((ref) => Progression.build(
      tasks: ref.watch(tasksProvider).value ?? const [],
      habits: ref.watch(habitsProvider).value ?? const [],
      focus: ref.watch(focusSessionsProvider).value ?? const [],
      logs: ref.watch(dailyLogsProvider).value ?? const [],
      goalsDone: ref.watch(goalProgressProvider).where((g) => g.done).length,
    ));

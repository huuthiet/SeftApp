import 'package:go_router/go_router.dart';

import '../features/finance/accounts_screen.dart';
import '../features/finance/categories_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/finance/recurring_screen.dart';
import '../features/finance/report_screen.dart';
import '../features/finance/txn_edit_screen.dart';
import '../features/habits/habit_detail_screen.dart';
import '../features/habits/habit_edit_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/shell/daily_maintenance.dart';
import '../features/tasks/task_detail_screen.dart';
import '../features/tasks/tasks_screen.dart';
import '../features/today/today_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/today',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => DailyMaintenance(child: AppShell(shell: shell)),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/tasks', builder: (_, _) => const TasksScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/habits', builder: (_, _) => const HabitsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/finance', builder: (_, _) => const FinanceScreen())]),
      ],
    ),
    // Full-screen pages above the tab bar.
    GoRoute(
      path: '/task/:id',
      builder: (_, state) => TaskDetailScreen(id: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
    // Notes
    GoRoute(path: '/notes', builder: (_, _) => const NotesScreen()),
    GoRoute(path: '/note/new', builder: (_, _) => const NoteEditScreen()),
    GoRoute(path: '/note/:id', builder: (_, state) => NoteEditScreen(id: int.parse(state.pathParameters['id']!))),
    GoRoute(path: '/habit/new', builder: (_, _) => const HabitEditScreen()),
    // Finance
    GoRoute(
      path: '/txn/new',
      builder: (_, state) => TxnEditScreen(
        initialType: TxnType.values.where((t) => t.name == state.uri.queryParameters['type']).firstOrNull ?? TxnType.expense,
      ),
    ),
    GoRoute(path: '/txn/:id', builder: (_, state) => TxnEditScreen(id: int.parse(state.pathParameters['id']!))),
    GoRoute(path: '/finance/accounts', builder: (_, _) => const AccountsScreen()),
    GoRoute(path: '/finance/categories', builder: (_, _) => const CategoriesScreen()),
    GoRoute(path: '/finance/recurring', builder: (_, _) => const RecurringScreen()),
    GoRoute(path: '/finance/report', builder: (_, _) => const ReportScreen()),
    GoRoute(
      path: '/finance/transactions',
      builder: (_, state) => TransactionsScreen(categoryId: int.tryParse(state.uri.queryParameters['category'] ?? '')),
    ),
    GoRoute(
      path: '/habit/:id',
      builder: (_, state) => HabitDetailScreen(id: int.parse(state.pathParameters['id']!)),
      routes: [
        GoRoute(
          path: 'edit',
          builder: (_, state) => HabitEditScreen(id: int.parse(state.pathParameters['id']!)),
        ),
      ],
    ),
  ],
);

import 'package:go_router/go_router.dart';

import '../features/finance/finance_screen.dart';
import '../features/habits/habit_detail_screen.dart';
import '../features/habits/habit_edit_screen.dart';
import '../features/habits/habits_screen.dart';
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
    GoRoute(path: '/habit/new', builder: (_, _) => const HabitEditScreen()),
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

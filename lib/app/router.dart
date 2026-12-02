import 'package:go_router/go_router.dart';

import '../features/finance/finance_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/tasks/tasks_screen.dart';
import '../features/today/today_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/today',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/tasks', builder: (_, _) => const TasksScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/habits', builder: (_, _) => const HabitsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/finance', builder: (_, _) => const FinanceScreen())]),
      ],
    ),
  ],
);

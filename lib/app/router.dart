import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/responsive.dart';
import 'transitions.dart';
import '../core/utils/dates.dart';
import '../features/achievements/achievements_screen.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/modules/books_screen.dart';
import '../features/modules/flashcards_screen.dart';
import '../features/modules/gym_screen.dart';
import '../features/modules/health_screen.dart';
import '../features/modules/shopping_screen.dart';
import '../features/modules/split_screen.dart';
import '../features/modules/vehicle_screen.dart';
import '../features/finance/accounts_screen.dart';
import '../features/finance/categories_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/finance/recurring_screen.dart';
import '../features/finance/report_screen.dart';
import '../features/finance/txn_edit_screen.dart';
import '../features/habits/habit_detail_screen.dart';
import '../features/habits/habit_edit_screen.dart';
import '../features/goals/goals_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/jira/jira_board_screen.dart';
import '../features/jira/jira_issue_screen.dart';
import '../features/jira/jira_login_screen.dart';
import '../features/journal/journal_screen.dart';
import '../features/more/more_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/review/review_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/shell/daily_maintenance.dart';
import '../features/tasks/task_detail_screen.dart';
import '../features/tasks/tasks_screen.dart';
import '../features/today/today_screen.dart';
import '../data/review.dart';

/// A full-screen page above the tab bar, kept to a readable width on
/// tablets / web.
GoRoute _page(String path, Widget Function(GoRouterState state) build, {List<RouteBase> routes = const []}) => GoRoute(
  path: path,
  builder: (_, state) => MaxWidth(child: build(state)),
  routes: routes,
);

int _id(GoRouterState s) => int.parse(s.pathParameters['id']!);

final appRouter = GoRouter(initialLocation: '/today', routes: appRoutes());

/// Every page of the app. A function so each router gets its own route
/// objects (and navigator keys): the app has one, Widgetbook one per preview.
List<RouteBase> appRoutes() => [
  // The shell limits the tab content width itself.
  StatefulShellRoute(
    builder: (context, state, shell) => DailyMaintenance(child: AppShell(shell: shell)),
    // Tabs slide in the direction of the tab, state kept per branch.
    navigatorContainerBuilder: (context, shell, children) => TabSwitcher(index: shell.currentIndex, children: children),
    branches: [
      StatefulShellBranch(
        routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())],
      ),
      StatefulShellBranch(
        routes: [GoRoute(path: '/tasks', builder: (_, _) => const TasksScreen())],
      ),
      StatefulShellBranch(
        routes: [GoRoute(path: '/habits', builder: (_, _) => const HabitsScreen())],
      ),
      StatefulShellBranch(
        routes: [GoRoute(path: '/finance', builder: (_, _) => const FinanceScreen())],
      ),
    ],
  ),
  _page('/task/:id', (s) => TaskDetailScreen(id: _id(s))),
  _page('/settings', (_) => const SettingsScreen()),
  _page('/more', (_) => const MoreScreen()),
  // Phase 2
  _page('/calendar', (_) => const CalendarScreen()),
  _page('/goals', (_) => const GoalsScreen()),
  _page('/goal/new', (_) => const GoalEditScreen()),
  _page('/goal/:id', (s) => GoalEditScreen(id: _id(s))),
  _page('/journal', (_) => const JournalScreen()),
  // /journal/2026-12-03
  _page('/journal/:day', (s) => JournalEditScreen(day: DateTime.tryParse(s.pathParameters['day']!) ?? today())),
  _page('/review', (s) => ReviewScreen(kind: s.uri.queryParameters['kind'] == 'month' ? ReviewKind.month : ReviewKind.week)),
  _page('/insights', (_) => const InsightsScreen()),
  // Phase 3
  _page('/focus', (s) => FocusScreen(taskId: int.tryParse(s.uri.queryParameters['task'] ?? ''))),
  _page('/achievements', (_) => const AchievementsScreen()),
  _page('/m/health', (_) => const HealthScreen()),
  _page('/m/gym', (_) => const GymScreen()),
  _page('/m/flashcards', (_) => const FlashcardsScreen()),
  _page('/m/flashcards/:id', (s) => DeckScreen(id: _id(s))),
  _page('/m/flashcards/:id/review', (s) => ReviewCardsScreen(deckId: _id(s))),
  _page('/m/books', (_) => const BooksScreen()),
  _page('/m/shopping', (_) => const ShoppingScreen()),
  _page('/m/vehicle', (_) => const VehicleScreen()),
  _page('/m/split', (_) => const SplitScreen()),
  _page('/m/split/:id', (s) => SplitGroupScreen(id: _id(s))),
  // Jira: the board uses the full width (columns side by side on tablets).
  GoRoute(path: '/jira', builder: (_, _) => const JiraHomeScreen()),
  _page('/jira/login', (_) => const JiraLoginScreen()),
  // Full width: two columns like Jira web on tablets (the screen limits itself).
  GoRoute(path: '/jira/issue/:key', builder: (_, s) => JiraIssueScreen(issueKey: s.pathParameters['key']!)),
  // Notes
  _page('/notes', (_) => const NotesScreen()),
  _page('/note/new', (_) => const NoteEditScreen()),
  _page('/note/:id', (s) => NoteEditScreen(id: _id(s))),
  // Habits
  _page('/habit/new', (_) => const HabitEditScreen()),
  _page(
    '/habit/:id',
    (s) => HabitDetailScreen(id: _id(s)),
    routes: [_page('edit', (s) => HabitEditScreen(id: _id(s)))],
  ),
  // Finance
  _page(
    '/txn/new',
    (s) => TxnEditScreen(initialType: TxnType.values.where((t) => t.name == s.uri.queryParameters['type']).firstOrNull ?? TxnType.expense),
  ),
  _page('/txn/:id', (s) => TxnEditScreen(id: _id(s))),
  _page('/finance/accounts', (_) => const AccountsScreen()),
  _page('/finance/categories', (_) => const CategoriesScreen()),
  _page('/finance/recurring', (_) => const RecurringScreen()),
  _page('/finance/report', (_) => const ReportScreen()),
  _page('/finance/transactions', (s) => TransactionsScreen(categoryId: int.tryParse(s.uri.queryParameters['category'] ?? ''))),
];

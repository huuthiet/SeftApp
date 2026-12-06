import 'package:go_router/go_router.dart';

extension GoRouterPopOr on GoRouter {
  /// Pops the current page, or goes to [fallback] when there is nothing to
  /// pop back to (e.g. the page was opened straight from a web URL or after
  /// a restart).
  void popOr(String fallback) => canPop() ? pop() : go(fallback);
}

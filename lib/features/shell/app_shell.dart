import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/responsive.dart';
import '../quick_add/quick_add_sheet.dart';

/// Bottom tab bar with 4 tabs + center FAB (Figma component "TabBar").
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'Hôm nay'),
    (Icons.check_box_outlined, Icons.check_box_rounded, 'Việc'),
    (Icons.local_fire_department_outlined, Icons.local_fire_department_rounded, 'Thói quen'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Tài chính'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tab(int i) {
      final (icon, activeIcon, label) = _tabs[i];
      final active = shell.currentIndex == i;
      final color = active ? c.primary : c.textMuted;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          child: InkWell(
            onTap: () => shell.goBranch(i, initialLocation: i == shell.currentIndex),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(active ? activeIcon : icon, color: color, size: 24),
                  const SizedBox(height: 4),
                  // Shrinks rather than truncating when the text is very large.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.caption.copyWith(color: color, fontWeight: active ? FontWeight.w600 : FontWeight.w400),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: MaxWidth(child: shell),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
        child: SafeArea(
          top: false,
          // Grows with the text size; labels capped at 130% so 4 tabs + FAB fit.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64, maxWidth: kMaxContentWidth),
                child: Row(
                  children: [
                    tab(0),
                    tab(1),
                    Expanded(child: Center(heightFactor: 1, child: _Fab(onTap: () => showQuickAddSheet(context)))),
                    tab(2),
                    tab(3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Fab extends StatelessWidget {
  const _Fab({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Material(
        color: c.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 52, height: 52, child: Icon(Icons.add_rounded, color: c.onPrimary, size: 28)),
        ),
      ),
    );
  }
}

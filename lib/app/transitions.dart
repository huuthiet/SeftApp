import 'package:material_ui/material_ui.dart';

/// Page transition for every platform: the new page slides in a little
/// (24 px) while fading in; the page below stays opaque and drifts 24 px
/// the other way. Nothing behind ever shows through, so no flash (the
/// Android default dims the old page; web/Windows zooms).
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  static const distance = 24.0;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 250);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // System "remove animations": switch instantly.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final below = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, below]),
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(distance * (1 - enter.value) - distance * below.value, 0),
        child: Opacity(opacity: enter.value.clamp(0.0, 1.0), child: child),
      ),
    );
  }
}

/// Tab content for `StatefulShellRoute`: slides in the direction of the
/// tab (a tab to the right comes in from the right) with a cross-fade.
/// Every branch stays mounted with the same widget structure, so scroll
/// position and pushed pages survive switching.
class TabSwitcher extends StatefulWidget {
  const TabSwitcher({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<TabSwitcher> createState() => _TabSwitcherState();
}

class _TabSwitcherState extends State<TabSwitcher> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late final _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  int? _from;

  /// Fraction of the width the content travels.
  static const _travel = 0.18;

  @override
  void didUpdateWidget(TabSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = old.index;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      return AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final t = _t.value;
          final animating = _from != null && _from != widget.index && _c.value < 1;
          final dir = _from == null ? 0.0 : (widget.index > _from! ? 1.0 : -1.0);
          final dx = box.maxWidth * _travel;
          return Stack(fit: StackFit.expand, children: [
            for (var i = 0; i < widget.children.length; i++)
              () {
                final current = i == widget.index;
                final leaving = animating && i == _from;
                final offset = current ? dir * dx * (1 - t) : (leaving ? -dir * dx * t : 0.0);
                final opacity = current ? (animating ? t : 1.0) : (leaving ? (1 - t * 1.6).clamp(0.0, 1.0) : 0.0);
                // Same widget types for every branch, always: keeps state.
                return Offstage(
                  key: ValueKey(i),
                  offstage: !current && !leaving,
                  child: TickerMode(
                    enabled: current,
                    child: IgnorePointer(
                      ignoring: !current,
                      child: Transform.translate(
                        offset: Offset(offset, 0),
                        child: Opacity(opacity: opacity, child: widget.children[i]),
                      ),
                    ),
                  ),
                );
              }(),
          ]);
        },
      );
    });
  }
}

import 'package:material_ui/material_ui.dart';

/// Page transition for every platform: the page slides in from the right
/// over the current one and slides back out the same way, staying **fully
/// opaque** with a soft shadow on its leading edge. The page below drifts a
/// little to the left and back; it is never dimmed.
///
/// Earlier versions faded the page in / out: for a few frames both pages
/// showed through each other, which read as a "flicker" (and the Android
/// default dims the old page; web zooms).
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  /// How far the page below drifts, as a fraction of the width.
  static const parallax = 0.2;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  static const _shadow = [BoxShadow(color: Color(0x40000000), blurRadius: 24)];

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    // System "remove animations": switch instantly.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInOutCubic);
    final below = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInOutCubic);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, below]),
      child: child,
      builder: (context, child) {
        final moving = enter.value < 1;
        return FractionalTranslation(
          translation: Offset((1 - enter.value) - parallax * below.value, 0),
          child: moving
              ? DecoratedBox(
                  decoration: const BoxDecoration(boxShadow: _shadow),
                  child: child,
                )
              : child,
        );
      },
    );
  }
}

/// Tab content for `StatefulShellRoute`: the tabs slide side by side like
/// pages (a tab to the right comes in from the right while the old one
/// leaves to the left), both fully opaque. A cross-fade showed both tabs
/// through each other for a few frames, which read as a flicker.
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
    return LayoutBuilder(
      builder: (context, box) {
        return AnimatedBuilder(
          animation: _t,
          builder: (context, _) {
            final t = _t.value;
            final animating = _from != null && _from != widget.index && _c.value < 1;
            final dir = _from == null ? 0.0 : (widget.index > _from! ? 1.0 : -1.0);
            final dx = box.maxWidth;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < widget.children.length; i++)
                    () {
                      final current = i == widget.index;
                      final leaving = animating && i == _from;
                      final offset = current ? dir * dx * (1 - t) : (leaving ? -dir * dx * t : 0.0);
                      // Same widget types for every branch, always: keeps state.
                      return Offstage(
                        key: ValueKey(i),
                        offstage: !current && !leaving,
                        child: TickerMode(
                          enabled: current,
                          child: IgnorePointer(
                            ignoring: !current,
                            child: Transform.translate(offset: Offset(offset, 0), child: widget.children[i]),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

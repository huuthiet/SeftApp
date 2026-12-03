import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Content column width on tablets / web.
const kMaxContentWidth = 680.0;

/// Whether the user picked a large system text size (≥ 130%).
bool isLargeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) >= 13;

/// Centers [child] in a column at most [kMaxContentWidth] wide; the page
/// background fills the sides. No-op on phones.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.maxWidth = kMaxContentWidth});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.colors.bg,
        child: Center(
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
        ),
      );
}

/// Equal-width tiles in as many columns as fit (each at least
/// [minTileWidth], scaled with the text size), wrapping to more rows.
class AdaptiveGrid extends StatelessWidget {
  const AdaptiveGrid({super.key, required this.children, this.minTileWidth = 80, this.spacing = 8});
  final List<Widget> children;
  final double minTileWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final min = MediaQuery.textScalerOf(context).scale(minTileWidth);
    return LayoutBuilder(builder: (context, box) {
      final fit = ((box.maxWidth + spacing) / (min + spacing)).floor().clamp(1, children.length);
      // Balance the rows: 4 items in 3 columns -> 2 + 2.
      final rows = (children.length / fit).ceil();
      final cols = (children.length / rows).ceil();
      return Column(children: [
        for (var r = 0; r < rows; r++) ...[
          if (r > 0) SizedBox(height: spacing),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < cols; i++) ...[
                if (i > 0) SizedBox(width: spacing),
                Expanded(child: r * cols + i < children.length ? children[r * cols + i] : const SizedBox.shrink()),
              ],
            ]),
          ),
        ],
      ]);
    });
  }
}

/// A label and a value on one line when they fit, otherwise the value
/// moves under the label (instead of overflowing with large text).
class LabelValue extends StatelessWidget {
  const LabelValue({super.key, required this.label, required this.value});
  final Widget label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 2,
        children: [label, value],
      );
}

/// Friendly empty state: icon, title, hint and an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Smaller version for a section inside a screen.
  final bool compact;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = color ?? c.primary;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 16 : 40, horizontal: 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: compact ? 44 : 64,
          height: compact ? 44 : 64,
          decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), shape: BoxShape.circle),
          child: Icon(icon, size: compact ? 22 : 30, color: tint),
        ),
        SizedBox(height: compact ? 10 : 14),
        Text(title, textAlign: TextAlign.center, style: (compact ? AppText.bodyMedium : AppText.headline).copyWith(color: c.text)),
        if (message != null) ...[
          const SizedBox(height: 4),
          Text(message!, textAlign: TextAlign.center, style: AppText.body.copyWith(color: c.textMuted)),
        ],
        if (actionLabel != null && onAction != null) ...[
          SizedBox(height: compact ? 10 : 16),
          compact
              ? TextButton.icon(onPressed: onAction, icon: const Icon(Icons.add_rounded, size: 18), label: Text(actionLabel!))
              : FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.add_rounded, size: 18), label: Text(actionLabel!)),
        ],
      ]),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Rounded surface card (Figma: surface + radius/md|lg).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = AppRadius.md, this.color, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? context.colors.surface,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Round 24px checkbox (Figma component "Checkbox").
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({super.key, required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: value ? c.primary : Colors.transparent,
            border: value ? null : Border.all(color: c.textMuted, width: 2),
          ),
          child: value ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary) : null,
        ),
      ),
    );
  }
}

/// Small pill label, e.g. "#work" (Figma component "Chip").
class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Text(label, style: AppText.caption.copyWith(color: c.primary)),
    );
  }
}

/// Square/circle tinted icon container used by habit & transaction rows.
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, required this.color, required this.background, this.size = 40, this.circle = false});

  final IconData icon;
  final Color color;
  final Color background;
  final double size;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

class AppProgressBar extends StatelessWidget {
  const AppProgressBar({super.key, required this.value, this.color, this.track, this.height = 6});
  final double value;
  final Color? color;
  final Color? track;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1).toDouble(),
        minHeight: height,
        color: color ?? c.primary,
        backgroundColor: track ?? c.surface2,
      ),
    );
  }
}

/// "Việc cần làm (4) ............ Xem tất cả"
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.count, this.action, this.onAction});
  final String title;
  final String? count;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.headline.copyWith(color: c.text)),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
                  child: Text(count!, style: AppText.caption.copyWith(color: c.textMuted)),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: AppText.label.copyWith(color: c.primary)),
            ),
        ],
      ),
    );
  }
}

/// Circular 40px icon button on surface (e.g. bell, search).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, this.onPressed, this.filled = false});
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: filled ? c.primary : c.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 22, color: filled ? c.onPrimary : c.text),
        ),
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/icon_registry.dart';

/// "‹ Tháng 12/2026 ›" switcher. Next is disabled past the current month.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({super.key, required this.month, required this.onPrevious, required this.onNext});
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(20),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Tháng trước',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.chevron_left_rounded, color: c.text),
          onPressed: onPrevious,
        ),
        Text('Tháng ${month.month}${month.year != now.year ? '/${month.year}' : ''}', style: AppText.label.copyWith(color: c.text)),
        IconButton(
          tooltip: 'Tháng sau',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.chevron_right_rounded, color: isCurrent ? c.border : c.text),
          onPressed: isCurrent ? null : onNext,
        ),
      ]),
    );
  }
}

/// Category icon in its palette color.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.iconKey, this.colorIndex, this.isIncome = false, this.size = 36});
  final String iconKey;
  final int? colorIndex;
  final bool isIncome;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = c.seriesAt(colorIndex, isIncome ? c.success : c.warning);
    return IconBadge(
      icon: IconRegistry.of(iconKey),
      color: color,
      background: color.withValues(alpha: 0.14),
      size: size,
    );
  }
}

/// One row of a ranked bar list: icon · name · amount, then a bar scaled to
/// [max]. Single series → one hue for every bar; identity is the label.
class CategoryBarRow extends StatelessWidget {
  const CategoryBarRow({
    super.key,
    required this.iconKey,
    required this.name,
    required this.amount,
    required this.max,
    this.colorIndex,
    this.share,
    this.onTap,
  });
  final String iconKey;
  final String name;
  final int amount;
  final int max;
  final int? colorIndex;

  /// Share of the total (0..1), shown as a percentage.
  final double? share;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          CategoryBadge(iconKey: iconKey, colorIndex: colorIndex, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Amount moves under the name when both don't fit (large text).
              isLargeText(context)
                  ? LabelValue(
                      label: Text(name, style: AppText.bodyMedium.copyWith(color: c.text)),
                      value: Text(
                        '${share != null ? '${(share! * 100).round()}%  ' : ''}${formatVnd(amount)}',
                        style: AppText.label.copyWith(color: c.text),
                      ),
                    )
                  : Row(children: [
                      Expanded(
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(color: c.text)),
                      ),
                      if (share != null) ...[
                        Text('${(share! * 100).round()}%', style: AppText.caption.copyWith(color: c.textMuted)),
                        const SizedBox(width: 8),
                      ],
                      Text(formatVnd(amount), style: AppText.label.copyWith(color: c.text)),
                    ]),
              const SizedBox(height: 6),
              // Data-end rounded bar on a recessive track.
              LayoutBuilder(builder: (context, box) {
                final w = max <= 0 ? 0.0 : box.maxWidth * (amount / max).clamp(0.0, 1.0);
                return Stack(children: [
                  Container(height: 6, decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(3))),
                  Container(
                    height: 6,
                    width: w < 4 && amount > 0 ? 4 : w,
                    decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(3)),
                  ),
                ]);
              }),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// "+12% so với tháng trước" — up is bad for expense, good for income.
class DeltaText extends StatelessWidget {
  const DeltaText({super.key, required this.current, required this.previous, this.upIsGood = false});
  final int current;
  final int previous;
  final bool upIsGood;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (previous == 0) {
      return Text(current == 0 ? 'Chưa có dữ liệu' : 'Tháng trước: 0đ', style: AppText.caption.copyWith(color: c.textMuted));
    }
    final pct = ((current - previous) / previous * 100).round();
    if (pct == 0) return Text('Bằng tháng trước', style: AppText.caption.copyWith(color: c.textMuted));
    final up = pct > 0;
    final good = up == upIsGood;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 12, color: good ? c.success : c.danger),
      const SizedBox(width: 2),
      Flexible(
        child: Text('${pct.abs()}% so với tháng trước',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: good ? c.success : c.danger)),
      ),
    ]);
  }
}

/// Numeric keypad for VND amounts (digits, 000, backspace).
class MoneyKeypad extends StatelessWidget {
  const MoneyKeypad({super.key, required this.value, required this.onChanged});

  /// Current amount (positive).
  final int value;
  final ValueChanged<int> onChanged;

  static const _max = 999999999999;

  void _press(String key) {
    HapticFeedback.selectionClick();
    switch (key) {
      case '⌫':
        onChanged(value ~/ 10);
      case '000':
        if (value != 0 && value * 1000 <= _max) onChanged(value * 1000);
      default:
        final next = value * 10 + int.parse(key);
        if (next <= _max) onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '000', '0', '⌫'];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.3,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: [
        for (final k in keys)
          Material(
            color: k == '⌫' ? c.surface2 : c.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => _press(k),
              onLongPress: k == '⌫' ? () => onChanged(0) : null,
              child: Center(
                child: k == '⌫'
                    ? Icon(Icons.backspace_outlined, color: c.text, size: 22)
                    : Text(k, style: AppText.title.copyWith(color: c.text)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Text field that edits a VND amount with thousand separators.
class MoneyField extends StatefulWidget {
  const MoneyField({super.key, required this.initial, required this.onChanged, this.label, this.allowNegative = false});
  final int? initial;
  final ValueChanged<int?> onChanged;
  final String? label;
  final bool allowNegative;

  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  late final _controller = TextEditingController(text: widget.initial == null ? '' : formatVnd(widget.initial!).replaceAll('đ', ''));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: _controller,
      keyboardType: TextInputType.numberWithOptions(signed: widget.allowNegative),
      inputFormatters: [_ThousandsFormatter(allowNegative: widget.allowNegative)],
      style: AppText.bodyMedium.copyWith(color: c.text),
      decoration: InputDecoration(fillColor: c.surface, labelText: widget.label, suffixText: 'đ'),
      onChanged: (v) => widget.onChanged(parseVnd(v)),
    );
  }
}

/// "1.500.000" / "−50.000" → int; empty → null.
int? parseVnd(String text) {
  final negative = text.trim().startsWith('-') || text.trim().startsWith('−');
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  final v = int.parse(digits);
  return negative ? -v : v;
}

class _ThousandsFormatter extends TextInputFormatter {
  _ThousandsFormatter({this.allowNegative = false});
  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final v = parseVnd(newValue.text);
    final negative = allowNegative && (newValue.text.startsWith('-') || newValue.text.startsWith('−'));
    if (v == null) return TextEditingValue(text: negative ? '-' : '', selection: TextSelection.collapsed(offset: negative ? 1 : 0));
    final body = formatVnd(v.abs()).replaceAll('đ', '');
    final text = negative ? '-$body' : body;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

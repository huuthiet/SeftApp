import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/finance_period.dart';
import '../../data/icon_registry.dart';
import '../../data/providers.dart';

/// "‹ Tháng 12 ›" switcher for the finance screens. The arrows step by the
/// same length (month, range, year); tapping the label opens [showPeriodPicker]
/// (month / several months / year / all). Next stops at the current period.
class PeriodSwitcher extends ConsumerWidget {
  const PeriodSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final period = ref.watch(selectedPeriodProvider);
    final notifier = ref.read(selectedPeriodProvider.notifier);
    final canPrev = period.previous != null;
    final canNext = period.next != null && !period.includesNow();
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(20),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (canPrev)
          IconButton(
            tooltip: 'Kỳ trước',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.chevron_left_rounded, color: c.text),
            onPressed: notifier.previous,
          ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showPeriodPicker(context, ref),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: canPrev ? 2 : 12, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(period.label(), style: AppText.label.copyWith(color: c.text)),
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: c.textMuted),
            ]),
          ),
        ),
        if (canPrev)
          IconButton(
            tooltip: 'Kỳ sau',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.chevron_right_rounded, color: canNext ? c.text : c.border),
            onPressed: canNext ? notifier.next : null,
          )
        else
          const SizedBox(width: 4),
      ]),
    );
  }
}

/// Picks the finance period: one month, several months (a range: tap the
/// first then the last), a year, or everything.
Future<void> showPeriodPicker(BuildContext context, WidgetRef ref) async {
  final picked = await showModalBottomSheet<FinancePeriod>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PeriodPicker(initial: ref.read(selectedPeriodProvider)),
  );
  if (picked != null) ref.read(selectedPeriodProvider.notifier).set(picked);
}

class _PeriodPicker extends StatefulWidget {
  const _PeriodPicker({required this.initial});
  final FinancePeriod initial;

  @override
  State<_PeriodPicker> createState() => _PeriodPickerState();
}

class _PeriodPickerState extends State<_PeriodPicker> {
  late PeriodKind _kind = widget.initial.kind;
  late int _year = (widget.initial.kind == PeriodKind.all ? DateTime.now() : widget.initial.lastMonth).year;

  /// Range being picked in "Nhiều tháng": first tap = start, second = end.
  late DateTime? _rangeStart = widget.initial.kind == PeriodKind.months ? widget.initial.from : null;
  late DateTime? _rangeEnd = widget.initial.kind == PeriodKind.months ? widget.initial.lastMonth : null;

  static const _kinds = {
    PeriodKind.month: 'Tháng',
    PeriodKind.months: 'Nhiều tháng',
    PeriodKind.year: 'Năm',
    PeriodKind.all: 'Tất cả',
  };

  void _tapMonth(DateTime m) {
    if (_kind == PeriodKind.month) {
      Navigator.pop(context, FinancePeriod.month(m));
      return;
    }
    setState(() {
      if (_rangeStart == null || _rangeEnd != null) {
        _rangeStart = m;
        _rangeEnd = null;
      } else {
        _rangeEnd = m;
      }
    });
  }

  bool _inRange(DateTime m) {
    final a = _rangeStart;
    if (a == null) return false;
    final b = _rangeEnd ?? a;
    final (lo, hi) = b.isBefore(a) ? (b, a) : (a, b);
    return !m.isBefore(lo) && !m.isAfter(hi);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month);
    final sel = widget.initial;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Xem theo', style: AppText.title.copyWith(color: c.text)),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in _kinds.entries)
            ChoicePill(label: e.value, selected: _kind == e.key, onTap: () => setState(() => _kind = e.key)),
        ]),
        const SizedBox(height: 16),
        if (_kind == PeriodKind.all) ...[
          Text('Cộng mọi giao dịch từ trước đến nay.', style: AppText.body.copyWith(color: c.textMuted)),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(context, FinancePeriod.all), child: const Text('Xem tất cả')),
        ] else if (_kind == PeriodKind.year) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var y = now.year; y >= now.year - 5; y--)
              ChoicePill(
                label: '$y',
                selected: sel.kind == PeriodKind.year && sel.from.year == y,
                onTap: () => Navigator.pop(context, FinancePeriod.year(y)),
              ),
          ]),
        ] else ...[
          Row(children: [
            IconButton(
              tooltip: 'Năm trước',
              onPressed: () => setState(() => _year--),
              icon: Icon(Icons.chevron_left_rounded, color: c.text),
            ),
            Expanded(child: Text('$_year', textAlign: TextAlign.center, style: AppText.headline.copyWith(color: c.text))),
            IconButton(
              tooltip: 'Năm sau',
              onPressed: _year >= now.year ? null : () => setState(() => _year++),
              icon: Icon(Icons.chevron_right_rounded, color: _year >= now.year ? c.border : c.text),
            ),
          ]),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2,
            children: [
              for (var i = 1; i <= 12; i++)
                Builder(builder: (context) {
                  final m = DateTime(_year, i);
                  final future = m.isAfter(thisMonth);
                  final selected = _kind == PeriodKind.month ? (sel.isMonth && sel.from == m) : _inRange(m);
                  return Material(
                    color: selected ? c.primary : c.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: future ? null : () => _tapMonth(m),
                      child: Center(
                        child: Text(
                          'T$i',
                          style: AppText.label.copyWith(
                            color: selected ? c.onPrimary : (future ? c.textMuted.withValues(alpha: 0.4) : c.text),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
          if (_kind == PeriodKind.months) ...[
            const SizedBox(height: 12),
            Text(
              _rangeStart == null
                  ? 'Chạm tháng đầu, rồi tháng cuối (đổi năm bằng mũi tên).'
                  : _rangeEnd == null
                      ? 'Chạm tháng cuối…'
                      : 'Đã chọn ${FinancePeriod.months(_rangeStart!, _rangeEnd!).label()}',
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _rangeStart == null
                  ? null
                  : () => Navigator.pop(context, FinancePeriod.months(_rangeStart!, _rangeEnd ?? _rangeStart!)),
              child: const Text('Xem các tháng này'),
            ),
          ],
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.pop(context, FinancePeriod.thisMonth()),
          child: const Text('Về tháng này'),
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
/// [previousLabel] names the compared period ("năm trước"); null hides it
/// (nothing to compare "Tất cả" with).
class DeltaText extends StatelessWidget {
  const DeltaText({
    super.key,
    required this.current,
    required this.previous,
    this.upIsGood = false,
    this.previousLabel = 'tháng trước',
  });
  final int current;
  final int previous;
  final bool upIsGood;
  final String? previousLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final than = previousLabel;
    if (than == null) return const SizedBox.shrink();
    if (previous == 0) {
      return Text(
        current == 0 ? 'Chưa có dữ liệu' : '${than[0].toUpperCase()}${than.substring(1)}: 0đ',
        style: AppText.caption.copyWith(color: c.textMuted),
      );
    }
    final pct = ((current - previous) / previous * 100).round();
    if (pct == 0) return Text('Bằng $than', style: AppText.caption.copyWith(color: c.textMuted));
    final up = pct > 0;
    final good = up == upIsGood;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 12, color: good ? c.success : c.danger),
      const SizedBox(width: 2),
      Flexible(
        child: Text('${pct.abs()}% so với $than',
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

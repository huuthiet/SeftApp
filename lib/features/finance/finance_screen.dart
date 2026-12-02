import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Figma screen "05 · Tài chính".
class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final txns = ref.watch(recentTxnsProvider).value ?? const <Txn>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final budgets = ref.watch(budgetsProvider).value ?? const <Budget>[];
    final bills = ref.watch(billsProvider).value ?? const <Bill>[];
    final summary = ref.watch(monthSummaryProvider).value ?? const MonthSummary(income: 0, expense: 0);
    final repo = ref.read(financeRepositoryProvider);
    final now = DateTime.now();
    final income = summary.income;
    final expense = summary.expense;
    final total = accounts.fold<int>(0, (s, a) => s + a.balance);
    // Balance card is "inverted" in light mode (dark card), but stays a raised surface in dark mode.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? c.surface2 : c.text;
    final white = isDark ? c.text : c.surface;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            Expanded(child: Text('Tài chính', style: AppText.display.copyWith(color: c.text))),
            Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(children: [
                  Text('Tháng ${now.month}', style: AppText.label.copyWith(color: c.text)),
                  Icon(Icons.expand_more_rounded, size: 18, color: c.textMuted),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          // Balance card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tổng số dư', style: AppText.label.copyWith(color: white.withValues(alpha: 0.7))),
              const SizedBox(height: 4),
              Text(formatVnd(total), style: AppText.display.copyWith(color: white)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _MiniStat(label: 'Thu tháng này', value: formatVnd(income, signed: true), color: c.success, fg: white)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(label: 'Chi tháng này', value: formatVnd(expense, signed: true), color: c.danger, fg: white)),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                for (final (i, a) in accounts.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        border: Border.all(color: white.withValues(alpha: 0.2)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: white.withValues(alpha: 0.7))),
                        Text(_compact(a.balance), style: AppText.label.copyWith(color: white)),
                      ]),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
          const SizedBox(height: 20),
          if (budgets.isNotEmpty) ...[
          const SectionHeader(title: 'Ngân sách', action: 'Chỉnh sửa'),
          AppCard(
            child: Column(children: [
              for (final (i, b) in budgets.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Builder(builder: (_) {
                  final over = b.ratio >= 1;
                  final warn = b.ratio >= 0.8;
                  final color = over ? c.danger : warn ? c.warning : c.primary;
                  final soft = over ? c.dangerSoft : warn ? c.warningSoft : c.primarySoft;
                  final note = over
                      ? 'Vượt ${formatVnd(b.used - b.limit)}'
                      : warn
                          ? 'Đã dùng ${(b.ratio * 100).round()}% · cảnh báo'
                          : 'Còn ${formatVnd(b.limit - b.used)}';
                  return Column(children: [
                    Row(children: [
                      IconBadge(icon: b.icon, color: color, background: soft, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(b.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                          Text(note, style: AppText.caption.copyWith(color: over || warn ? color : c.textMuted)),
                        ]),
                      ),
                      Text('${_compact(b.used)} / ${_compact(b.limit)}', style: AppText.caption.copyWith(color: c.textMuted)),
                    ]),
                    const SizedBox(height: 8),
                    AppProgressBar(value: b.ratio, color: color),
                  ]);
                }),
              ],
            ]),
          ),
          const SizedBox(height: 20),
          ],
          if (bills.isNotEmpty) ...[
          const SectionHeader(title: 'Sắp đến hạn', action: 'Định kỳ'),
          AppCard(
            child: Column(children: [
              for (final (i, b) in bills.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Builder(builder: (_) {
                  final days = b.due.difference(DateTime(now.year, now.month, now.day)).inDays;
                  final soon = days <= 1;
                  return Row(children: [
                    IconBadge(
                      icon: b.autoRenew ? Icons.autorenew_rounded : Icons.receipt_long_outlined,
                      color: soon ? c.warning : c.textMuted,
                      background: soon ? c.warningSoft : c.surface2,
                      size: 32,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(b.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                        Text(
                          '${switch (days) { < 0 => 'Quá hạn · ', 0 => 'Hôm nay · ', 1 => 'Ngày mai · ', _ => '' }}'
                          '${b.due.day}/${b.due.month}${b.autoRenew ? ' · tự động gia hạn' : ''}',
                          style: AppText.caption.copyWith(color: soon ? c.warning : c.textMuted),
                        ),
                      ]),
                    ),
                    Text(formatVnd(b.amount), style: AppText.bodyMedium.copyWith(color: c.text)),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await repo.payBill(b.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Đã ghi chi ${formatVnd(b.amount)} cho "${b.name}"')),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: c.primary,
                        textStyle: AppText.label,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Trả'),
                    ),
                  ]);
                }),
              ],
            ]),
          ),
          const SizedBox(height: 20),
          ],
          const SectionHeader(title: 'Giao dịch gần đây', action: 'Xem tất cả'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: txns.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('Chưa có giao dịch nào', style: AppText.body.copyWith(color: c.textMuted))),
                  )
                : Column(children: [for (final t in txns.take(8)) TxTile(txn: t)]),
          ),
        ],
      ),
    );
  }

  static String _compact(int v) {
    if (v < 0) return '−${_compact(-v)}';
    if (v >= 1000000) {
      final m = v / 1000000;
      return '${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1).replaceAll('.', ',')}tr';
    }
    if (v >= 1000) return '${(v / 1000).round()}k';
    return '$v';
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.color, required this.fg});
  final String label;
  final String value;
  final Color color;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final white = fg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppText.caption.copyWith(color: white.withValues(alpha: 0.7))),
        FittedBox(child: Text(value, style: AppText.bodyMedium.copyWith(color: color))),
      ]),
    );
  }
}

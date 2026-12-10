import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

/// Figma screen "05 · Tài chính", driven by the selected month.
class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final period = ref.watch(selectedPeriodProvider);
    final when = period.inSentence(); // "tháng này", "năm 2026", "T3–T6"…

    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final summary = ref.watch(selectedSummaryProvider).value ?? const MonthSummary(income: 0, expense: 0);
    final prev = ref.watch(selectedPrevSummaryProvider).value ?? const MonthSummary(income: 0, expense: 0);
    final spend = ref.watch(selectedCategoryTotalsProvider(false)).value ?? const <CategoryTotal>[];
    final budgets = ref.watch(selectedBudgetsProvider).value ?? const <Budget>[];
    final bills = ref.watch(billsProvider).value ?? const <Bill>[];
    final txns = ref.watch(selectedTxnsProvider).value ?? const <Txn>[];
    final repo = ref.read(financeRepositoryProvider);
    final total = accounts.fold<int>(0, (s, a) => s + a.balance);

    // Balance card is "inverted" in light mode (dark card), but stays a raised surface in dark mode.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? c.surface2 : c.text;
    final white = isDark ? c.text : c.surface;
    final spendSum = spend.fold<int>(0, (s, t) => s + t.total);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Tài chính', style: AppText.display.copyWith(color: c.text)),
              ),
              const PeriodSwitcher(),
            ],
          ),
          const SizedBox(height: 16),

          // Balance card → accounts
          Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: () => context.push('/finance/accounts'),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Tổng số dư', style: AppText.label.copyWith(color: white.withValues(alpha: 0.7))),
                        ),
                        Icon(Icons.chevron_right_rounded, color: white.withValues(alpha: 0.7)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      child: Text(formatVnd(total), style: AppText.display.copyWith(color: white)),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _MiniStat(
                            label: 'Thu $when',
                            value: formatVnd(summary.income, signed: true),
                            color: c.success,
                            fg: white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MiniStat(
                            label: 'Chi $when',
                            value: formatVnd(summary.expense, signed: true),
                            color: c.danger,
                            fg: white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AdaptiveGrid(
                      spacing: 6,
                      minTileWidth: 76,
                      children: [
                        for (final a in accounts.take(4))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              border: Border.all(color: white.withValues(alpha: 0.2)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.caption.copyWith(color: white.withValues(alpha: 0.7)),
                                ),
                                Text(compactVnd(a.balance), style: AppText.label.copyWith(color: white)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Shortcuts
          AdaptiveGrid(
            minTileWidth: 76,
            children: [
              _Shortcut(icon: Icons.add_rounded, label: 'Giao dịch', onTap: () => context.push('/txn/new')),
              _Shortcut(
                icon: Icons.swap_horiz_rounded,
                label: 'Chuyển',
                onTap: accounts.length < 2 ? null : () => context.push('/txn/new?type=transfer'),
              ),
              _Shortcut(
                icon: Icons.category_outlined,
                label: 'Danh mục',
                onTap: () => context.push('/finance/categories'),
              ),
              _Shortcut(
                icon: Icons.autorenew_rounded,
                label: 'Định kỳ',
                onTap: () => context.push('/finance/recurring'),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Spending by category (top 5)
          SectionHeader(title: 'Chi theo danh mục', action: 'Báo cáo', onAction: () => context.push('/finance/report')),
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: spend.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text('Chưa có khoản chi nào', style: AppText.body.copyWith(color: c.textMuted)),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final t in spend.take(5))
                        CategoryBarRow(
                          iconKey: t.iconKey,
                          name: t.name,
                          amount: t.total,
                          max: spend.first.total,
                          colorIndex: t.colorIndex,
                          share: spendSum == 0 ? null : t.total / spendSum,
                          onTap: () => context.push(
                            '/finance/transactions${t.categoryId == null ? '' : '?category=${t.categoryId}'}',
                          ),
                        ),
                      const SizedBox(height: 4),
                      DeltaText(
                        current: -summary.expense,
                        previous: -prev.expense,
                        previousLabel: period.previousLabel,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),

          // Budgets (monthly limits: only shown for a single month)
          if (period.isMonth) ...[
            SectionHeader(
              title: 'Ngân sách',
              action: budgets.isEmpty ? 'Đặt ngân sách' : 'Chỉnh sửa',
              onAction: () => context.push('/finance/categories'),
            ),
            if (budgets.isEmpty)
              AppCard(
                child: Text(
                  'Đặt hạn mức chi cho từng danh mục để được cảnh báo khi dùng quá 80%.',
                  style: AppText.body.copyWith(color: c.textMuted),
                ),
              )
            else
              AppCard(
                child: Column(
                  children: [
                    for (final (i, b) in budgets.indexed) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _BudgetRow(budget: b),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 20),
          ],

          // Upcoming bills
          if (bills.isNotEmpty) ...[
            SectionHeader(title: 'Sắp đến hạn', action: 'Định kỳ', onAction: () => context.push('/finance/recurring')),
            AppCard(
              child: Column(
                children: [
                  for (final (i, b) in bills.indexed) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _BillRow(
                      bill: b,
                      onPay: () async {
                        final fb = ActionFeedback.of(context);
                        final ok = await fb.confirm(
                          title: 'Trả hoá đơn này?',
                          message: 'Ghi chi ${formatVnd(b.amount)} cho "${b.name}" và dời hạn sang kỳ sau',
                          confirmLabel: 'Trả',
                          icon: Icons.payments_outlined,
                        );
                        if (!ok) return;
                        await repo.payBill(b.id);
                        fb.done('Đã trả', detail: '${formatVnd(b.amount)} · ${b.name}');
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Transactions of the month
          SectionHeader(
            title: 'Giao dịch $when',
            count: txns.isEmpty ? null : '${txns.length}',
            action: 'Xem tất cả',
            onAction: () => context.push('/finance/transactions'),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: txns.isEmpty
                ? EmptyState(
                    compact: true,
                    icon: Icons.receipt_long_outlined,
                    title: 'Chưa có giao dịch nào',
                    actionLabel: 'Thêm giao dịch',
                    onAction: () => context.push('/txn/new'),
                  )
                : Column(
                    children: [for (final t in txns.take(8)) TxTile(txn: t, onTap: () => context.push('/txn/${t.id}'))],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = onTap == null ? c.border : c.primary;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: onTap == null ? c.textMuted : c.text),
          ),
        ],
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.budget});
  final Budget budget;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = budget;
    final over = b.ratio >= 1;
    final warn = b.ratio >= 0.8;
    // Status colors (warning/critical) always come with a text label.
    final color = over
        ? c.danger
        : warn
        ? c.warning
        : c.primary;
    final note = over
        ? 'Vượt ${formatVnd(b.used - b.limit)}'
        : warn
        ? 'Đã dùng ${(b.ratio * 100).round()}% · sắp hết'
        : 'Còn ${formatVnd(b.limit - b.used)}';
    return Column(
      children: [
        Row(
          children: [
            CategoryBadge(iconKey: b.iconKey, colorIndex: b.colorIndex, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(b.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                  Row(
                    children: [
                      if (over || warn) ...[
                        Icon(over ? Icons.error_outline_rounded : Icons.warning_amber_rounded, size: 13, color: color),
                        const SizedBox(width: 3),
                      ],
                      Flexible(
                        child: Text(note, style: AppText.caption.copyWith(color: over || warn ? color : c.textMuted)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Text('${compactVnd(b.used)} / ${compactVnd(b.limit)}', style: AppText.caption.copyWith(color: c.textMuted)),
          ],
        ),
        const SizedBox(height: 8),
        AppProgressBar(value: b.ratio, color: color),
      ],
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({required this.bill, required this.onPay});
  final Bill bill;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = bill;
    final days = dayOf(b.due).difference(today()).inDays;
    final soon = days <= 1;
    return Row(
      children: [
        IconBadge(
          icon: b.autoRenew ? Icons.autorenew_rounded : Icons.receipt_long_outlined,
          color: soon ? c.warning : c.textMuted,
          background: soon ? c.warningSoft : c.surface2,
          size: 32,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(b.name, style: AppText.bodyMedium.copyWith(color: c.text)),
              Text(
                '${switch (days) {
                  < 0 => 'Quá hạn · ',
                  0 => 'Hôm nay · ',
                  1 => 'Ngày mai · ',
                  _ => '',
                }}'
                '${b.due.day}/${b.due.month}${b.autoRenew ? ' · tự động' : ''}',
                style: AppText.caption.copyWith(color: soon ? c.warning : c.textMuted),
              ),
              if (isLargeText(context)) Text(formatVnd(b.amount), style: AppText.bodyMedium.copyWith(color: c.text)),
            ],
          ),
        ),
        if (!isLargeText(context)) Text(formatVnd(b.amount), style: AppText.bodyMedium.copyWith(color: c.text)),
        if (!b.autoRenew) ...[
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: onPay,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: c.primary,
              textStyle: AppText.label,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Trả'),
          ),
        ],
      ],
    );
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption.copyWith(color: fg.withValues(alpha: 0.7))),
          FittedBox(
            child: Text(value, style: AppText.bodyMedium.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

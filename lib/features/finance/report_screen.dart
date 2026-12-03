import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/rows.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

/// Monthly report: income / expense / net vs last month, spending per
/// category (ranked bars, one hue), income per category.
class ReportScreen extends ConsumerWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final month = ref.watch(selectedMonthProvider);
    final prev = DateTime(month.year, month.month - 1);
    final s = ref.watch(monthSummaryProvider(month)).value ?? const MonthSummary(income: 0, expense: 0);
    final p = ref.watch(monthSummaryProvider(prev)).value ?? const MonthSummary(income: 0, expense: 0);
    final spend = ref.watch(categoryTotalsProvider((month, false))).value ?? const <CategoryTotal>[];
    final earn = ref.watch(categoryTotalsProvider((month, true))).value ?? const <CategoryTotal>[];
    final notifier = ref.read(selectedMonthProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Báo cáo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Center(child: MonthSwitcher(month: month, onPrevious: notifier.previous, onNext: notifier.next)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _Figure(label: 'Thu', value: s.income, previous: p.income, color: c.success, upIsGood: true)),
            const SizedBox(width: 10),
            Expanded(child: _Figure(label: 'Chi', value: -s.expense, previous: -p.expense, color: c.text)),
          ]),
          const SizedBox(height: 10),
          AppCard(
            child: LabelValue(
              label: Text('Còn lại (thu − chi)', style: AppText.body.copyWith(color: c.textMuted)),
              value: Text(formatVnd(s.net, signed: true), style: AppText.title.copyWith(color: s.net < 0 ? c.danger : c.success)),
            ),
          ),
          const SizedBox(height: 20),
          SectionHeader(title: 'Chi theo danh mục', count: spend.isEmpty ? null : '${spend.length}'),
          _Breakdown(
            totals: spend,
            empty: 'Chưa có khoản chi nào trong tháng',
            onTap: (t) => context.push('/finance/transactions${t.categoryId == null ? '' : '?category=${t.categoryId}'}'),
          ),
          const SizedBox(height: 20),
          SectionHeader(title: 'Thu theo danh mục', count: earn.isEmpty ? null : '${earn.length}'),
          _Breakdown(
            totals: earn,
            empty: 'Chưa có khoản thu nào trong tháng',
            onTap: (t) => context.push('/finance/transactions${t.categoryId == null ? '' : '?category=${t.categoryId}'}'),
          ),
          const SizedBox(height: 12),
          Text('Không tính chuyển khoản giữa các tài khoản.', textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.previous, required this.color, this.upIsGood = false});
  final String label;
  final int value;
  final int previous;
  final Color color;
  final bool upIsGood;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppText.label.copyWith(color: c.textMuted)),
        const SizedBox(height: 2),
        FittedBox(child: Text(formatVnd(value), style: AppText.number.copyWith(color: color))),
        const SizedBox(height: 4),
        DeltaText(current: value, previous: previous, upIsGood: upIsGood),
      ]),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.totals, required this.empty, required this.onTap});
  final List<CategoryTotal> totals;
  final String empty;
  final void Function(CategoryTotal) onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (totals.isEmpty) {
      return AppCard(child: Center(child: Text(empty, style: AppText.body.copyWith(color: c.textMuted))));
    }
    final sum = totals.fold<int>(0, (s, t) => s + t.total);
    final max = totals.first.total;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(children: [
        for (final t in totals)
          CategoryBarRow(
            iconKey: t.iconKey,
            name: t.name,
            amount: t.total,
            max: max,
            colorIndex: t.colorIndex,
            share: sum == 0 ? null : t.total / sum,
            onTap: () => onTap(t),
          ),
      ]),
    );
  }
}

/// All transactions of the selected month, grouped by day; optional
/// category filter. Tap → edit.
class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key, this.categoryId});
  final int? categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final month = ref.watch(selectedMonthProvider);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final all = ref.watch(monthTxnsProvider(month)).value ?? const <Txn>[];
    final txns = categoryId == null ? all : all.where((t) => t.categoryId == categoryId).toList();
    final catName = categoryId == null
        ? null
        : (ref.watch(categoriesProvider).value ?? const <TxnCategory>[]).where((x) => x.id == categoryId).firstOrNull?.name;

    final byDay = <DateTime, List<Txn>>{};
    for (final t in txns) {
      byDay.putIfAbsent(DateTime(t.at.year, t.at.month, t.at.day), () => []).add(t);
    }

    return Scaffold(
      appBar: AppBar(title: Text(catName ?? 'Giao dịch')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Center(child: MonthSwitcher(month: month, onPrevious: notifier.previous, onNext: notifier.next)),
          const SizedBox(height: 12),
          if (txns.isEmpty)
            EmptyState(
              icon: Icons.receipt_long_outlined,
              title: catName == null ? 'Tháng này chưa có giao dịch' : 'Không có giao dịch "$catName" trong tháng',
              message: 'Ghi nhanh bằng nút + (vd: "-45k ăn trưa") hoặc thêm chi tiết ở đây.',
              actionLabel: 'Thêm giao dịch',
              onAction: () => context.push('/txn/new'),
            ),
          for (final e in byDay.entries) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(formatDayWithDate(e.key).toUpperCase(), style: AppText.label.copyWith(color: c.textMuted))),
              Text(
                formatVnd(e.value.where((t) => !t.isTransfer).fold<int>(0, (s, t) => s + t.amount), signed: true),
                style: AppText.label.copyWith(color: c.textMuted),
              ),
            ]),
            const SizedBox(height: 6),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Column(children: [
                for (final t in e.value) TxTile(txn: t, onTap: () => context.push('/txn/${t.id}')),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

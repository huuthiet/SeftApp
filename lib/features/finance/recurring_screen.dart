import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

const _freqLabel = {RecurringFrequency.weekly: 'Hằng tuần', RecurringFrequency.monthly: 'Hằng tháng', RecurringFrequency.yearly: 'Hằng năm'};

/// Recurring bills & income: list, pay / skip, add / edit.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final items = ref.watch(recurringsProvider).value ?? const <Recurring>[];
    final active = items.where((r) => r.active).toList();
    final inactive = items.where((r) => !r.active).toList();
    final monthlyOut = active.where((r) => !r.isIncome).fold<int>(0, (s, r) => s + _perMonth(r));

    return Scaffold(
      appBar: AppBar(title: const Text('Khoản định kỳ')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm khoản'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          AppCard(
            child: LabelValue(
              label: Text('Chi cố định ~ mỗi tháng', style: AppText.body.copyWith(color: c.textMuted)),
              value: Text(formatVnd(monthlyOut), style: AppText.title.copyWith(color: c.text)),
            ),
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const EmptyState(
              icon: Icons.event_repeat_rounded,
              title: 'Chưa có khoản định kỳ',
              message: 'Tiền nhà, điện, Netflix, lương… — app nhắc trước ngày đến hạn và có thể tự ghi.',
            ),
          for (final r in active) ...[_RecurringRow(item: r, onTap: () => _edit(context, r)), const SizedBox(height: 8)],
          if (inactive.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('ĐÃ TẮT', style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 8),
            for (final r in inactive) ...[_RecurringRow(item: r, onTap: () => _edit(context, r)), const SizedBox(height: 8)],
          ],
          const SizedBox(height: 8),
          Text('Khoản bật "Tự động ghi" sẽ tự tạo giao dịch vào ngày đến hạn khi bạn mở app.',
              style: AppText.caption.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }

  static int _perMonth(Recurring r) => switch (r.frequency) {
        RecurringFrequency.weekly => (-r.amount * 52 / 12).round(),
        RecurringFrequency.monthly => -r.amount,
        RecurringFrequency.yearly => (-r.amount / 12).round(),
      };

  static Future<void> _edit(BuildContext context, Recurring? r) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _RecurringSheet(item: r),
      );
}

class _RecurringRow extends ConsumerWidget {
  const _RecurringRow({required this.item, required this.onTap});
  final Recurring item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final days = dayOf(item.nextDue).difference(today()).inDays;
    final soon = item.active && days <= 1;
    final amount =
        Text(formatVnd(item.amount, signed: true), style: AppText.bodyMedium.copyWith(color: item.isIncome ? c.success : c.text));
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(children: [
        IconBadge(
          icon: item.autoRenew ? Icons.autorenew_rounded : (item.isIncome ? Icons.savings_outlined : Icons.receipt_long_outlined),
          color: !item.active ? c.textMuted : (item.isIncome ? c.success : (soon ? c.warning : c.primary)),
          background: !item.active ? c.surface2 : (item.isIncome ? c.successSoft : (soon ? c.warningSoft : c.primarySoft)),
          size: 36,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: AppText.bodyMedium.copyWith(color: item.active ? c.text : c.textMuted)),
            Text(
              '${_freqLabel[item.frequency]} · ${days < 0 ? 'quá hạn ' : ''}${formatDayInSentence(item.nextDue)}'
              '${item.autoRenew ? ' · tự động' : ''}',
              style: AppText.caption.copyWith(color: soon || days < 0 ? c.warning : c.textMuted),
            ),
            if (isLargeText(context)) amount,
          ]),
        ),
        if (!isLargeText(context)) amount,
        if (item.active && !item.autoRenew)
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: c.textMuted),
            onSelected: (v) async {
              final repo = ref.read(financeRepositoryProvider);
              final fb = ActionFeedback.of(context);
              final money = formatVnd(item.amount.abs());
              if (v == 'pay') {
                final ok = await fb.confirm(
                  title: item.isIncome ? 'Ghi đã nhận?' : 'Ghi đã trả?',
                  message: '${item.isIncome ? 'Ghi thu' : 'Ghi chi'} $money cho "${item.name}" và dời hạn sang kỳ sau',
                  confirmLabel: item.isIncome ? 'Đã nhận' : 'Trả',
                  icon: Icons.payments_outlined,
                );
                if (!ok) return;
                await repo.payBill(item.id);
                fb.done(item.isIncome ? 'Đã ghi nhận' : 'Đã trả', detail: '$money · ${item.name}');
              } else {
                final ok = await fb.confirm(
                  title: 'Bỏ qua kỳ này?',
                  message: '"${item.name}" sẽ dời sang kỳ sau mà không ghi giao dịch',
                  confirmLabel: 'Bỏ qua',
                  icon: Icons.redo_rounded,
                );
                if (!ok) return;
                await repo.skipOccurrence(item.id);
                fb.done('Đã bỏ qua kỳ này', detail: item.name, icon: Icons.redo_rounded);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'pay', child: Text(item.isIncome ? 'Ghi đã nhận' : 'Ghi đã trả')),
              const PopupMenuItem(value: 'skip', child: Text('Bỏ qua kỳ này')),
            ],
          )
        else
          const SizedBox(width: 12),
      ]),
    );
  }
}

class _RecurringSheet extends ConsumerStatefulWidget {
  const _RecurringSheet({this.item});
  final Recurring? item;

  @override
  ConsumerState<_RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<_RecurringSheet> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late int? _amount = widget.item?.amount.abs();
  late bool _income = widget.item?.isIncome ?? false;
  late RecurringFrequency _freq = widget.item?.frequency ?? RecurringFrequency.monthly;
  late DateTime _next = widget.item?.nextDue ?? addDays(today(), 1);
  late int? _accountId = widget.item?.accountId;
  late int? _categoryId = widget.item?.categoryId;
  late bool _auto = widget.item?.autoRenew ?? false;
  late bool _active = widget.item?.active ?? true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = widget.item;
    final repo = ref.read(financeRepositoryProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final cats = (ref.watch(categoriesProvider).value ?? const <TxnCategory>[]).where((x) => x.isIncome == _income).toList();
    final canSave = _name.text.trim().isNotEmpty && (_amount ?? 0) > 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(r == null ? 'Khoản định kỳ mới' : 'Sửa khoản định kỳ', style: AppText.title.copyWith(color: c.text)),
          const SizedBox(height: 14),
          Row(children: [
            for (final (v, label) in const [(false, 'Khoản chi'), (true, 'Khoản thu')]) ...[
              ChoicePill(
                label: label,
                selected: _income == v,
                onTap: () => setState(() {
                  if (_income != v) _categoryId = null;
                  _income = v;
                }),
              ),
              const SizedBox(width: 8),
            ],
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: r == null,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(fillColor: c.bg, labelText: 'Tên (vd: Tiền nhà, Netflix)'),
          ),
          const SizedBox(height: 12),
          MoneyField(initial: _amount, label: 'Số tiền', onChanged: (v) => setState(() => _amount = v)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final f in RecurringFrequency.values)
              ChoicePill(label: _freqLabel[f]!, selected: _freq == f, onTap: () => setState(() => _freq = f)),
          ]),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.event_outlined, color: c.primary),
            title: const Text('Kỳ tiếp theo'),
            trailing: Text(formatDayLabel(_next), style: AppText.bodyMedium.copyWith(color: c.primary)),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _next,
                firstDate: addDays(today(), -365),
                lastDate: addDays(today(), 365 * 3),
              );
              if (d != null) setState(() => _next = d);
            },
          ),
          DropdownButtonFormField<int?>(
            initialValue: _accountId,
            decoration: InputDecoration(fillColor: c.bg, labelText: 'Tài khoản'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Mặc định')),
              for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            initialValue: cats.any((x) => x.id == _categoryId) ? _categoryId : null,
            decoration: InputDecoration(fillColor: c.bg, labelText: 'Danh mục'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Không')),
              for (final x in cats) DropdownMenuItem(value: x.id, child: Text(x.name)),
            ],
            onChanged: (v) => setState(() => _categoryId = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _auto,
            onChanged: (v) => setState(() => _auto = v),
            title: const Text('Tự động ghi khi đến hạn'),
            subtitle: const Text('Dùng cho khoản trừ tự động (Netflix, lương…)'),
          ),
          if (r != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              title: const Text('Đang hoạt động'),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: !canSave
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    final amount = _income ? _amount! : -_amount!;
                    if (r == null) {
                      await repo.addRecurring(
                        name: _name.text,
                        amount: amount,
                        nextDue: _next,
                        frequency: _freq,
                        accountId: _accountId,
                        categoryId: _categoryId,
                        autoRenew: _auto,
                      );
                    } else {
                      await repo.updateRecurring(r.id,
                          name: _name.text,
                          amount: amount,
                          nextDue: _next,
                          frequency: _freq,
                          accountId: _accountId,
                          categoryId: _categoryId,
                          autoRenew: _auto,
                          active: _active);
                    }
                    if (_auto) await repo.processDueRecurrings();
                    nav.pop();
                  },
            child: Text(r == null ? 'Thêm' : 'Lưu'),
          ),
          if (r != null)
            TextButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                final fb = ActionFeedback.of(context);
                final ok = await fb.confirm(
                  title: 'Xoá khoản định kỳ?',
                  message: '"${r.name}" — các giao dịch đã ghi vẫn giữ nguyên',
                  confirmLabel: 'Xoá',
                  destructive: true,
                );
                if (!ok) return;
                nav.pop();
                await repo.deleteRecurring(r.id);
                fb.done('Đã xoá', detail: r.name, icon: Icons.delete_outline_rounded);
              },
              child: Text('Xoá khoản này', style: TextStyle(color: c.danger)),
            ),
        ]),
      ),
    );
  }
}

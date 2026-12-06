import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

/// Accounts: balances, add / edit / reconcile / archive, transfer.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final all = ref.watch(allAccountsProvider).value ?? const <Account>[];
    final active = all.where((a) => !a.archived).toList();
    final archived = all.where((a) => a.archived).toList();
    final total = active.fold<int>(0, (s, a) => s + a.balance);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản'),
        actions: [
          IconButton(
            tooltip: 'Chuyển khoản',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: active.length < 2 ? null : () => context.push('/txn/new?type=transfer'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm tài khoản'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          AppCard(
            child: LabelValue(
              label: Text('Tổng số dư', style: AppText.body.copyWith(color: c.textMuted)),
              value: Text(formatVnd(total), style: AppText.title.copyWith(color: total < 0 ? c.danger : c.text)),
            ),
          ),
          const SizedBox(height: 16),
          for (final a in active) ...[_AccountRow(account: a, onTap: () => _edit(context, ref, a)), const SizedBox(height: 8)],
          if (archived.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('ĐÃ LƯU TRỮ', style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 8),
            for (final a in archived) ...[_AccountRow(account: a, onTap: () => _edit(context, ref, a)), const SizedBox(height: 8)],
          ],
          const SizedBox(height: 8),
          Text(
            'Số dư = số dư ban đầu + mọi giao dịch của tài khoản. Dùng "Điều chỉnh số dư" để khớp với ngân hàng.',
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }

  static Future<void> _edit(BuildContext context, WidgetRef ref, Account? account) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _AccountSheet(account: account),
      );
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.onTap});
  final Account account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        IconBadge(
          icon: Icons.account_balance_wallet_outlined,
          color: account.archived ? c.textMuted : c.primary,
          background: account.archived ? c.surface2 : c.primarySoft,
          size: 38,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LabelValue(
            label: Text(account.name, style: AppText.bodyMedium.copyWith(color: account.archived ? c.textMuted : c.text)),
            value: Text(formatVnd(account.balance), style: AppText.bodyMedium.copyWith(color: account.balance < 0 ? c.danger : c.text)),
          ),
        ),
      ]),
    );
  }
}

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet({this.account});
  final Account? account;

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  late final _name = TextEditingController(text: widget.account?.name ?? '');
  late int? _initial = widget.account?.initialBalance ?? 0;
  int? _current;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = widget.account;
    final repo = ref.read(financeRepositoryProvider);
    final canSave = _name.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(a == null ? 'Tài khoản mới' : 'Sửa tài khoản', style: AppText.title.copyWith(color: c.text)),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: a == null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(fillColor: c.bg, labelText: 'Tên (vd: Vietcombank, MoMo)'),
        ),
        const SizedBox(height: 12),
        if (a == null)
          MoneyField(initial: 0, label: 'Số dư hiện tại', allowNegative: true, onChanged: (v) => _initial = v)
        else ...[
          MoneyField(initial: a.balance, label: 'Điều chỉnh số dư hiện tại', allowNegative: true, onChanged: (v) => _current = v),
          const SizedBox(height: 4),
          Text('Đang là ${formatVnd(a.balance)}', style: AppText.caption.copyWith(color: c.textMuted)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: !canSave
              ? null
              : () async {
                  final nav = Navigator.of(context);
                  if (a == null) {
                    await repo.addAccount(_name.text, initialBalance: _initial ?? 0);
                  } else {
                    await repo.updateAccount(a.id, name: _name.text, initialBalance: a.initialBalance);
                    if (_current != null && _current != a.balance) await repo.setCurrentBalance(a.id, _current!);
                  }
                  nav.pop();
                },
          child: Text(a == null ? 'Thêm' : 'Lưu'),
        ),
        if (a != null) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: () async {
              final nav = Navigator.of(context);
              final fb = ActionFeedback.of(context);
              if (!a.archived &&
                  !await fb.confirm(
                    title: 'Lưu trữ tài khoản?',
                    message: '"${a.name}" sẽ ẩn khỏi danh sách, giao dịch vẫn giữ. Có thể khôi phục sau.',
                    confirmLabel: 'Lưu trữ',
                    icon: Icons.inventory_2_outlined,
                  )) {
                return;
              }
              nav.pop();
              await repo.setAccountArchived(a.id, !a.archived);
              fb.done(a.archived ? 'Đã khôi phục' : 'Đã lưu trữ', detail: a.name, icon: a.archived ? Icons.unarchive_outlined : Icons.inventory_2_outlined);
            },
            child: Text(a.archived ? 'Khôi phục tài khoản' : 'Lưu trữ (ẩn khỏi danh sách)'),
          ),
          TextButton(
            onPressed: () async {
              final nav = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final fb = ActionFeedback.of(context);
              if (!await fb.confirm(title: 'Xoá tài khoản?', message: '"${a.name}"', confirmLabel: 'Xoá', destructive: true)) return;
              nav.pop();
              final ok = await repo.deleteAccount(a.id);
              if (ok) {
                fb.done('Đã xoá', detail: a.name, icon: Icons.delete_outline_rounded);
              } else {
                messenger.showSnackBar(const SnackBar(content: Text('Tài khoản đã có giao dịch — hãy lưu trữ thay vì xoá')));
              }
            },
            child: Text('Xoá tài khoản', style: TextStyle(color: c.danger)),
          ),
        ],
      ]),
    );
  }
}

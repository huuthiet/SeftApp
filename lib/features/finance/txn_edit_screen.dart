import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

enum TxnType { expense, income, transfer }

/// Add (`id == null`) or edit a transaction / transfer.
class TxnEditScreen extends ConsumerStatefulWidget {
  const TxnEditScreen({super.key, this.id, this.initialType = TxnType.expense});
  final int? id;
  final TxnType initialType;

  @override
  ConsumerState<TxnEditScreen> createState() => _TxnEditScreenState();
}

class _TxnEditScreenState extends ConsumerState<TxnEditScreen> {
  late TxnType _type = widget.initialType;
  int _amount = 0;
  int? _accountId;
  int? _toAccountId;
  int? _categoryId;
  DateTime _at = DateTime.now();
  final _note = TextEditingController();
  int? _transferId;
  bool _loading = false;
  bool _saving = false;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    if (!_isNew) _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final repo = ref.read(financeRepositoryProvider);
    final t = await repo.txnById(widget.id!);
    if (t == null || !mounted) return setState(() => _loading = false);
    _amount = t.amount.abs();
    _at = t.at;
    _note.text = t.note;
    if (t.isTransfer) {
      _type = TxnType.transfer;
      _transferId = t.transferId;
      final peer = await repo.transferPeer(t);
      // Outgoing leg is negative.
      _accountId = t.amount < 0 ? t.accountId : peer?.accountId;
      _toAccountId = t.amount < 0 ? peer?.accountId : t.accountId;
    } else {
      _type = t.isIncome ? TxnType.income : TxnType.expense;
      _accountId = t.accountId;
      _categoryId = t.categoryId;
    }
    if (mounted) setState(() => _loading = false);
  }

  String? _error(List<Account> accounts) {
    if (_amount <= 0) return 'Nhập số tiền';
    if (accounts.isEmpty) return 'Chưa có tài khoản nào';
    if (_type == TxnType.transfer) {
      if (_accountId == null || _toAccountId == null) return 'Chọn tài khoản nguồn và đích';
      if (_accountId == _toAccountId) return 'Hai tài khoản phải khác nhau';
    }
    return null;
  }

  Future<void> _save(List<Account> accounts) async {
    if (_saving || _error(accounts) != null) return;
    setState(() => _saving = true);
    final repo = ref.read(financeRepositoryProvider);
    final router = GoRouter.of(context);
    final accountId = _accountId ?? accounts.first.id;
    switch (_type) {
      case TxnType.transfer:
        if (_transferId != null) {
          await repo.updateTransfer(_transferId!, fromAccountId: accountId, toAccountId: _toAccountId!, amount: _amount, note: _note.text, at: _at);
        } else {
          await repo.addTransfer(fromAccountId: accountId, toAccountId: _toAccountId!, amount: _amount, note: _note.text, at: _at);
        }
      case TxnType.expense:
      case TxnType.income:
        final signed = _type == TxnType.expense ? -_amount : _amount;
        if (_isNew) {
          await repo.addTxn(amount: signed, note: _note.text, accountId: accountId, categoryId: _categoryId, at: _at);
        } else if (_transferId != null) {
          // Was a transfer, now income/expense: replace both legs.
          await repo.deleteTxn(widget.id!);
          await repo.addTxn(amount: signed, note: _note.text, accountId: accountId, categoryId: _categoryId, at: _at);
        } else {
          await repo.updateTxn(widget.id!, amount: signed, accountId: accountId, categoryId: _categoryId, note: _note.text, at: _at);
        }
    }
    if (router.canPop()) router.pop();
  }

  Future<void> _delete() async {
    final repo = ref.read(financeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final deleted = await repo.deleteTxn(widget.id!);
    if (router.canPop()) router.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(deleted.rows.length > 1 ? 'Đã xoá chuyển khoản' : 'Đã xoá giao dịch'),
        action: SnackBarAction(label: 'Hoàn tác', onPressed: () => repo.restoreTxns(deleted)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = (ref.watch(categoriesProvider).value ?? const <TxnCategory>[])
        .where((x) => x.isIncome == (_type == TxnType.income))
        .toList();
    final accent = switch (_type) {
      TxnType.expense => c.text,
      TxnType.income => c.success,
      TxnType.transfer => c.primary,
    };
    final error = _error(accounts);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Thêm giao dịch' : 'Sửa giao dịch'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Xoá',
              icon: Icon(Icons.delete_outline_rounded, color: c.danger),
              onPressed: _delete,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    _TypeTabs(
                      value: _type,
                      onChanged: (t) => setState(() {
                        if (t != _type) _categoryId = null;
                        _type = t;
                      }),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: FittedBox(
                        child: Text(
                          '${_type == TxnType.expense ? '−' : _type == TxnType.income ? '+' : ''}${formatVnd(_amount)}',
                          style: AppText.display.copyWith(color: _amount == 0 ? c.textMuted : accent, fontSize: 36),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Accounts
                    Text(_type == TxnType.transfer ? 'Từ tài khoản' : 'Tài khoản', style: AppText.label.copyWith(color: c.textMuted)),
                    const SizedBox(height: 8),
                    _AccountChips(
                      accounts: accounts,
                      selected: _accountId ?? accounts.firstOrNull?.id,
                      onSelected: (id) => setState(() => _accountId = id),
                    ),
                    if (_type == TxnType.transfer) ...[
                      const SizedBox(height: 14),
                      Text('Đến tài khoản', style: AppText.label.copyWith(color: c.textMuted)),
                      const SizedBox(height: 8),
                      _AccountChips(
                        accounts: accounts.where((a) => a.id != (_accountId ?? accounts.firstOrNull?.id)).toList(),
                        selected: _toAccountId,
                        onSelected: (id) => setState(() => _toAccountId = id),
                      ),
                    ] else ...[
                      const SizedBox(height: 14),
                      Text('Danh mục', style: AppText.label.copyWith(color: c.textMuted)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final cat in categories)
                          ChoiceChip(
                            avatar: Icon(cat.icon, size: 16, color: c.seriesAt(cat.colorIndex, cat.isIncome ? c.success : c.warning)),
                            label: Text(cat.name),
                            selected: cat.id == _categoryId,
                            showCheckmark: false,
                            labelStyle: AppText.label.copyWith(color: cat.id == _categoryId ? c.primary : c.text),
                            selectedColor: c.primarySoft,
                            backgroundColor: c.surface,
                            side: BorderSide(color: cat.id == _categoryId ? c.primary : c.border),
                            onSelected: (_) => setState(() => _categoryId = cat.id == _categoryId ? null : cat.id),
                          ),
                      ]),
                      if (_categoryId == null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Bỏ trống → tự đoán theo ghi chú', style: AppText.caption.copyWith(color: c.textMuted)),
                        ),
                    ],
                    const SizedBox(height: 14),

                    // Date + note
                    Row(children: [
                      ActionChip(
                        avatar: Icon(Icons.event_outlined, size: 16, color: c.primary),
                        label: Text(formatDayLabel(_at), style: AppText.label.copyWith(color: c.text)),
                        backgroundColor: c.surface,
                        side: BorderSide(color: c.border),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _at,
                            firstDate: DateTime(2000),
                            lastDate: addDays(today(), 365),
                          );
                          if (d != null) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
                        },
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: Icon(Icons.schedule_rounded, size: 16, color: c.primary),
                        label: Text(formatTime(_at), style: AppText.label.copyWith(color: c.text)),
                        backgroundColor: c.surface,
                        side: BorderSide(color: c.border),
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_at));
                          if (t != null) setState(() => _at = DateTime(_at.year, _at.month, _at.day, t.hour, t.minute));
                        },
                      ),
                    ]),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _note,
                      textCapitalization: TextCapitalization.sentences,
                      style: AppText.body.copyWith(color: c.text),
                      decoration: InputDecoration(fillColor: c.surface, hintText: 'Ghi chú (vd: phở bò)'),
                    ),
                  ],
                ),
              ),

              // Keypad + save, pinned to the bottom
              Container(
                color: c.surface2,
                padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.paddingOf(context).bottom),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  MoneyKeypad(value: _amount, onChanged: (v) => setState(() => _amount = v)),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: error == null && !_saving ? () => _save(accounts) : null,
                    child: Text(error ?? (_isNew ? 'Lưu' : 'Lưu thay đổi')),
                  ),
                ]),
              ),
            ]),
    );
  }
}

class _TypeTabs extends StatelessWidget {
  const _TypeTabs({required this.value, required this.onChanged});
  final TxnType value;
  final ValueChanged<TxnType> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const opts = [(TxnType.expense, 'Chi'), (TxnType.income, 'Thu'), (TxnType.transfer, 'Chuyển khoản')];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(children: [
        for (final (t, label) in opts)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(t),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t == value ? c.surface : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                child: Text(label, style: AppText.label.copyWith(color: t == value ? c.text : c.textMuted)),
              ),
            ),
          ),
      ]),
    );
  }
}

class _AccountChips extends StatelessWidget {
  const _AccountChips({required this.accounts, required this.selected, required this.onSelected});
  final List<Account> accounts;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final a in accounts)
        ChoiceChip(
          label: Text(a.name),
          selected: a.id == selected,
          showCheckmark: false,
          labelStyle: AppText.label.copyWith(color: a.id == selected ? c.primary : c.text),
          selectedColor: c.primarySoft,
          backgroundColor: c.surface,
          side: BorderSide(color: a.id == selected ? c.primary : c.border),
          onSelected: (_) => onSelected(a.id),
        ),
    ]);
  }
}

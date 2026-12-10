import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/navigation.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase3_repository.dart';

final _groupsProvider = StreamProvider<List<SplitGroupRow>>((ref) => ref.watch(splitRepositoryProvider).watchGroups());
final _expensesProvider = StreamProvider.family<List<SplitExpense>, int>((ref, id) => ref.watch(splitRepositoryProvider).watchExpenses(id));

/// Splits "An, Bình; Chi" into names (comma, semicolon or newline).
List<String> _names(String text) => text.split(RegExp(r'[,;\n]')).map((n) => n.trim()).where((n) => n.isNotEmpty).toList();

/// Rename the group, add people, remove people who are in no expense yet
/// (bug video _9: after creating a group there was no way to add anyone).
Future<void> editSplitGroup(BuildContext context, WidgetRef ref, SplitGroupRow g, List<SplitExpense> exps) async {
  final name = TextEditingController(text: g.name);
  final add = TextEditingController();
  final members = [...g.members];
  final used = {for (final e in exps) ...[e.payer, ...e.participants]};
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final c = context.colors;
        return AlertDialog(
          title: const Text('Sửa nhóm'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên nhóm')),
              const SizedBox(height: 14),
              Text('Thành viên · ${members.length} người', style: AppText.label.copyWith(color: c.textMuted)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in members)
                  InputChip(
                    label: Text(m),
                    onDeleted: m == SplitRepository.me || used.contains(m) ? null : () => setState(() => members.remove(m)),
                  ),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: add,
                autofocus: true,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Thêm người', hintText: 'An, Bình'),
                onSubmitted: (_) => Navigator.pop(context, true),
              ),
              const SizedBox(height: 6),
              Text('Người đã có trong một khoản chi thì không bỏ được.', style: AppText.caption.copyWith(color: c.textMuted)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Không')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lưu'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  final next = [...members, ..._names(add.text).where((n) => !members.contains(n))];
  await ref.read(splitRepositoryProvider).updateGroup(g.id, name: name.text.trim().isEmpty ? g.name : name.text, members: next);
}

/// Groups for splitting bills ("Đà Lạt 12/2026", "Nhà trọ").
class SplitScreen extends ConsumerWidget {
  const SplitScreen({super.key});

  Future<void> _addGroup(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final members = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nhóm mới'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Tên nhóm', hintText: 'vd: Đà Lạt tháng 12')),
          TextField(controller: members, decoration: const InputDecoration(labelText: 'Thành viên khác', hintText: 'An, Bình, Chi')),
          const SizedBox(height: 6),
          Text('"Tôi" luôn có trong nhóm.', style: AppText.caption.copyWith(color: context.colors.textMuted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tạo')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final id = await ref.read(splitRepositoryProvider).addGroup(name.text, _names(members.text));
    if (context.mounted) context.push('/m/split/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final groups = ref.watch(_groupsProvider).value ?? const <SplitGroupRow>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Chia tiền')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addGroup(context, ref),
        icon: const Icon(Icons.group_add_outlined),
        label: const Text('Nhóm'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if (groups.isEmpty)
            const EmptyState(
              icon: Icons.groups_outlined,
              title: 'Chưa có nhóm',
              message: 'Tạo nhóm cho chuyến đi, nhà trọ… ghi ai trả gì, app tính ai nợ ai.',
            ),
          for (final g in groups) ...[
            Consumer(builder: (context, ref, _) {
              final exps = ref.watch(_expensesProvider(g.id)).value ?? const <SplitExpense>[];
              final mine = Splitter.balances(g.members, exps)[SplitRepository.me] ?? 0;
              return AppCard(
                onTap: () => context.push('/m/split/${g.id}'),
                child: Row(children: [
                  IconBadge(icon: Icons.groups_outlined, color: c.primary, background: c.primarySoft, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.name, style: AppText.bodyMedium.copyWith(color: g.archived ? c.textMuted : c.text)),
                      Text('${g.members.length} người · ${exps.where((e) => !e.settlement).length} khoản',
                          style: AppText.caption.copyWith(color: c.textMuted)),
                      _BalanceText(amount: mine),
                    ]),
                  ),
                ]),
              );
            }),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// "Được nhận 120.000đ" / "Nợ 40.000đ" / "Hết nợ" — words, not just color.
class _BalanceText extends StatelessWidget {
  const _BalanceText({required this.amount});
  final int amount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (label, color) = amount == 0
        ? ('Hết nợ', c.textMuted)
        : amount > 0
            ? ('Được nhận ${formatVnd(amount)}', c.success)
            : ('Nợ ${formatVnd(-amount)}', c.warning);
    return Text(label, style: AppText.label.copyWith(color: color));
  }
}

class SplitGroupScreen extends ConsumerWidget {
  const SplitGroupScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final g = (ref.watch(_groupsProvider).value ?? const <SplitGroupRow>[]).where((x) => x.id == id).firstOrNull;
    if (g == null) return Scaffold(appBar: AppBar());
    final exps = ref.watch(_expensesProvider(id)).value ?? const <SplitExpense>[];
    final balances = Splitter.balances(g.members, exps);
    final transfers = Splitter.settle(balances);
    final total = exps.where((e) => !e.settlement).fold<int>(0, (s, e) => s + e.amount);
    final repo = ref.read(splitRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(g.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            onSelected: (v) async {
              final fb = ActionFeedback.of(context);
              if (v == 'edit') {
                await editSplitGroup(context, ref, g, exps);
              } else if (v == 'archive') {
                if (!g.archived &&
                    !await fb.confirm(
                      title: 'Lưu trữ nhóm?',
                      message: '"${g.name}" sẽ chuyển xuống mục đã lưu trữ. Có thể mở lại sau.',
                      confirmLabel: 'Lưu trữ',
                      icon: Icons.inventory_2_outlined,
                    )) {
                  return;
                }
                await repo.setArchived(id, !g.archived);
                fb.done(g.archived ? 'Đã mở lại nhóm' : 'Đã lưu trữ nhóm', detail: g.name);
              } else {
                final router = GoRouter.of(context);
                final ok = await fb.confirm(
                  title: 'Xoá nhóm?',
                  message: '"${g.name}" và tất cả các khoản trong nhóm sẽ bị xoá vĩnh viễn',
                  confirmLabel: 'Xoá',
                  destructive: true,
                );
                if (!ok) return;
                router.popOr('/m/split');
                await repo.deleteGroup(id);
                fb.done('Đã xoá nhóm', detail: g.name, icon: Icons.delete_outline_rounded);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Sửa nhóm / thêm người')),
              PopupMenuItem(value: 'archive', child: Text(g.archived ? 'Mở lại nhóm' : 'Lưu trữ nhóm')),
              const PopupMenuItem(value: 'delete', child: Text('Xoá nhóm')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _ExpenseSheet(group: g),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Khoản chi'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LabelValue(
                label: Text('Tổng chi của nhóm', style: AppText.body.copyWith(color: c.textMuted)),
                value: Text(formatVnd(total), style: AppText.title.copyWith(color: c.text)),
              ),
              const SizedBox(height: 8),
              for (final m in g.members)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: LabelValue(
                    label: Text(m, style: AppText.body.copyWith(color: c.text)),
                    value: _BalanceText(amount: balances[m] ?? 0),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => editSplitGroup(context, ref, g, exps),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: Text('Thêm người · ${g.members.length} người (gồm Tôi)'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          SectionHeader(title: 'Cách trả cho gọn', count: transfers.isEmpty ? null : '${transfers.length}'),
          if (transfers.isEmpty)
            const EmptyState(compact: true, icon: Icons.check_circle_outline_rounded, title: 'Không ai nợ ai')
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final t in transfers)
                  ListTile(
                    title: Semantics(
                      label: '${t.from} trả ${t.to}',
                      child: Row(children: [
                        Flexible(child: Text(t.from, style: AppText.body.copyWith(color: c.text))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.arrow_forward_rounded, size: 16, color: c.textMuted),
                        ),
                        Flexible(child: Text(t.to, style: AppText.body.copyWith(color: c.text))),
                      ]),
                    ),
                    subtitle: Text(formatVnd(t.amount), style: AppText.label.copyWith(color: c.text)),
                    trailing: TextButton(
                      onPressed: () => ActionFeedback.of(context).run(
                        title: 'Xác nhận đã trả?',
                        message: '${t.from} trả ${t.to} ${formatVnd(t.amount)}',
                        confirmLabel: 'Đã trả',
                        icon: Icons.payments_outlined,
                        action: () => repo.addExpense(
                          groupId: id,
                          title: '${t.from} trả ${t.to}',
                          amount: t.amount,
                          payer: t.from,
                          participants: [t.to],
                          day: today(),
                          settlement: true,
                        ),
                        doneMessage: 'Đã ghi nhận trả tiền',
                        detail: '${t.from} → ${t.to} · ${formatVnd(t.amount)}',
                      ),
                      child: const Text('Đã trả'),
                    ),
                  ),
              ]),
            ),
          const SizedBox(height: 16),
          const SectionHeader(title: 'Các khoản'),
          if (exps.isEmpty) const EmptyState(compact: true, icon: Icons.receipt_long_outlined, title: 'Chưa có khoản nào'),
          if (exps.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final e in exps)
                  ListTile(
                    leading: Icon(e.settlement ? Icons.swap_horiz_rounded : Icons.receipt_outlined, color: e.settlement ? c.success : c.primary),
                    title: Text(e.title, style: AppText.body.copyWith(color: c.text)),
                    subtitle: Text(
                      e.settlement
                          ? formatDayLabel(e.day)
                          : '${e.payer} trả · chia ${e.participants.length == g.members.length ? 'cả nhóm' : e.participants.join(', ')} · ${formatDayLabel(e.day)}',
                      style: AppText.caption.copyWith(color: c.textMuted),
                    ),
                    trailing: Text(formatVnd(e.amount), style: AppText.label.copyWith(color: c.text)),
                    onLongPress: () => ActionFeedback.of(context).run(
                      title: 'Xoá khoản này?',
                      message: '"${e.title}" · ${formatVnd(e.amount)}',
                      confirmLabel: 'Xoá',
                      destructive: true,
                      action: () => repo.deleteExpense(e.id),
                      doneMessage: 'Đã xoá',
                      detail: e.title,
                    ),
                  ),
              ]),
            ),
          const SizedBox(height: 8),
          Text('Nhấn giữ một khoản để xoá.', style: AppText.caption.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({required this.group});
  final SplitGroupRow group;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late String _payer = SplitRepository.me;
  late final List<String> _members = [...widget.group.members];
  late final Set<String> _who = {..._members};

  /// Adds people to the group right from the sheet (and to this split).
  Future<void> _addPeople() async {
    final ctl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thêm người vào nhóm'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(context, v),
          decoration: const InputDecoration(hintText: 'An, Bình'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Không')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            onPressed: () => Navigator.pop(context, ctl.text),
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
    final names = _names(text ?? '').where((n) => !_members.contains(n)).toList();
    if (names.isEmpty) return;
    await ref.read(splitRepositoryProvider).updateGroup(widget.group.id, name: widget.group.name, members: [..._members, ...names]);
    if (mounted) {
      setState(() {
        _members.addAll(names);
        _who.addAll(names);
      });
    }
  }
  bool _recordMine = true;

  int get _value => parseMoney(_amount.text);

  Future<void> _save() async {
    await ref.read(splitRepositoryProvider).addExpense(
          groupId: widget.group.id,
          title: _title.text.trim().isEmpty ? 'Chi chung' : _title.text,
          amount: _value,
          payer: _payer,
          participants: [for (final m in _members) if (_who.contains(m)) m],
          day: today(),
          recordMyShare: _recordMine,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final members = _members;
    final share = _who.isEmpty ? 0 : Splitter.shares(_value, [for (final m in members) if (_who.contains(m)) m])[SplitRepository.me] ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Khoản chi chung', style: AppText.title.copyWith(color: c.text)),
          TextField(controller: _title, autofocus: true, decoration: const InputDecoration(labelText: 'Nội dung', hintText: 'vd: Lẩu tối')),
          TextField(
            controller: _amount,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tiền', hintText: 'vd 600000 hoặc 600k'),
          ),
          const SizedBox(height: 12),
          Text('Ai trả', style: AppText.label.copyWith(color: c.textMuted)),
          Wrap(spacing: 6, children: [
            for (final m in members) ChoicePill(label: m, selected: _payer == m, onTap: () => setState(() => _payer = m)),
          ]),
          const SizedBox(height: 8),
          Text('Chia đều cho', style: AppText.label.copyWith(color: c.textMuted)),
          Wrap(spacing: 6, children: [
            for (final m in members)
              ChoicePill(
                label: m,
                selected: _who.contains(m),
                avatar: Icon(_who.contains(m) ? Icons.check_rounded : Icons.add_rounded, size: 16, color: _who.contains(m) ? context.colors.primary : context.colors.textMuted),
                onTap: () => setState(() => _who.contains(m) ? _who.remove(m) : _who.add(m)),
              ),
            ChoicePill(
              label: 'Thêm người',
              selected: false,
              avatar: Icon(Icons.person_add_alt_1_outlined, size: 16, color: context.colors.primary),
              onTap: _addPeople,
            ),
          ]),
          if (_who.contains(SplitRepository.me))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ghi phần của tôi vào Tài chính'),
              subtitle: Text(share == 0 ? '' : formatVnd(share)),
              value: _recordMine,
              onChanged: (v) => setState(() => _recordMine = v),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _value <= 0 || _who.isEmpty ? null : _save,
            // Say why it is disabled instead of a grey "Lưu".
            child: Text(_value <= 0 ? 'Nhập số tiền để lưu' : (_who.isEmpty ? 'Chọn người chia' : 'Lưu')),
          ),
        ]),
      ),
    );
  }
}

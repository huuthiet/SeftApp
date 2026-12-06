import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';

final _itemsProvider = StreamProvider<List<ShoppingItemRow>>((ref) => ref.watch(shoppingRepositoryProvider).watchAll());

/// Shopping lists. Type several items at once ("sữa x2, trứng, 1kg táo");
/// when done, record what you paid as an expense.
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  final _input = TextEditingController();
  String _list = 'Đi chợ';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_input.text.trim().isEmpty) return;
    await ref.read(shoppingRepositoryProvider).add(_list, _input.text);
    _input.clear();
  }

  Future<void> _newList() async {
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Danh sách mới'),
        content: TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: 'vd: Đồ dùng nhà, Quà Tết')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, ctl.text.trim()), child: const Text('Tạo')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) setState(() => _list = name);
  }

  Future<void> _finish(List<ShoppingItemRow> done) async {
    final repo = ref.read(shoppingRepositoryProvider);
    final fb = ActionFeedback.of(context);
    final record = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xong ${done.length} món'),
        content: const Text('Xoá các món đã mua khỏi danh sách. Ghi luôn số tiền đã trả vào Tài chính?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Chỉ xoá')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ghi chi tiêu')),
        ],
      ),
    );
    if (record == null) return;
    await repo.clearDone(_list);
    if (record && mounted) {
      context.push('/txn/new');
    } else {
      fb.done('Đã xong ${done.length} món', detail: _list);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = ref.watch(_itemsProvider).value ?? const <ShoppingItemRow>[];
    final lists = {'Đi chợ', ...all.map((i) => i.list), _list}.toList();
    final items = all.where((i) => i.list == _list).toList();
    final open = items.where((i) => !i.done).toList();
    final done = items.where((i) => i.done).toList();
    final repo = ref.read(shoppingRepositoryProvider);

    Widget row(ShoppingItemRow i) => Dismissible(
          key: ValueKey('shop-${i.id}'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            color: c.dangerSoft,
            child: Icon(Icons.delete_outline_rounded, color: c.danger),
          ),
          confirmDismiss: (_) => ActionFeedback.of(context).confirm(title: 'Xoá món này?', message: '"${i.name}"', confirmLabel: 'Xoá', destructive: true),
          onDismissed: (_) async {
            final fb = ActionFeedback.of(context);
            await repo.delete(i.id);
            fb.done('Đã xoá', detail: i.name, icon: Icons.delete_outline_rounded);
          },
          child: CheckboxListTile(
            value: i.done,
            onChanged: (_) => repo.toggle(i),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              i.name,
              style: AppText.body.copyWith(color: i.done ? c.textMuted : c.text, decoration: i.done ? TextDecoration.lineThrough : null),
            ),
            secondary: i.qty.isEmpty ? null : Text(i.qty, style: AppText.label.copyWith(color: c.textMuted)),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Mua sắm')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final l in lists)
              ChoicePill(
                label: '$l (${all.where((i) => i.list == l && !i.done).length})',
                selected: l == _list,
                onTap: () => setState(() => _list = l),
              ),
            ActionChip(avatar: const Icon(Icons.add_rounded, size: 16), label: const Text('Danh sách'), onPressed: _newList),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            onSubmitted: (_) => _add(),
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              fillColor: c.surface,
              hintText: 'Thêm: sữa x2, trứng, 1kg táo',
              suffixIcon: IconButton(tooltip: 'Thêm', onPressed: _add, icon: const Icon(Icons.add_rounded)),
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty) const EmptyState(icon: Icons.shopping_basket_outlined, title: 'Danh sách trống', message: 'Gõ nhiều món cách nhau bằng dấu phẩy.'),
          if (open.isNotEmpty) AppCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [for (final i in open) row(i)])),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(title: 'Đã mua', count: '${done.length}', action: 'Xong', onAction: () => _finish(done)),
            AppCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [for (final i in done) row(i)])),
          ],
        ],
      ),
    );
  }
}

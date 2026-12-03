import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/icon_registry.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'finance_widgets.dart';

/// Categories & monthly budgets (expense / income tabs).
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  bool _income = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final month = startOfMonthNow();
    final cats = (ref.watch(categoriesProvider).value ?? const <TxnCategory>[]).where((x) => x.isIncome == _income).toList();
    final spent = {
      for (final t in ref.watch(categoryTotalsProvider((month, _income))).value ?? const <CategoryTotal>[]) t.categoryId: t.total,
    };
    final totalBudget = cats.fold<int>(0, (s, x) => s + (x.monthlyBudget ?? 0));

    return Scaffold(
      appBar: AppBar(title: const Text('Danh mục & ngân sách')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm danh mục'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          Row(children: [
            for (final (v, label) in const [(false, 'Chi tiêu'), (true, 'Thu nhập')]) ...[
              ChoiceChip(
                label: Text(label),
                selected: _income == v,
                showCheckmark: false,
                labelStyle: AppText.label.copyWith(color: _income == v ? c.surface : c.text),
                selectedColor: c.text,
                backgroundColor: c.surface,
                side: BorderSide.none,
                onSelected: (_) => setState(() => _income = v),
              ),
              const SizedBox(width: 8),
            ],
          ]),
          if (!_income) ...[
            const SizedBox(height: 12),
            Text(
              totalBudget == 0 ? 'Chạm vào danh mục để đặt ngân sách tháng.' : 'Tổng ngân sách tháng: ${formatVnd(totalBudget)}',
              style: AppText.label.copyWith(color: c.textMuted),
            ),
          ],
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final cat in cats)
                ListTile(
                  onTap: () => _edit(cat),
                  leading: CategoryBadge(iconKey: cat.iconKey, colorIndex: cat.colorIndex, isIncome: cat.isIncome),
                  title: Text(cat.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                  subtitle: Text(
                    [
                      if (cat.monthlyBudget != null) 'Ngân sách ${formatVnd(cat.monthlyBudget!)}',
                      'Tháng này ${formatVnd(spent[cat.id] ?? 0)}',
                    ].join(' · '),
                    style: AppText.caption.copyWith(
                      color: cat.monthlyBudget != null && (spent[cat.id] ?? 0) > cat.monthlyBudget! ? c.danger : c.textMuted,
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                ),
            ]),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(TxnCategory? cat) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => CategorySheet(category: cat, isIncome: cat?.isIncome ?? _income),
      );
}

DateTime startOfMonthNow() => DateTime(DateTime.now().year, DateTime.now().month);

/// Add / edit a category: name, icon, color, budget, quick-add keywords.
class CategorySheet extends ConsumerStatefulWidget {
  const CategorySheet({super.key, this.category, required this.isIncome});
  final TxnCategory? category;
  final bool isIncome;

  @override
  ConsumerState<CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late final _keywords = TextEditingController(text: widget.category?.keywords?.replaceAll(',', ', ') ?? '');
  late String _icon = widget.category?.iconKey ?? 'other';
  late int? _color = widget.category?.colorIndex;
  late int? _budget = widget.category?.monthlyBudget;

  @override
  void dispose() {
    _name.dispose();
    _keywords.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cat = widget.category;
    final repo = ref.read(financeRepositoryProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CategoryBadge(iconKey: _icon, colorIndex: _color, isIncome: widget.isIncome, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Text(cat == null ? 'Danh mục mới' : 'Sửa danh mục', style: AppText.title.copyWith(color: c.text)),
            ),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: cat == null,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(fillColor: c.bg, labelText: 'Tên danh mục'),
          ),
          const SizedBox(height: 14),
          Text('Màu', style: AppText.label.copyWith(color: c.textMuted)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < c.series.length; i++)
              GestureDetector(
                onTap: () => setState(() => _color = _color == i ? null : i),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: c.series[i],
                    shape: BoxShape.circle,
                    border: Border.all(color: _color == i ? c.text : Colors.transparent, width: 3),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Text('Biểu tượng', style: AppText.label.copyWith(color: c.textMuted)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final key in IconRegistry.categoryKeys)
              GestureDetector(
                onTap: () => setState(() => _icon = key),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: key == _icon ? c.primary : c.surface2),
                  child: Icon(IconRegistry.of(key), size: 20, color: key == _icon ? c.onPrimary : c.text),
                ),
              ),
          ]),
          if (!widget.isIncome) ...[
            const SizedBox(height: 14),
            MoneyField(initial: _budget, label: 'Ngân sách mỗi tháng (bỏ trống = không đặt)', onChanged: (v) => _budget = v),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _keywords,
            decoration: InputDecoration(
              fillColor: c.bg,
              labelText: 'Từ khoá Thêm nhanh',
              hintText: 'vd: phở, bún, cơm',
              helperText: 'Gõ "-45k phở" sẽ tự vào danh mục này',
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _name.text.trim().isEmpty
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    final budget = (_budget ?? 0) > 0 ? _budget : null;
                    if (cat == null) {
                      await repo.addCategory(
                        name: _name.text,
                        isIncome: widget.isIncome,
                        iconKey: _icon,
                        colorIndex: _color,
                        monthlyBudget: budget,
                        keywords: _keywords.text,
                      );
                    } else {
                      await repo.updateCategory(cat.id,
                          name: _name.text, iconKey: _icon, colorIndex: _color, monthlyBudget: budget, keywords: _keywords.text);
                    }
                    nav.pop();
                  },
            child: Text(cat == null ? 'Thêm' : 'Lưu'),
          ),
          if (cat != null)
            TextButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Xoá danh mục?'),
                    content: Text('Các giao dịch thuộc "${cat.name}" sẽ chuyển thành "Chưa phân loại".'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
                      TextButton(onPressed: () => Navigator.pop(context, true), child: Text('Xoá', style: TextStyle(color: c.danger))),
                    ],
                  ),
                );
                if (ok != true) return;
                await repo.deleteCategory(cat.id);
                nav.pop();
              },
              child: Text('Xoá danh mục', style: TextStyle(color: c.danger)),
            ),
        ]),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'quick_add_parser.dart';

Future<void> showQuickAddSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const QuickAddSheet(),
  );
}

/// Figma screen "02 · Thêm nhanh".
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key});

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _controller = TextEditingController();
  final _parser = QuickAddParser();
  ParsedInput _parsed = const EmptyInput();

  static const _examples = ['-45k ăn trưa', '+15tr lương', 'xong đọc sách', 'note: ý tưởng…', 'họp T6 9h #work'];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) => setState(() => _parsed = _parser.parse(v));

  void _save() {
    final p = _parsed;
    final now = DateTime.now();
    final id = now.microsecondsSinceEpoch.toString();
    switch (p) {
      case TaskInput():
        ref.read(tasksProvider.notifier).add(Task(
              id: id,
              title: p.title,
              due: p.due,
              hasTime: p.hasTime,
              tags: p.tags,
              priority: switch (p.priority) { 1 => Priority.p1, 2 => Priority.p2, 3 => Priority.p3, _ => Priority.none },
            ));
      case TxnInput():
        ref.read(txnsProvider.notifier).add(Txn(
              id: id,
              name: p.note.isEmpty ? (p.amount > 0 ? 'Thu nhập' : 'Chi tiêu') : p.note,
              amount: p.amount,
              account: 'Tiền mặt',
              at: now,
              icon: p.amount > 0 ? Icons.savings_outlined : Icons.receipt_long_outlined,
            ));
      case HabitCheckInput():
        final habits = ref.read(habitsProvider);
        final match = habits.where((h) => h.name.toLowerCase().contains(p.name.toLowerCase())).firstOrNull;
        if (match != null && !match.doneToday) ref.read(habitsProvider.notifier).toggleToday(match.id);
      case NoteInput():
        // TODO: notes module (phase 2) — for now store as an undated task in Inbox.
        ref.read(tasksProvider.notifier).add(Task(id: id, title: p.text, tags: const ['ghi-chú']));
      case EmptyInput():
        return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text('Thêm nhanh', style: AppText.title.copyWith(color: c.text))),
            IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: c.textMuted)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _onChanged,
            onSubmitted: (_) => _save(),
            textInputAction: TextInputAction.done,
            style: AppText.bodyMedium.copyWith(color: c.text),
            decoration: InputDecoration(
              hintText: 'gọi mẹ mai 17h #gia-đình',
              suffixIcon: Icon(Icons.mic_none_rounded, color: c.text),
            ),
          ),
          const SizedBox(height: 12),
          _Preview(parsed: _parsed),
          const SizedBox(height: 14),
          Text('Gợi ý cú pháp', style: AppText.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _examples)
                ActionChip(
                  label: Text(e, style: AppText.label.copyWith(color: c.textMuted)),
                  backgroundColor: c.surface,
                  side: BorderSide(color: c.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  onPressed: () {
                    _controller.text = e;
                    _onChanged(e);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _parsed is EmptyInput ? null : _save,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(switch (_parsed) {
              TaskInput() => 'Lưu việc',
              TxnInput() => 'Lưu giao dịch',
              HabitCheckInput() => 'Đánh dấu thói quen',
              NoteInput() => 'Lưu ghi chú',
              EmptyInput() => 'Lưu',
            }),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.parsed});
  final ParsedInput parsed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final chips = <(IconData, String, Color)>[];
    switch (parsed) {
      case TaskInput(:final title, :final due, :final hasTime, :final tags, :final priority):
        chips.add((Icons.check_box_outlined, 'Việc: $title', c.text));
        if (due != null) chips.add((Icons.event_outlined, _dueLabel(due, hasTime), c.text));
        for (final t in tags) {
          chips.add((Icons.sell_outlined, '#$t', c.text));
        }
        if (priority > 0) chips.add((Icons.flag_outlined, 'Ưu tiên P$priority', c.warning));
      case TxnInput(:final amount, :final note):
        chips.add((
          amount > 0 ? Icons.trending_up_rounded : Icons.payments_outlined,
          '${amount > 0 ? 'Thu' : 'Chi'} ${formatVnd(amount.abs())}',
          amount > 0 ? c.success : c.text,
        ));
        if (note.isNotEmpty) chips.add((Icons.notes_rounded, note, c.text));
      case HabitCheckInput(:final name):
        chips.add((Icons.local_fire_department_outlined, 'Hoàn thành: $name', c.success));
      case NoteInput(:final text):
        chips.add((Icons.menu_book_outlined, 'Ghi chú: $text', c.text));
      case EmptyInput():
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SeftApp hiểu là', style: AppText.caption.copyWith(color: c.primary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (icon, label, color) in chips)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 14, color: color == c.text ? c.primary : color),
                    const SizedBox(width: 5),
                    Flexible(child: Text(label, style: AppText.label.copyWith(color: color))),
                  ]),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _dueLabel(DateTime due, bool hasTime) {
    final now = DateTime.now();
    final diff = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final day = switch (diff) {
      0 => 'Hôm nay',
      1 => 'Mai',
      2 => 'Ngày kia',
      _ => '${weekdayShort[due.weekday - 1]} ${due.day}/${due.month}',
    };
    return hasTime ? '$day, ${formatTime(due)}' : day;
  }
}

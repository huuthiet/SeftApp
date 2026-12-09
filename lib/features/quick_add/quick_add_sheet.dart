import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'quick_add_parser.dart';
import 'quick_add_suggest.dart';
import 'voice_input.dart';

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
  final _focus = FocusNode();
  final _parser = QuickAddParser();
  final _voice = VoiceInput();
  ParsedInput _parsed = const EmptyInput();

  /// Set while saving: repeated taps (or Enter + tap) must not add the same
  /// item twice.
  bool _saving = false;

  /// Text before voice input started; recognised words are appended to it.
  String _voiceBase = '';

  static const _examples = [
    '-45k ăn trưa',
    '-50k grab @ví',
    '+15tr lương',
    'xong đọc sách',
    'note: ý tưởng…',
    'họp T6 9h #work',
  ];

  @override
  void initState() {
    super.initState();
    // Text and cursor moves both refresh the preview and suggestions.
    _controller.addListener(() => setState(() => _parsed = _parser.parse(_controller.text)));
  }

  @override
  void dispose() {
    _voice.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setText(String text, [int? cursor]) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor ?? text.length),
    );
  }

  Future<void> _toggleVoice() async {
    if (_voice.listening.value) {
      await _voice.stop();
      return;
    }
    final t = _controller.text.trimRight();
    _voiceBase = t.isEmpty ? '' : '$t ';
    final error = await _voice.start(
      onResult: (words, _) {
        if (mounted) _setText('$_voiceBase$words');
      },
    );
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    } else if (!_voice.hasVietnamese) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Máy chưa có gói nhận giọng nói tiếng Việt — đang dùng ngôn ngữ mặc định')),
      );
    }
  }

  Future<void> _save() async {
    final p = _parsed;
    if (p is EmptyInput || _saving) return;
    setState(() => _saving = true);
    try {
      await _doSave(p);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _doSave(ParsedInput p) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    await _voice.stop();
    late final String message;
    SnackBarAction? action;
    switch (p) {
      case TaskInput():
        final id = await ref
            .read(taskRepositoryProvider)
            .add(title: p.title, due: p.due, hasTime: p.hasTime, tags: p.tags, priority: priorityFromInt(p.priority));
        // Say where it went: a task due later is not in "Hôm nay".
        message =
            'Đã thêm việc "${p.title}"${p.due == null ? ' vào Inbox' : ' · ${formatDue(p.due!, hasTime: p.hasTime)}'}';
        action = SnackBarAction(label: 'Xem', onPressed: () => router.push('/task/$id'));
      case TxnInput():
        final account = p.account == null
            ? null
            : matchAccount(p.account!, ref.read(accountsProvider).value ?? const []);
        await ref.read(financeRepositoryProvider).addTxn(amount: p.amount, note: p.note, accountId: account?.id);
        // Transactions live in Tài chính, not in the task lists (bug video _5).
        message = 'Đã lưu giao dịch ${formatVnd(p.amount, signed: true)}${account == null ? '' : ' · ${account.name}'}';
        action = SnackBarAction(label: 'Xem', onPressed: () => router.go('/finance'));
      case EmptyInput():
        return;
      case HabitCheckInput():
        final habit = matchHabit(p.name, ref.read(habitsProvider).value ?? const []);
        if (habit == null) {
          message = 'Không tìm thấy thói quen "${p.name}"';
        } else {
          if (!habit.doneToday) await ref.read(habitRepositoryProvider).toggle(habit.id);
          message = 'Đã đánh dấu "${habit.name}"';
        }
      case NoteInput():
        await ref.read(noteRepositoryProvider).add(p.text);
        message = 'Đã lưu ghi chú';
        action = SnackBarAction(label: 'Xem', onPressed: () => router.push('/notes'));
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final value = _controller.value;
    final suggestions = suggest(
      value.text,
      value.selection.isValid ? value.selection.baseOffset : value.text.length,
      tags: ref.watch(usedTagsProvider),
      // "@account" only means something for transactions.
      accounts: _parsed is TxnInput ? accounts : const [],
      habits: habits,
    );

    // The content scrolls and the save button stays pinned just above the
    // keyboard: before, the column was taller than the space left by the
    // keyboard and the button was cut off under it (bug videos _4, _5).
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Thêm nhanh', style: AppText.title.copyWith(color: c.text)),
              ),
              IconButton(
                tooltip: 'Đóng',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: c.textMuted),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  ValueListenableBuilder(
                    valueListenable: _voice.listening,
                    builder: (context, listening, _) => TextField(
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: true,
                      onSubmitted: (_) => _save(),
                      textInputAction: TextInputAction.done,
                      style: AppText.bodyMedium.copyWith(color: c.text),
                      decoration: InputDecoration(
                        hintText: listening ? 'Đang nghe… vd "chi 45 nghìn ăn trưa"' : 'gọi mẹ mai 17h #gia-đình',
                        suffixIcon: IconButton(
                          tooltip: listening ? 'Dừng nghe' : 'Nói để nhập',
                          onPressed: _toggleVoice,
                          icon: listening
                              ? Icon(Icons.stop_circle_rounded, color: c.danger)
                              : Icon(Icons.mic_none_rounded, color: c.text),
                        ),
                      ),
                    ),
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _SuggestionBar(
                      suggestions: suggestions,
                      onPick: (s) {
                        final (text, cursor) = s.applyTo(_controller.text);
                        _setText(text, cursor);
                        _focus.requestFocus();
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  _Preview(parsed: _parsed, accounts: accounts, habits: habits),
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
                          onPressed: () => _setText(e),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _parsed is EmptyInput || _saving ? null : _save,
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

/// Tappable completions for the token under the cursor.
class _SuggestionBar extends StatelessWidget {
  const _SuggestionBar({required this.suggestions, required this.onPick});
  final List<Suggestion> suggestions;
  final ValueChanged<Suggestion> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in suggestions) ...[
            ActionChip(
              avatar: Icon(
                switch (s.kind) {
                  SuggestionKind.tag => Icons.sell_outlined,
                  SuggestionKind.account => Icons.account_balance_wallet_outlined,
                  SuggestionKind.habit => Icons.local_fire_department_outlined,
                },
                size: 16,
                color: c.primary,
              ),
              label: Text(s.label, style: AppText.label.copyWith(color: c.text)),
              backgroundColor: c.primarySoft,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onPressed: () => onPick(s),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.parsed, required this.accounts, required this.habits});
  final ParsedInput parsed;
  final List<Account> accounts;
  final List<Habit> habits;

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
      case TxnInput(:final amount, :final note, :final account):
        chips.add((
          amount > 0 ? Icons.trending_up_rounded : Icons.payments_outlined,
          '${amount > 0 ? 'Thu' : 'Chi'} ${formatVnd(amount.abs())}',
          amount > 0 ? c.success : c.text,
        ));
        if (note.isNotEmpty) chips.add((Icons.notes_rounded, note, c.text));
        if (account != null) {
          final a = matchAccount(account, accounts);
          chips.add(
            a == null
                ? (Icons.error_outline_rounded, 'Không thấy tài khoản "@$account" — dùng mặc định', c.warning)
                : (Icons.account_balance_wallet_outlined, a.name, c.text),
          );
        }
      case HabitCheckInput(:final name):
        final h = matchHabit(name, habits);
        chips.add(
          h == null
              ? (
                  Icons.error_outline_rounded,
                  name.isEmpty ? 'Gõ tên thói quen' : 'Không tìm thấy thói quen "$name"',
                  c.warning,
                )
              : (
                  Icons.local_fire_department_outlined,
                  h.doneToday ? '${h.name} — đã xong hôm nay' : 'Hoàn thành: ${h.name}',
                  c.success,
                ),
        );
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: color == c.text ? c.primary : color),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(label, style: AppText.label.copyWith(color: color)),
                      ),
                    ],
                  ),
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

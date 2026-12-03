/// Rule-based Vietnamese quick-add parser (no AI).
///
/// Examples:
///   "gọi mẹ mai 17h #gia-đình !2"  -> TaskInput(title: "gọi mẹ", due: tomorrow 17:00, tags, P2)
///   "-45k ăn trưa"                  -> TxnInput(amount: -45000, note: "ăn trưa")
///   "+15tr lương"                   -> TxnInput(amount: 15000000, note: "lương")
///   "-50k grab @momo"               -> TxnInput(amount: -50000, note: "grab", account: "momo")
///   "chi 45 nghìn ăn trưa"          -> TxnInput(amount: -45000, …)  (voice-friendly)
///   "xong đọc sách" / "✓ đọc sách"  -> HabitCheckInput(name: "đọc sách")
///   "note: ý tưởng app"             -> NoteInput(text: "ý tưởng app")
library;

sealed class ParsedInput {
  const ParsedInput();
}

class TaskInput extends ParsedInput {
  const TaskInput({required this.title, this.due, this.hasTime = false, this.tags = const [], this.priority = 0});
  final String title;
  final DateTime? due;
  final bool hasTime;
  final List<String> tags;

  /// 0 = none, 1 = highest.
  final int priority;
}

class TxnInput extends ParsedInput {
  const TxnInput({required this.amount, required this.note, this.account});

  /// VND; negative = expense.
  final int amount;
  final String note;

  /// Raw account token after "@" (e.g. "momo"), resolve with `matchAccount`.
  final String? account;
}

class HabitCheckInput extends ParsedInput {
  const HabitCheckInput(this.name);
  final String name;
}

class NoteInput extends ParsedInput {
  const NoteInput(this.text);
  final String text;
}

class EmptyInput extends ParsedInput {
  const EmptyInput();
}

class QuickAddParser {
  QuickAddParser({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  static const _num = r'(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d+)?)';
  static const _unit = r'(k|nghìn|ngàn|tr|triệu|m|đồng|đ|d)?';
  static final _amount = RegExp('^([+-])\\s*$_num\\s*$_unit(?=\\s|\$)', caseSensitive: false);

  /// Spoken form: "chi 45 nghìn …", "thu 15 triệu …".
  static final _spokenAmount =
      RegExp('^(chi|tiêu|trả|thu|nhận)\\s+$_num\\s*$_unit(?=\\s|\$)', caseSensitive: false);
  static final _account = RegExp(r'(?:^|\s)@([\p{L}\p{N}_-]+)', unicode: true);
  static final _tag = RegExp(r'(?:^|\s)#([\p{L}\p{N}_-]+)', unicode: true);
  static final _priority = RegExp(r'(?:^|\s)!([1-3])(?=\s|$)');
  static final _time = RegExp(r'(?:^|\s)(?:lúc\s+)?(\d{1,2})(?:h|:|giờ)(\d{2})?(?:\s*(sáng|trưa|chiều|tối))?(?=\s|$)', caseSensitive: false);

  ParsedInput parse(String raw) {
    final input = raw.trim();
    if (input.isEmpty) return const EmptyInput();
    final lower = input.toLowerCase();

    // Note
    for (final p in ['note:', 'ghi chú:', 'gc:']) {
      if (lower.startsWith(p)) return NoteInput(input.substring(p.length).trim());
    }

    // Habit check
    for (final p in ['✓', 'xong ', 'done ']) {
      if (lower.startsWith(p)) return HabitCheckInput(input.substring(p.length).trim());
    }

    // Transaction
    final am = _amount.firstMatch(input);
    if (am != null) return _txn(input, am, am.group(1) == '-' ? -1 : 1, requireUnit: false)!;
    final sm = _spokenAmount.firstMatch(input);
    if (sm != null) {
      final sign = const {'thu', 'nhận'}.contains(sm.group(1)!.toLowerCase()) ? 1 : -1;
      final t = _txn(input, sm, sign, requireUnit: true);
      if (t != null) return t;
    }

    return _parseTask(input);
  }

  /// [m] groups: 2 = number, 3 = unit. With [requireUnit] (spoken form) a
  /// bare small number is not money: "thu 2 cái áo" stays a task.
  TxnInput? _txn(String input, RegExpMatch m, int sign, {required bool requireUnit}) {
    final raw = m.group(2)!;
    final unit = (m.group(3) ?? '').toLowerCase();
    // "45.000" / "1,500,000" = thousands separators; "1,5" / "2.5" = decimal.
    final n = RegExp(r'^\d{1,3}(?:[.,]\d{3})+$').hasMatch(raw)
        ? double.parse(raw.replaceAll(RegExp('[.,]'), ''))
        : double.parse(raw.replaceAll(',', '.'));
    final mult = switch (unit) {
      'k' || 'nghìn' || 'ngàn' => 1000,
      'tr' || 'triệu' || 'm' => 1000000,
      _ => 1,
    };
    final amount = (n * mult).round();
    if (requireUnit && unit.isEmpty && amount < 1000) return null;

    var note = input.substring(m.end);
    String? account;
    final acc = _account.firstMatch(note);
    if (acc != null) {
      account = acc.group(1);
      note = note.replaceFirst(_account, ' ');
    }
    return TxnInput(amount: sign * amount, note: note.replaceAll(RegExp(r'\s+'), ' ').trim(), account: account);
  }

  TaskInput _parseTask(String input) {
    var text = ' $input ';
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);

    final tags = [for (final m in _tag.allMatches(text)) m.group(1)!];
    text = text.replaceAll(_tag, ' ');

    var priority = 0;
    final pm = _priority.firstMatch(text);
    if (pm != null) {
      priority = int.parse(pm.group(1)!);
      text = text.replaceFirst(_priority, ' ');
    }

    // Time
    int? hour;
    int minute = 0;
    final tm = _time.firstMatch(text);
    if (tm != null) {
      hour = int.parse(tm.group(1)!);
      minute = int.tryParse(tm.group(2) ?? '') ?? 0;
      final period = tm.group(3)?.toLowerCase();
      if ((period == 'chiều' || period == 'tối') && hour < 12) hour += 12;
      if (period == 'trưa' && hour < 11) hour += 12;
      if (hour > 23 || minute > 59) {
        hour = null;
      } else {
        text = text.replaceFirst(_time, ' ');
      }
    }

    // Date
    DateTime? date;
    final dateRules = <(RegExp, DateTime Function())>[
      (RegExp(r'(?:^|\s)(?:hôm nay|nay)(?=\s|$)'), () => today),
      (RegExp(r'(?:^|\s)(?:ngày kia|mốt)(?=\s|$)'), () => today.add(const Duration(days: 2))),
      (RegExp(r'(?:^|\s)(?:ngày mai|mai)(?=\s|$)'), () => today.add(const Duration(days: 1))),
      (RegExp(r'(?:^|\s)tuần sau(?=\s|$)'), () => today.add(Duration(days: 8 - today.weekday))),
    ];
    for (final (re, f) in dateRules) {
      if (re.hasMatch(text.toLowerCase())) {
        date = f();
        text = text.replaceFirst(RegExp(re.pattern, caseSensitive: false), ' ');
        break;
      }
    }
    if (date == null) {
      final wd = RegExp(r'(?:^|\s)(?:thứ\s*([2-7])|t([2-7])|(cn|chủ nhật))(?=\s|$)', caseSensitive: false);
      final m = wd.firstMatch(text);
      if (m != null) {
        final target = m.group(3) != null ? 7 : int.parse(m.group(1) ?? m.group(2)!) - 1; // 1=Mon..7=Sun
        var diff = (target - today.weekday) % 7;
        if (diff == 0) diff = 7;
        date = today.add(Duration(days: diff));
        text = text.replaceFirst(wd, ' ');
      }
    }

    DateTime? due;
    if (date != null || hour != null) {
      final base = date ?? today;
      due = hour == null ? base : DateTime(base.year, base.month, base.day, hour, minute);
      // "17h" alone already passed today -> tomorrow
      if (date == null && hour != null && due.isBefore(now)) due = due.add(const Duration(days: 1));
    }

    final title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return TaskInput(
      title: title.isEmpty ? input.trim() : _capitalize(title),
      due: due,
      hasTime: hour != null,
      tags: tags,
      priority: priority,
    );
  }

  static String _capitalize(String s) => s[0].toUpperCase() + s.substring(1);
}

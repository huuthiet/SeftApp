/// Autocomplete for the Quick Add field: `#tag`, `@account`, and habit names
/// after "xong" / "done" / "✓". Pure functions so they are easy to test.
library;

import '../../core/utils/text.dart';
import '../../data/models.dart';

enum SuggestionKind { tag, account, habit }

/// Replace `text[start, end)` with [insert] when picked.
class Suggestion {
  const Suggestion({required this.kind, required this.label, required this.insert, required this.start, required this.end});
  final SuggestionKind kind;
  final String label;
  final String insert;
  final int start;
  final int end;

  /// New text and cursor offset after picking this suggestion.
  (String, int) applyTo(String text) {
    final rest = text.substring(end);
    // Avoid a double space when the cursor was before an existing space.
    final ins = rest.startsWith(' ') ? insert.trimRight() : insert;
    return (text.replaceRange(start, end, ins), start + ins.length + (rest.startsWith(' ') ? 1 : 0));
  }
}

/// Account name as an `@` token: "Ví điện tử" -> "ví-điện-tử".
String accountToken(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');

/// Resolves an `@token` to an account: exact name, then initials ("vdt"),
/// then prefix, then contains — all accent- and space-insensitive.
Account? matchAccount(String token, List<Account> accounts) {
  final q = compactVi(token);
  if (q.isEmpty) return null;
  for (final test in <bool Function(Account)>[
    (a) => compactVi(a.name) == q,
    (a) => initialsVi(a.name) == q,
    (a) => compactVi(a.name).startsWith(q),
    (a) => compactVi(a.name).contains(q),
  ]) {
    final hit = accounts.where(test).firstOrNull;
    if (hit != null) return hit;
  }
  return null;
}

const habitCheckPrefixes = ['✓', 'xong ', 'done '];

List<Suggestion> suggest(
  String text,
  int cursor, {
  List<String> tags = const [],
  List<Account> accounts = const [],
  List<Habit> habits = const [],
  int limit = 6,
}) {
  if (cursor < 0 || cursor > text.length) cursor = text.length;

  // Habit name after a check prefix: the whole remainder is the query.
  final lower = text.toLowerCase();
  for (final p in habitCheckPrefixes) {
    if (lower.startsWith(p) && cursor >= p.length) {
      final start = text.length > p.length && text[p.length] == ' ' ? p.length + 1 : p.length;
      if (cursor < start) return const [];
      final q = foldVi(text.substring(start, cursor).trim());
      final candidates = habits.where((h) => h.active).toList()
        ..sort((a, b) => (a.doneToday ? 1 : 0).compareTo(b.doneToday ? 1 : 0));
      return [
        for (final h in candidates)
          if (foldVi(h.name).contains(q) && foldVi(h.name) != q)
            Suggestion(kind: SuggestionKind.habit, label: h.name, insert: h.name, start: start, end: text.length),
      ].take(limit).toList();
    }
  }

  // Token being typed: from the last whitespace before the cursor.
  final before = text.substring(0, cursor);
  final start = before.lastIndexOf(RegExp(r'\s')) + 1;
  final token = before.substring(start);
  if (token.isEmpty) return const [];
  // Whole token, including any characters right after the cursor.
  final after = RegExp(r'^\S*').firstMatch(text.substring(cursor))!.group(0)!;
  final end = cursor + after.length;
  final q = foldVi(token.substring(1));

  if (token.startsWith('#')) {
    return [
      for (final t in tags)
        if (foldVi(t).startsWith(q) && foldVi(t) != q)
          Suggestion(kind: SuggestionKind.tag, label: '#$t', insert: '#$t ', start: start, end: end),
    ].take(limit).toList();
  }
  if (token.startsWith('@')) {
    final cq = compactVi(token.substring(1));
    return [
      for (final a in accounts)
        if ((compactVi(a.name).contains(cq) || initialsVi(a.name).startsWith(cq)) && accountToken(a.name) != token.substring(1).toLowerCase())
          Suggestion(kind: SuggestionKind.account, label: a.name, insert: '@${accountToken(a.name)} ', start: start, end: end),
    ].take(limit).toList();
  }
  return const [];
}

/// Active habit matching [name] accent-insensitively: exact first, then
/// contains either way (same rule as `HabitRepository.findByName`).
Habit? matchHabit(String name, List<Habit> habits) {
  final q = foldVi(name.trim());
  if (q.isEmpty) return null;
  final active = habits.where((h) => h.active);
  return active.where((h) => foldVi(h.name) == q).firstOrNull ??
      active.where((h) => foldVi(h.name).contains(q) || q.contains(foldVi(h.name))).firstOrNull;
}

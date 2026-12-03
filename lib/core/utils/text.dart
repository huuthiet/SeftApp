/// Vietnamese-aware text helpers for matching user input.
library;

const _from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

final _map = {for (var i = 0; i < _from.length; i++) _from[i]: _to[i]};

/// Lowercase without diacritics: "Ví Điện Tử" -> "vi dien tu".
String foldVi(String s) {
  final lower = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    b.write(_map[ch] ?? ch);
  }
  // Decomposed input (NFD): drop combining marks.
  return b.toString().replaceAll(RegExp(r'[̀-ͯ]'), '');
}

/// [foldVi] without spaces, dashes or underscores: "Ví điện-tử" -> "vidientu".
String compactVi(String s) => foldVi(s).replaceAll(RegExp(r'[\s_-]+'), '');

/// Initials of each word: "Ví điện tử" -> "vdt".
String initialsVi(String s) =>
    foldVi(s).split(RegExp(r'[\s_-]+')).where((w) => w.isNotEmpty).map((w) => w[0]).join();

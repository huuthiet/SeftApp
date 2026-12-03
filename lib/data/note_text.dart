/// Helpers for Markdown notes: tags are `#words` in the body.
library;

final _tag = RegExp(r'(?:^|\s)#([\p{L}\p{N}_-]+)', unicode: true);

/// Lower-cased tags in order of first appearance. Markdown headings
/// ("# Title") are not tags because a space follows the #.
List<String> noteTags(String body) {
  final seen = <String>{};
  return [
    for (final m in _tag.allMatches(body))
      if (seen.add(m.group(1)!.toLowerCase())) m.group(1)!.toLowerCase(),
  ];
}

/// One line of plain text for list previews: drops heading marks, list
/// bullets, emphasis and checkbox syntax.
String plainLine(String line) => line
    .replaceFirst(RegExp(r'^\s{0,3}#{1,6}\s+'), '')
    .replaceFirst(RegExp(r'^\s*([-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?'), '')
    .replaceAll(RegExp(r'(\*\*|__|\*|_|`|~~)'), '')
    .trim();

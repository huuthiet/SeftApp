/// Atlassian Document Format (ADF): what Jira sends for descriptions and
/// comments, rendered like Jira does (paragraphs, lists, code, smart links,
/// mentions…), plus helpers to build and read it.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import 'jira_models.dart';

List<Map<String, Object?>> _content(Object? node) =>
    node is Map && node['content'] is List ? [for (final c in node['content'] as List) if (c is Map) c.cast<String, Object?>()] : const [];

Map<String, Object?> _attrs(Map<String, Object?> node) => node['attrs'] is Map ? (node['attrs'] as Map).cast<String, Object?>() : const {};

/// A comment / description from plain text. Blank lines split paragraphs,
/// single newlines become line breaks, and "@Tên" of a [mentions] entry
/// becomes a mention (notifies that person in Jira).
AdfDoc adfFromText(String text, {List<JiraUser> mentions = const []}) {
  final names = [...mentions]..sort((a, b) => b.displayName.length.compareTo(a.displayName.length));
  List<Map<String, Object?>> inline(String line) {
    final out = <Map<String, Object?>>[];
    var rest = line;
    while (rest.isNotEmpty) {
      var at = -1;
      JiraUser? who;
      for (final u in names) {
        final i = rest.indexOf('@${u.displayName}');
        if (i >= 0 && (at < 0 || i < at)) {
          at = i;
          who = u;
        }
      }
      if (who == null) {
        out.add({'type': 'text', 'text': rest});
        break;
      }
      if (at > 0) out.add({'type': 'text', 'text': rest.substring(0, at)});
      out.add({
        'type': 'mention',
        'attrs': {'id': who.accountId, 'text': '@${who.displayName}'},
      });
      rest = rest.substring(at + who.displayName.length + 1);
    }
    return out;
  }

  return {
    'type': 'doc',
    'version': 1,
    'content': [
      for (final para in text.trim().split(RegExp(r'\n\s*\n')))
        {
          'type': 'paragraph',
          'content': [
            for (final (i, line) in para.split('\n').indexed) ...[
              if (i > 0) {'type': 'hardBreak'},
              ...inline(line),
            ],
          ],
        },
    ],
  };
}

/// Text of [doc] without formatting (search, previews, tests).
String adfPlainText(AdfDoc? doc) {
  if (doc == null) return '';
  final b = StringBuffer();
  void walk(Map<String, Object?> n) {
    switch (n['type']) {
      case 'text':
        b.write(n['text'] ?? '');
      case 'mention' || 'emoji' || 'status':
        b.write(_attrs(n)['text'] ?? '');
      case 'inlineCard' || 'blockCard':
        b.write(smartLinkTitle('${_attrs(n)['url'] ?? ''}'));
      case 'hardBreak':
        b.write('\n');
      default:
        for (final c in _content(n)) {
          walk(c);
        }
        if (n['type'] == 'paragraph' || n['type'] == 'heading' || n['type'] == 'listItem' || n['type'] == 'codeBlock') b.write('\n');
    }
  }

  walk(doc);
  return b.toString().trim();
}

bool adfIsEmpty(AdfDoc? doc) => adfPlainText(doc).isEmpty && !_hasMedia(doc);

bool _hasMedia(Object? n) => n is Map && (n['type'] == 'media' || _content(n).any(_hasMedia));

/// Title for a smart link. Jira resolves real titles through its link
/// service; until then: Confluence page name from the URL, known tools,
/// else the host.
String smartLinkTitle(String url) {
  try {
    return _smartLinkTitle(url);
  } catch (_) {
    return url;
  }
}

String _smartLinkTitle(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  final lower = url.toLowerCase();
  if (lower.contains('swagger')) return 'Swagger UI';
  if (uri.host.contains('github.com') && uri.pathSegments.length >= 2) {
    final s = uri.pathSegments;
    return s.length >= 4 && s[2] == 'pull' ? '${s[1]} #${s[3]}' : '${s[0]}/${s[1]}';
  }
  final pages = uri.pathSegments.indexOf('pages');
  if (pages >= 0 && uri.pathSegments.length > pages + 2) {
    // pathSegments are already decoded; Confluence uses '+' for spaces.
    return uri.pathSegments.last.replaceAll('+', ' ');
  }
  if (uri.host.contains('figma.com')) return 'Figma';
  return uri.host.replaceFirst('www.', '');
}

/// Renders an ADF document. [onOpenLink] gets links and smart links.
class AdfView extends StatefulWidget {
  const AdfView(this.doc, {super.key, this.onOpenLink, this.emptyText = 'Chưa có mô tả'});
  final AdfDoc? doc;
  final ValueChanged<String>? onOpenLink;
  final String emptyText;

  @override
  State<AdfView> createState() => _AdfViewState();
}

class _AdfViewState extends State<AdfView> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final c = context.colors;
    if (adfIsEmpty(widget.doc)) return Text(widget.emptyText, style: AppText.body.copyWith(color: c.textMuted));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(context, _content(widget.doc)));
  }

  List<Widget> _blocks(BuildContext context, List<Map<String, Object?>> nodes) {
    final out = <Widget>[];
    for (final (i, n) in nodes.indexed) {
      final w = _block(context, n);
      if (w == null) continue;
      if (i > 0 && out.isNotEmpty) out.add(const SizedBox(height: 8));
      out.add(w);
    }
    return out;
  }

  Widget? _block(BuildContext context, Map<String, Object?> n) {
    final c = context.colors;
    final base = AppText.body.copyWith(color: c.text, height: 1.5);
    switch (n['type']) {
      case 'paragraph':
        final spans = _inlines(context, _content(n), base);
        return spans.isEmpty ? const SizedBox(height: 4) : Text.rich(TextSpan(style: base, children: spans));
      case 'heading':
        final level = (_attrs(n)['level'] as num?)?.toInt() ?? 2;
        final style = (level <= 2 ? AppText.title : AppText.headline).copyWith(color: c.text);
        return Padding(padding: const EdgeInsets.only(top: 4), child: Text.rich(TextSpan(style: style, children: _inlines(context, _content(n), style))));
      case 'bulletList' || 'orderedList':
        final ordered = n['type'] == 'orderedList';
        final start = (_attrs(n)['order'] as num?)?.toInt() ?? 1;
        final items = _content(n);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, item) in items.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: ordered ? 24 : 18,
                  child: Text(ordered ? '${start + i}.' : '•', style: base.copyWith(color: c.textMuted)),
                ),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(context, _content(item)))),
              ]),
            ),
        ]);
      case 'codeBlock':
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              adfPlainText({'content': _content(n)}),
              style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: c.text, height: 1.45),
            ),
          ),
        );
      case 'blockquote':
        return Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: c.border, width: 3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(context, _content(n))),
        );
      case 'panel':
        final kind = '${_attrs(n)['panelType'] ?? 'info'}';
        final (bg, fg, icon) = switch (kind) {
          'warning' => (c.warningSoft, c.warning, Icons.warning_amber_rounded),
          'error' => (c.dangerSoft, c.danger, Icons.error_outline_rounded),
          'success' => (c.successSoft, c.success, Icons.check_circle_outline_rounded),
          'note' => (c.primarySoft, c.primary, Icons.sticky_note_2_outlined),
          _ => (c.primarySoft, c.primary, Icons.info_outline_rounded),
        };
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(context, _content(n)))),
          ]),
        );
      case 'rule':
        return Divider(color: c.border, height: 16);
      case 'mediaSingle' || 'mediaGroup' || 'media':
        return Container(
          height: 64,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.sm)),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.image_outlined, color: c.textMuted),
            const SizedBox(width: 8),
            Text('Ảnh / tệp trong mô tả', style: AppText.label.copyWith(color: c.textMuted)),
          ]),
        );
      case 'blockCard' || 'embedCard':
        final url = '${_attrs(n)['url'] ?? ''}';
        return Align(alignment: Alignment.centerLeft, child: _card(context, url));
      case 'table':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: c.border),
            children: [
              for (final row in _content(n))
                TableRow(children: [
                  for (final cell in _content(row))
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(adfPlainText({'content': _content(cell)}), style: AppText.label.copyWith(color: c.text, fontWeight: cell['type'] == 'tableHeader' ? FontWeight.w700 : null)),
                    ),
                ]),
            ],
          ),
        );
      default:
        final kids = _content(n);
        if (kids.isEmpty) return null;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(context, kids));
    }
  }

  List<InlineSpan> _inlines(BuildContext context, List<Map<String, Object?>> nodes, TextStyle base) {
    final c = context.colors;
    return [
      for (final n in nodes) ?_inline(context, n, base, c),
    ];
  }

  InlineSpan? _inline(BuildContext context, Map<String, Object?> n, TextStyle base, AppColors c) {
    switch (n['type']) {
      case 'text':
        var style = base;
        String? href;
        final marks = n['marks'] is List ? (n['marks'] as List).whereType<Map>() : const <Map>[];
        for (final m in marks) {
          switch (m['type']) {
            case 'strong':
              style = style.copyWith(fontWeight: FontWeight.w700);
            case 'em':
              style = style.copyWith(fontStyle: FontStyle.italic);
            case 'underline':
              style = style.copyWith(decoration: TextDecoration.underline);
            case 'strike':
              style = style.copyWith(decoration: TextDecoration.lineThrough);
            case 'code':
              style = style.copyWith(fontFamily: 'monospace', fontSize: (base.fontSize ?? 15) - 2, backgroundColor: c.surface2);
            case 'link':
              href = '${(m['attrs'] as Map?)?['href'] ?? ''}';
              style = style.copyWith(color: c.primary);
          }
        }
        final text = '${n['text'] ?? ''}';
        if (href == null) return TextSpan(text: text, style: style);
        final r = TapGestureRecognizer()..onTap = () => widget.onOpenLink?.call(href!);
        _recognizers.add(r);
        return TextSpan(text: text, style: style, recognizer: r);
      case 'hardBreak':
        return const TextSpan(text: '\n');
      case 'mention':
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(10)),
            child: Text('${_attrs(n)['text'] ?? '@'}', style: base.copyWith(color: c.primary, fontWeight: FontWeight.w600, height: 1.3)),
          ),
        );
      case 'emoji':
        return TextSpan(text: '${_attrs(n)['text'] ?? _attrs(n)['shortName'] ?? ''}');
      case 'inlineCard':
        return WidgetSpan(alignment: PlaceholderAlignment.middle, child: _card(context, '${_attrs(n)['url'] ?? ''}'));
      case 'status':
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(4)),
            child: Text('${_attrs(n)['text'] ?? ''}'.toUpperCase(), style: AppText.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w700)),
          ),
        );
      case 'date':
        final ts = int.tryParse('${_attrs(n)['timestamp'] ?? ''}');
        if (ts == null) return null;
        final d = DateTime.fromMillisecondsSinceEpoch(ts);
        return TextSpan(text: '${d.day}/${d.month}/${d.year}', style: base.copyWith(fontWeight: FontWeight.w600));
      default:
        final text = adfPlainText({'content': [n]});
        return text.isEmpty ? null : TextSpan(text: text);
    }
  }

  /// Smart link chip (like Jira's inline card).
  Widget _card(BuildContext context, String url) {
    final c = context.colors;
    final title = smartLinkTitle(url);
    final icon = title == 'Swagger UI'
        ? Icons.api_rounded
        : url.contains('/wiki/') || url.contains('/pages/')
            ? Icons.article_outlined
            : Icons.link_rounded;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6), side: BorderSide(color: c.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => widget.onOpenLink?.call(url),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: c.primary),
              const SizedBox(width: 4),
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: c.primary))),
            ]),
          ),
        ),
      ),
    );
  }
}

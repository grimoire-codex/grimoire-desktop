import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// A search snippet: the server HTML-escapes the page text and wraps each
/// match in `<mark>`. This turns that into plain text spans, highlighting the
/// marked parts; no other markup is ever interpreted.
class SnippetText extends StatelessWidget {
  const SnippetText(this.snippet, {super.key, this.style, this.maxLines = 3});

  final String snippet;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final highlight = const TextStyle(
      backgroundColor: GrimoireColors.mark,
      color: GrimoireColors.accentBright,
    );
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final part in parseSnippet(snippet))
            TextSpan(text: part.text, style: part.marked ? highlight : null),
        ],
      ),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

typedef SnippetPart = ({String text, bool marked});

List<SnippetPart> parseSnippet(String html) {
  final parts = <SnippetPart>[];
  final pattern = RegExp('<mark>(.*?)</mark>', dotAll: true);
  var at = 0;
  for (final m in pattern.allMatches(html)) {
    if (m.start > at) parts.add((text: _unescape(html.substring(at, m.start)), marked: false));
    parts.add((text: _unescape(m.group(1)!), marked: true));
    at = m.end;
  }
  if (at < html.length) parts.add((text: _unescape(html.substring(at)), marked: false));
  return [
    for (final p in parts)
      if (p.text.isNotEmpty) (text: p.text.replaceAll(RegExp(r'\s+'), ' '), marked: p.marked),
  ];
}

/// Undoes Python's `html.escape` (and the numeric forms), `&amp;` last.
String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#x27;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

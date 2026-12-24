import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:markdown/markdown.dart' as md;

import '../app/theme.dart';
import 'open_url.dart';

// The sign-in page's message. The server keeps it as a little HTML - bold,
// italic, struck, underlined, links, paragraphs, line breaks and lists - and
// cleans whatever it is sent down to those. Here it is read into a tree,
// drawn as text, and turned into Markdown for editing and back.

/// Tags the message may hold, as the server's `_login_message.py` allows.
const _allowed = {
  'b',
  'strong',
  'i',
  'em',
  's',
  'strike',
  'del',
  'u',
  'p',
  'br',
  'ul',
  'ol',
  'li',
  'a',
};

/// Dropped with everything inside them, not just unwrapped.
const _dangerous = {
  'script',
  'style',
  'iframe',
  'object',
  'embed',
  'svg',
  'math',
  'template',
  'noscript',
};

const _blocks = {'p', 'ul', 'ol', 'li'};

final _safeHref = RegExp(r'^(https?:|mailto:|/|#)', caseSensitive: false);

/// One piece of a message: a run of text, or an allowed tag holding more.
class MessageNode {
  MessageNode.text(this.text) : tag = null, href = null, title = null, children = const [];
  MessageNode.element(this.tag, {this.href, this.title}) : text = '', children = [];

  /// Null for a run of text.
  final String? tag;
  final String text;

  /// A link's address, kept only when it is a web, mail or relative one.
  final String? href;
  final String? title;
  final List<MessageNode> children;

  bool get isText => tag == null;
}

final _token = RegExp(
  r'<!--[\s\S]*?(?:-->|$)|<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:[^>"\x27]|"[^"]*"|\x27[^\x27]*\x27)*)>|[^<]+|<',
);
final _attr = RegExp(
  r'([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*(?:"([^"]*)"|\x27([^\x27]*)\x27|([^\s"\x27>]+)))?',
);

/// [html] as the server would keep it: only the allowed tags, every other one
/// unwrapped to its text, script-like ones dropped whole.
List<MessageNode> parseMessage(String html) {
  final root = MessageNode.element('root');
  final stack = [root];
  String? skipping;
  var skipDepth = 0;
  for (final m in _token.allMatches(html)) {
    final whole = m.group(0)!;
    if (whole.startsWith('<!--')) continue;
    final name = m.group(2)?.toLowerCase();
    if (name == null) {
      if (skipping == null) _addText(stack.last, _decode(whole));
      continue;
    }
    final closing = m.group(1) == '/';
    final selfClosing = (m.group(3) ?? '').trimRight().endsWith('/');
    if (skipping != null) {
      if (name == skipping) skipDepth += closing ? -1 : (selfClosing ? 0 : 1);
      if (skipDepth == 0) skipping = null;
      continue;
    }
    if (_dangerous.contains(name)) {
      if (!closing && !selfClosing) {
        skipping = name;
        skipDepth = 1;
      }
      continue;
    }
    if (!_allowed.contains(name)) continue;
    if (closing) {
      final at = stack.lastIndexWhere((n) => n.tag == name);
      if (at > 0) stack.removeRange(at, stack.length);
      continue;
    }
    if (name == 'br') {
      stack.last.children.add(MessageNode.element('br'));
      continue;
    }
    String? href;
    String? title;
    if (name == 'a') {
      for (final a in _attr.allMatches(m.group(3) ?? '')) {
        final value = _decode(a.group(2) ?? a.group(3) ?? a.group(4) ?? '');
        switch (a.group(1)!.toLowerCase()) {
          case 'href' when _safeHref.hasMatch(value.trim()):
            href = value.trim();
          case 'title':
            title = value;
        }
      }
    }
    final node = MessageNode.element(name, href: href, title: title);
    stack.last.children.add(node);
    if (!selfClosing) stack.add(node);
  }
  return root.children;
}

void _addText(MessageNode parent, String text) {
  if (text.isEmpty) return;
  final last = parent.children.lastOrNull;
  if (last != null && last.isText) {
    parent.children[parent.children.length - 1] = MessageNode.text(last.text + text);
  } else {
    parent.children.add(MessageNode.text(text));
  }
}

const _named = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '};

String _decode(String s) =>
    s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);'), (m) {
      final e = m.group(1)!;
      final code = e.startsWith('#x')
          ? int.tryParse(e.substring(2), radix: 16)
          : e.startsWith('#')
          ? int.tryParse(e.substring(1))
          : null;
      if (code != null && code > 0 && code <= 0x10FFFF) return String.fromCharCode(code);
      return _named[e.toLowerCase()] ?? m.group(0)!;
    });

String _escape(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// [nodes] written back out as HTML.
String messageHtml(List<MessageNode> nodes) {
  final out = StringBuffer();
  void write(MessageNode n) {
    if (n.isText) {
      out.write(_escape(n.text));
      return;
    }
    if (n.tag == 'br') {
      out.write('<br>');
      return;
    }
    out.write('<${n.tag}');
    if (n.href != null) out.write(' href="${_escape(n.href!).replaceAll('"', '&quot;')}"');
    if (n.title != null) out.write(' title="${_escape(n.title!).replaceAll('"', '&quot;')}"');
    out.write('>');
    n.children.forEach(write);
    out.write('</${n.tag}>');
  }

  nodes.forEach(write);
  return out.toString();
}

/// Whether [html] has anything to show.
bool messageHasText(String html) {
  bool any(List<MessageNode> nodes) =>
      nodes.any((n) => n.isText ? n.text.trim().isNotEmpty : any(n.children));
  return any(parseMessage(html));
}

// ------------------------------------------------------------ Markdown

final _lineStart = RegExp(r'^(\s*)([#>+\-]|\d+[.)])');

String _mdEscape(String text) {
  final escaped = text.replaceAllMapped(RegExp(r'[\\*_~\[\]`<>&]'), (m) => '\\${m.group(0)}');
  return escaped
      .split('\n')
      .map(
        (line) => line.replaceFirstMapped(_lineStart, (m) {
          final marker = m.group(2)!;
          // "1." is escaped at its dot: a backslash before a digit is no escape.
          final escaped = RegExp(r'^\d').hasMatch(marker)
              ? '${marker.substring(0, marker.length - 1)}\\${marker[marker.length - 1]}'
              : '\\$marker';
          return '${m.group(1)}$escaped';
        }),
      )
      .join('\n');
}

/// The message as Markdown to edit: **bold**, *italic*, ~~struck~~,
/// [links](https://…), lists, a blank line between paragraphs and a plain
/// line break within one. Underlining has no Markdown, so it stays `<u>`.
String messageToMarkdown(String html) {
  // Each calls the other: a list item holds text, which may hold a list.
  late final String Function(MessageNode node) list;
  String inline(List<MessageNode> nodes) {
    final out = StringBuffer();
    for (final n in nodes) {
      if (n.isText) {
        // Line breaks in the HTML's own text are only layout.
        out.write(_mdEscape(n.text.replaceAll(RegExp(r'\s*\n\s*'), ' ')));
        continue;
      }
      final body = inline(n.children);
      out.write(switch (n.tag) {
        'br' => '\n',
        'b' || 'strong' => body.trim().isEmpty ? body : '**$body**',
        'i' || 'em' => body.trim().isEmpty ? body : '*$body*',
        's' || 'strike' || 'del' => body.trim().isEmpty ? body : '~~$body~~',
        'u' => '<u>$body</u>',
        'a' when n.href != null => '[$body](${n.href!.replaceAll(' ', '%20')})',
        'ul' || 'ol' => '\n${list(n)}',
        _ => body,
      });
    }
    return out.toString();
  }

  list = (MessageNode node) {
    final items = <String>[];
    var number = 1;
    for (final li in node.children) {
      if (li.isText && li.text.trim().isEmpty) continue;
      final marker = node.tag == 'ol' ? '${number++}. ' : '- ';
      final kids = li.tag == 'li' ? li.children : [li];
      final text = [
        for (final k in kids)
          if (k.tag == 'ul' || k.tag == 'ol')
            '\n${list(k)}'
          else if (k.tag == 'p')
            inline(k.children)
          else
            inline([k]),
      ].join().trim();
      items.add('$marker${text.replaceAll('\n', '\n${' ' * marker.length}')}');
    }
    return items.join('\n');
  };

  final blocks = <String>[];
  final loose = <MessageNode>[];
  void flush() {
    final text = inline(loose).trim();
    if (text.isNotEmpty) blocks.add(text);
    loose.clear();
  }

  for (final n in parseMessage(html)) {
    if (n.tag == 'p') {
      flush();
      final text = inline(n.children).trim();
      if (text.isNotEmpty) blocks.add(text);
    } else if (n.tag == 'ul' || n.tag == 'ol') {
      flush();
      blocks.add(list(n));
    } else {
      loose.add(n);
    }
  }
  flush();
  return blocks.join('\n\n');
}

/// Markdown [text] as the message's HTML, holding only what the server keeps.
String markdownToMessage(String text) {
  if (text.trim().isEmpty) return '';
  final html = md.markdownToHtml(
    text.replaceAll('\r\n', '\n'),
    extensionSet: md.ExtensionSet.none,
    inlineSyntaxes: [md.InlineHtmlSyntax(), md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
  );
  // A single line break within a paragraph is kept, as people expect when
  // they press Return; whitespace between blocks is only layout.
  List<MessageNode> tidy(List<MessageNode> nodes, {required bool inBlock}) {
    final out = <MessageNode>[];
    for (final n in nodes) {
      if (n.isText) {
        if (!inBlock) {
          // Words of an unwrapped block (a heading), without its line ends.
          final text = n.text.replaceAll(RegExp(r'^\s*\n|\n\s*$'), '');
          if (text.trim().isNotEmpty) out.add(MessageNode.text(text));
          continue;
        }
        final lines = n.text.split('\n');
        for (var i = 0; i < lines.length; i++) {
          if (i > 0) out.add(MessageNode.element('br'));
          if (lines[i].isNotEmpty) out.add(MessageNode.text(lines[i]));
        }
        continue;
      }
      final copy = MessageNode.element(n.tag, href: n.href, title: n.title);
      final inside = n.tag == 'ul' || n.tag == 'ol' ? false : inBlock || _blocks.contains(n.tag);
      copy.children.addAll(tidy(n.children, inBlock: inside));
      // A break at either end of a block is the Markdown's own line end.
      while (copy.children.lastOrNull?.tag == 'br') {
        copy.children.removeLast();
      }
      out.add(copy);
    }
    return out;
  }

  return messageHtml(tidy(parseMessage(html), inBlock: false));
}

// ------------------------------------------------------------ drawing

/// The message drawn as text: paragraphs, lists, and links that open in the
/// browser (an address on the server itself resolved against [base]).
class LoginMessageView extends StatefulWidget {
  const LoginMessageView({super.key, required this.html, this.base, this.style, this.onOpen});

  final String html;
  final Uri? base;
  final TextStyle? style;

  /// Opens a link; the system's browser when null.
  final OpenUrl? onOpen;

  @override
  State<LoginMessageView> createState() => _LoginMessageViewState();
}

class _LoginMessageViewState extends State<LoginMessageView> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _drop() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  Uri? _target(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null) return null;
    if (uri.hasScheme) return uri;
    return widget.base?.resolveUri(uri);
  }

  List<InlineSpan> _spans(List<MessageNode> nodes, TextStyle style, [TapGestureRecognizer? tap]) =>
      [
        for (final n in nodes)
          if (n.isText)
            TextSpan(
              text: n.text.replaceAll(RegExp(r'\s+'), ' '),
              style: style,
              recognizer: tap,
              mouseCursor: tap == null ? null : SystemMouseCursors.click,
            )
          else if (n.tag == 'br')
            const TextSpan(text: '\n')
          else
            ..._inner(n, style, tap),
      ];

  List<InlineSpan> _inner(MessageNode n, TextStyle style, TapGestureRecognizer? tap) {
    TextStyle decorate(TextDecoration d) => style.copyWith(
      decoration: TextDecoration.combine([if (style.decoration != null) style.decoration!, d]),
    );
    switch (n.tag) {
      case 'b' || 'strong':
        return _spans(n.children, style.copyWith(fontWeight: FontWeight.w700), tap);
      case 'i' || 'em':
        return _spans(n.children, style.copyWith(fontStyle: FontStyle.italic), tap);
      case 's' || 'strike' || 'del':
        return _spans(n.children, decorate(TextDecoration.lineThrough), tap);
      case 'u':
        return _spans(n.children, decorate(TextDecoration.underline), tap);
      case 'a' when n.href != null:
        final target = _target(n.href!);
        if (target == null) return _spans(n.children, style, tap);
        final link = TapGestureRecognizer()..onTap = () => (widget.onOpen ?? openUrl)(target);
        _taps.add(link);
        return _spans(
          n.children,
          decorate(TextDecoration.underline).copyWith(color: GrimoireColors.accent),
          link,
        );
      default:
        return _spans(n.children, style, tap);
    }
  }

  Widget _paragraph(List<MessageNode> nodes, TextStyle style) {
    final spans = _spans(nodes, style);
    // Trim the paragraph's outer spaces, which HTML would not show.
    return Text.rich(TextSpan(children: _trimmed(spans)));
  }

  List<InlineSpan> _trimmed(List<InlineSpan> spans) {
    final list = [...spans];
    if (list.firstOrNull case final TextSpan first when first.text != null) {
      list[0] = _copy(first, first.text!.trimLeft());
    }
    if (list.lastOrNull case final TextSpan last when last.text != null && last.text != '\n') {
      list[list.length - 1] = _copy(last, last.text!.trimRight());
    }
    return list;
  }

  TextSpan _copy(TextSpan s, String text) =>
      TextSpan(text: text, style: s.style, recognizer: s.recognizer, mouseCursor: s.mouseCursor);

  List<Widget> _blocks(List<MessageNode> nodes, TextStyle style) {
    final out = <Widget>[];
    final loose = <MessageNode>[];
    void flush() {
      if (loose.any((n) => !n.isText || n.text.trim().isNotEmpty)) {
        out.add(_paragraph([...loose], style));
      }
      loose.clear();
    }

    for (final n in nodes) {
      if (n.tag == 'p') {
        flush();
        if (n.children.isNotEmpty) out.add(_paragraph(n.children, style));
      } else if (n.tag == 'ul' || n.tag == 'ol') {
        flush();
        out.add(_list(n, style));
      } else if (n.tag == 'li') {
        flush();
        out.add(_item('•', n.children, style));
      } else {
        loose.add(n);
      }
    }
    flush();
    return out;
  }

  Widget _item(String marker, List<MessageNode> kids, TextStyle style) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(width: 22, child: Text(marker, style: style)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(kids, style)),
      ),
    ],
  );

  Widget _list(MessageNode list, TextStyle style) {
    var number = 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final li in list.children)
          if (!li.isText || li.text.trim().isNotEmpty)
            _item(
              list.tag == 'ol' ? '${number++}.' : '•',
              li.tag == 'li' ? li.children : [li],
              style,
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    _drop();
    final style =
        widget.style ?? Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final blocks = _blocks(parseMessage(widget.html), style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          blocks[i],
        ],
      ],
    );
  }
}

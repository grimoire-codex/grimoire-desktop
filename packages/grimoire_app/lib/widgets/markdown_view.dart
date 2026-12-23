import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart' show safeLink;
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';

/// The tint behind the GM's secrets.
const secretTint = Color(0x40C9A84C);

/// A link as [MarkdownView.linkBuilder] is handed it: where it points, its
/// text already styled, and a way to make it clickable that the view cleans
/// up after.
class MarkdownLink {
  MarkdownLink._(this.href, this.children, this.style, this._recognizers);

  final String href;
  final List<InlineSpan> children;
  final TextStyle style;
  final List<TapGestureRecognizer> _recognizers;

  /// A recognizer calling [onTap], disposed with the view.
  TapGestureRecognizer tap(VoidCallback onTap) {
    final r = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(r);
    return r;
  }
}

/// Draws a link a caller handles itself; null leaves it to the view.
typedef MarkdownLinkBuilder = InlineSpan? Function(MarkdownLink link);

/// Markdown drawn as native widgets, the way the web's `WikiMarkdown` reads it
/// (GitHub-flavoured: tables, strikethrough, autolinks). Raw HTML is shown as
/// text, never run, and only http(s) links open.
class MarkdownView extends StatefulWidget {
  const MarkdownView(
    this.source, {
    super.key,
    this.style,
    this.linkBuilder,
    this.secretMark,
    this.headingKey,
  });

  final String source;

  /// The body text style; headings and code are drawn relative to it.
  final TextStyle? style;

  /// Draws links the caller understands, such as a wiki's note links.
  final MarkdownLinkBuilder? linkBuilder;

  /// A character pair that marks text as the GM's secret, drawn tinted.
  final String? secretMark;

  /// A key for each heading, by its text, to scroll to it.
  final Key? Function(String heading)? headingKey;

  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  final _recognizers = <TapGestureRecognizer>[];
  List<md.Node>? _nodes;
  String? _parsed;

  List<md.Node> get _document {
    if (_parsed != widget.source) {
      _parsed = widget.source;
      _nodes = md.Document(
        extensionSet: md.ExtensionSet.gitHubFlavored,
        encodeHtml: false,
      ).parseLines(widget.source.replaceAll('\r\n', '\n').split('\n'));
    }
    return _nodes!;
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final base =
        widget.style ?? Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    return _Blocks(
      nodes: _document,
      builder: _Builder(
        base: base,
        recognizers: _recognizers,
        linkBuilder: widget.linkBuilder,
        headingKey: widget.headingKey,
        secretMark: widget.secretMark,
      ),
    );
  }
}

class _Builder {
  _Builder({
    required this.base,
    required this.recognizers,
    this.linkBuilder,
    this.headingKey,
    this.secretMark,
  });

  final TextStyle base;
  final List<TapGestureRecognizer> recognizers;
  final MarkdownLinkBuilder? linkBuilder;
  final Key? Function(String heading)? headingKey;

  /// Pairs of this character mark the GM's secrets in running text. They are
  /// read as the text is drawn, in order, so a secret may hold formatting.
  final String? secretMark;
  bool _inSecret = false;

  _Builder withBase(TextStyle style) => _Builder(
    base: style,
    recognizers: recognizers,
    linkBuilder: linkBuilder,
    headingKey: headingKey,
    secretMark: secretMark,
  );

  double get _size => base.fontSize ?? 14;

  TextStyle heading(int level) => base.copyWith(
    fontSize:
        _size *
        switch (level) {
          1 => 1.6,
          2 => 1.35,
          3 => 1.18,
          _ => 1.05,
        },
    fontWeight: FontWeight.w600,
    height: 1.25,
  );

  TextStyle get code => base.copyWith(
    fontFamily: 'Menlo',
    fontFamilyFallback: const ['Courier New', 'monospace'],
    fontSize: _size * 0.92,
    backgroundColor: GrimoireColors.input,
  );

  /// [nodes] as one run of text, styled by the elements they sit in. A run
  /// starts outside any secret.
  List<InlineSpan> inline(List<md.Node>? nodes, TextStyle style) {
    _inSecret = false;
    return _inline(nodes, style);
  }

  List<InlineSpan> _inline(List<md.Node>? nodes, TextStyle style) => [
    for (final node in nodes ?? const <md.Node>[]) ..._inlineNode(node, style),
  ];

  TextStyle _secretStyle(TextStyle style) =>
      _inSecret ? style.copyWith(backgroundColor: secretTint) : style;

  Iterable<InlineSpan> _text(String text, TextStyle style) sync* {
    final mark = secretMark;
    if (mark == null || !text.contains(mark)) {
      yield TextSpan(text: text, style: _secretStyle(style));
      return;
    }
    final parts = text.split(mark);
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        _inSecret = !_inSecret;
        // Screen readers hear where the secret starts and ends, as on the web.
        yield TextSpan(text: '', semanticsLabel: _inSecret ? 'GM secret: ' : ' end of GM secret');
      }
      if (parts[i].isNotEmpty) yield TextSpan(text: parts[i], style: _secretStyle(style));
    }
  }

  Iterable<InlineSpan> _inlineNode(md.Node node, TextStyle style) sync* {
    if (node is md.Text) {
      yield* _text(node.text, style);
      return;
    }
    if (node is! md.Element) return;
    switch (node.tag) {
      case 'em':
        yield* _inline(node.children, style.copyWith(fontStyle: FontStyle.italic));
      case 'strong':
        yield* _inline(node.children, style.copyWith(fontWeight: FontWeight.w700));
      case 'del':
        yield* _inline(node.children, style.copyWith(decoration: TextDecoration.lineThrough));
      case 'code':
        // Code is literal: a secret's marks inside it are its pipes again.
        final mark = secretMark;
        final text = mark == null ? node.textContent : node.textContent.replaceAll(mark, '||');
        yield TextSpan(text: text, style: code);
      case 'br':
        yield const TextSpan(text: '\n');
      case 'img':
        final alt = node.attributes['alt'] ?? '';
        if (alt.isNotEmpty) yield TextSpan(text: '[$alt]', style: style);
      case 'a':
        final linkStyle = style.copyWith(
          color: GrimoireColors.accent,
          decoration: TextDecoration.underline,
          decorationColor: GrimoireColors.accent.withValues(alpha: 0.5),
        );
        final custom = linkBuilder?.call(
          MarkdownLink._(
            node.attributes['href'] ?? '',
            _inline(node.children, linkStyle),
            linkStyle,
            recognizers,
          ),
        );
        if (custom != null) {
          yield custom;
          return;
        }
        final href = safeLink(node.attributes['href']);
        if (href == null) {
          yield* _inline(node.children, linkStyle.copyWith(decoration: TextDecoration.none));
          return;
        }
        final recognizer = TapGestureRecognizer()
          ..onTap = () => launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        recognizers.add(recognizer);
        yield TextSpan(
          children: _inline(node.children, linkStyle),
          recognizer: recognizer,
          mouseCursor: SystemMouseCursors.click,
        );
      default:
        yield* _inline(node.children, style);
    }
  }
}

class _Blocks extends StatelessWidget {
  const _Blocks({required this.nodes, required this.builder});

  final List<md.Node> nodes;
  final _Builder builder;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final node in nodes) {
      final block = _block(node);
      if (block == null) continue;
      if (children.isNotEmpty) children.add(SizedBox(height: builder._size * 0.6));
      children.add(block);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget? _block(md.Node node) {
    final b = builder;
    if (node is md.Text) {
      final text = node.text.trim();
      return text.isEmpty ? null : Text(text, style: b.base);
    }
    if (node is! md.Element) return null;
    switch (node.tag) {
      case 'p':
        return Text.rich(TextSpan(children: b.inline(node.children, b.base)));
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(node.tag.substring(1));
        return Padding(
          key: b.headingKey?.call(node.textContent),
          padding: EdgeInsets.only(top: level <= 2 ? 4 : 0),
          child: Text.rich(TextSpan(children: b.inline(node.children, b.heading(level)))),
        );
      case 'hr':
        return const Divider();
      case 'blockquote':
        return Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: GrimoireColors.border, width: 3)),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: GrimoireColors.textDim),
            child: _Blocks(
              nodes: node.children ?? const [],
              builder: b.withBase(b.base.copyWith(color: GrimoireColors.textDim)),
            ),
          ),
        );
      case 'pre':
        final language = _language(node);
        final code = Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: GrimoireColors.input,
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              node.textContent.replaceFirst(RegExp(r'\n$'), ''),
              style: b.code.copyWith(backgroundColor: Colors.transparent),
            ),
          ),
        );
        if (language != 'mermaid') return code;
        // Diagrams are drawn by Mermaid in the browser; here they show
        // their source, labelled, rather than nothing.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Diagram (shown as its Mermaid source)',
              style: b.base.copyWith(fontSize: b._size * 0.8, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 4),
            code,
          ],
        );
      case 'ul' || 'ol':
        return _list(node);
      case 'table':
        return _table(node);
      default:
        final children = node.children;
        if (children == null || children.isEmpty) return null;
        return Text.rich(TextSpan(children: b.inline(children, b.base)));
    }
  }

  /// A fenced block's language, from the `language-…` class the parser gives its code.
  String? _language(md.Element pre) {
    final code = pre.children?.firstOrNull;
    if (code is! md.Element) return null;
    final cls = code.attributes['class'] ?? '';
    return cls.startsWith('language-') ? cls.substring(9) : null;
  }

  Widget _list(md.Element list) {
    final b = builder;
    final ordered = list.tag == 'ol';
    final start = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = [
      for (final n in list.children ?? const <md.Node>[])
        if (n is md.Element && n.tag == 'li') n,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: b._size * 1.6,
                  child: Text(
                    _marker(items[i], ordered ? '${start + i}.' : '•'),
                    style: b.base.copyWith(color: GrimoireColors.textMuted),
                    textAlign: TextAlign.right,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: _item(items[i])),
              ],
            ),
          ),
      ],
    );
  }

  /// A task list item shows its box instead of a bullet.
  String _marker(md.Element item, String fallback) {
    final first = item.children?.firstOrNull;
    if (first is md.Element && first.tag == 'input') {
      return first.attributes['checked'] != null ? '☑' : '☐';
    }
    return fallback;
  }

  Widget _item(md.Element item) {
    final children = [
      for (final n in item.children ?? const <md.Node>[])
        if (!(n is md.Element && n.tag == 'input')) n,
    ];
    final blocky = children.any(
      (n) =>
          n is md.Element && const {'p', 'ul', 'ol', 'pre', 'blockquote', 'table'}.contains(n.tag),
    );
    if (!blocky) {
      return Text.rich(TextSpan(children: builder.inline(children, builder.base)));
    }
    return _Blocks(nodes: children, builder: builder);
  }

  Widget _table(md.Element table) {
    final b = builder;
    final rows = <md.Element>[];
    void collect(List<md.Node>? nodes) {
      for (final n in nodes ?? const <md.Node>[]) {
        if (n is! md.Element) continue;
        if (n.tag == 'tr') {
          rows.add(n);
        } else {
          collect(n.children);
        }
      }
    }

    collect(table.children);
    if (rows.isEmpty) return const SizedBox.shrink();
    List<md.Element> cells(md.Element row) => [
      for (final n in row.children ?? const <md.Node>[])
        if (n is md.Element && (n.tag == 'td' || n.tag == 'th')) n,
    ];
    final width = rows.map((r) => cells(r).length).fold(0, (a, c) => c > a ? c : a);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: GrimoireColors.border),
        children: [
          for (final row in rows)
            TableRow(
              children: [
                for (var i = 0; i < width; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: i < cells(row).length
                        ? Text.rich(
                            TextSpan(
                              children: b.inline(
                                cells(row)[i].children,
                                cells(row)[i].tag == 'th'
                                    ? b.base.copyWith(fontWeight: FontWeight.w600)
                                    : b.base,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// [source]'s text without its markup, for a one-glance preview: one line per
/// paragraph, heading or list item.
String markdownToPlainText(String source) {
  final nodes = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  ).parseLines(source.replaceAll('\r\n', '\n').split('\n'));
  const blocks = {'p', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'tr'};
  final lines = <String>[];
  void walk(List<md.Node>? children) {
    for (final n in children ?? const <md.Node>[]) {
      if (n is md.Element && !blocks.contains(n.tag)) {
        walk(n.children);
      } else {
        // A list item holding a nested list keeps its own text on its line.
        final text = n is md.Element && n.tag == 'li'
            ? [
                for (final c in n.children ?? const <md.Node>[])
                  if (!(c is md.Element && (c.tag == 'ul' || c.tag == 'ol'))) c.textContent,
              ].join()
            : n.textContent;
        if (text.trim().isNotEmpty) lines.add(text.trim());
        if (n is md.Element && n.tag == 'li') {
          walk([
            for (final c in n.children ?? const <md.Node>[])
              if (c is md.Element && (c.tag == 'ul' || c.tag == 'ol')) c,
          ]);
        }
      }
    }
  }

  walk(nodes);
  return lines.join('\n');
}

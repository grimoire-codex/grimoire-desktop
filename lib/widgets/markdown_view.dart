import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart' show safeLink;
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';

/// Markdown drawn as native widgets, the way the web's `WikiMarkdown` reads it
/// (GitHub-flavoured: tables, strikethrough, autolinks). Raw HTML is shown as
/// text, never run, and only http(s) links open.
class MarkdownView extends StatefulWidget {
  const MarkdownView(this.source, {super.key, this.style});

  final String source;

  /// The body text style; headings and code are drawn relative to it.
  final TextStyle? style;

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
      builder: _Builder(base: base, recognizers: _recognizers),
    );
  }
}

class _Builder {
  _Builder({required this.base, required this.recognizers});

  final TextStyle base;
  final List<TapGestureRecognizer> recognizers;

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

  /// [nodes] as one run of text, styled by the elements they sit in.
  List<InlineSpan> inline(List<md.Node>? nodes, TextStyle style) => [
    for (final node in nodes ?? const <md.Node>[]) ..._inlineNode(node, style),
  ];

  Iterable<InlineSpan> _inlineNode(md.Node node, TextStyle style) sync* {
    if (node is md.Text) {
      yield TextSpan(text: node.text, style: style);
      return;
    }
    if (node is! md.Element) return;
    switch (node.tag) {
      case 'em':
        yield* inline(node.children, style.copyWith(fontStyle: FontStyle.italic));
      case 'strong':
        yield* inline(node.children, style.copyWith(fontWeight: FontWeight.w700));
      case 'del':
        yield* inline(node.children, style.copyWith(decoration: TextDecoration.lineThrough));
      case 'code':
        yield TextSpan(text: node.textContent, style: code);
      case 'br':
        yield const TextSpan(text: '\n');
      case 'img':
        final alt = node.attributes['alt'] ?? '';
        if (alt.isNotEmpty) yield TextSpan(text: '[$alt]', style: style);
      case 'a':
        final href = safeLink(node.attributes['href']);
        final linkStyle = style.copyWith(
          color: GrimoireColors.accent,
          decoration: TextDecoration.underline,
          decorationColor: GrimoireColors.accent.withValues(alpha: 0.5),
        );
        if (href == null) {
          yield* inline(node.children, linkStyle.copyWith(decoration: TextDecoration.none));
          return;
        }
        final recognizer = TapGestureRecognizer()
          ..onTap = () => launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        recognizers.add(recognizer);
        yield TextSpan(
          children: inline(node.children, linkStyle),
          recognizer: recognizer,
          mouseCursor: SystemMouseCursors.click,
        );
      default:
        yield* inline(node.children, style);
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
              builder: _Builder(
                base: b.base.copyWith(color: GrimoireColors.textDim),
                recognizers: b.recognizers,
              ),
            ),
          ),
        );
      case 'pre':
        return Container(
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

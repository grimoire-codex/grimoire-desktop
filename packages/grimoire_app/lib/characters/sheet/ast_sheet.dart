import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../sheet_controller.dart';
import 'binding.dart';
import 'directives.dart';
import 'field_controls.dart';
import 'flow.dart';
import 'sheet_scope.dart';

/// Draws a sheet from its parsed HTML template (`layout_ast`) by structure:
/// tabs, sections, which fields go where, repeats and conditions, in the
/// app's own look. The template's CSS is not used.
///
/// HTML's own default does the layout: block elements stack, so each
/// container becomes a full-width group whose children flow side by side; a
/// container that holds one control and its caption becomes a compact cell.
class AstSheet extends StatelessWidget {
  const AstSheet({super.key, required this.nodes});

  final List<Object?> nodes;

  @override
  Widget build(BuildContext context) => SheetFlow(renderNodes(context, nodes));
}

const _inlineTags = {'span', 'strong', 'b', 'em', 'i', 'u', 's', 'small', 'label', 'a'};
const _headings = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};

/// A heading that ends a box is that box's caption: printed sheets (and
/// their CSS) put it under the content, but drawn in order it would read as
/// the title of whatever comes next. It goes first instead.
List<Object?> _captionFirst(List<Object?> nodes) {
  bool blank(Object? n) => n is Json && n.containsKey('text') && '${n['text']}'.trim().isEmpty;
  final last = nodes.lastIndexWhere((n) => !blank(n));
  if (last <= 0) return nodes;
  final node = nodes[last];
  if (node is! Json || !_headings.contains(node['tag'])) return nodes;
  final before = nodes.take(last).where((n) => !blank(n));
  if (before.isEmpty || before.any((n) => n is Json && _headings.contains(n['tag']))) {
    return nodes; // a box with headings of its own reads in order
  }
  return [node, ...nodes.take(last), ...nodes.skip(last + 1)];
}

const _wideTags = {'g-section', 'g-tabs', 'g-repeat', 'table', 'ul', 'ol', 'details', 'hr'};

String _tag(Object? node) => node is Json ? '${node['tag'] ?? ''}' : '';

Json _attrs(Object? node) =>
    node is Json && node['attrs'] is Json ? node['attrs']! as Json : const {};

List<Object?> _children(Object? node) =>
    node is Json && node['children'] is List ? node['children']! as List : const [];

String? _attr(Object? node, String name) {
  final v = _attrs(node)[name];
  return v is String ? v : null;
}

/// The items [nodes] draw as.
///
/// Running text (raw text with inline markup in it) becomes one paragraph;
/// sibling elements that are only text - `<span class="tiny">Base</span>
/// <span class="tiny">Race</span>` - stay separate items, because a sheet uses
/// them as cells, not words.
List<FlowItem> renderNodes(BuildContext context, List<Object?> nodes) {
  nodes = _captionFirst(nodes);
  final scope = SheetScope.of(context);
  final items = <FlowItem>[];
  var spans = <InlineSpan>[];
  var hasText = false;

  void flushText() {
    if (spans.isEmpty) return;
    final runs = spans;
    final paragraph = hasText;
    spans = [];
    hasText = false;
    bool blank(InlineSpan s) =>
        s is TextSpan && (s.text ?? '').trim().isEmpty && s.children == null;
    if (runs.every(blank)) return;
    if (paragraph) {
      items.add(FlowItem(Text.rich(TextSpan(children: runs)), caption: true));
      return;
    }
    for (final span in runs) {
      if (blank(span)) continue;
      items.add(FlowItem(Text.rich(span), caption: span is TextSpan && !_hasWidget(span)));
    }
  }

  for (final node in nodes) {
    final inline = _inlineSpan(context, scope, node);
    if (inline != null) {
      if (node is Json && node.containsKey('text') && '${node['text']}'.trim().isNotEmpty) {
        hasText = true;
      }
      spans.add(inline);
      continue;
    }
    flushText();
    items.addAll(_render(context, scope, node));
  }
  flushText();
  return _pairCaptions(items);
}

bool _hasWidget(InlineSpan span) =>
    span is WidgetSpan || (span is TextSpan && (span.children ?? const []).any(_hasWidget));

/// A row of captions followed by as many controls - a printed sheet's
/// "Base Race ASI" over three boxes - becomes captioned cells.
List<FlowItem> _pairCaptions(List<FlowItem> items) {
  final out = <FlowItem>[];
  var i = 0;
  while (i < items.length) {
    var k = 0;
    while (i + k < items.length && items[i + k].caption) {
      k++;
    }
    final controls = k >= 2 && i + 2 * k <= items.length
        ? items.sublist(i + k, i + 2 * k)
        : const <FlowItem>[];
    if (k >= 2 && controls.length == k && controls.every((c) => c.isControl)) {
      for (var j = 0; j < k; j++) {
        final control = controls[j];
        out.add(
          FlowItem(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                items[i + j].widget,
                const SizedBox(height: 2),
                control.width != null
                    ? SizedBox(width: control.width, child: control.widget)
                    : control.widget,
              ],
            ),
            width: control.width,
          ),
        );
      }
      i += 2 * k;
    } else {
      out.add(items[i]);
      i++;
    }
  }
  return out;
}

/// [node] as inline text, or null when it isn't (only) text.
InlineSpan? _inlineSpan(BuildContext context, SheetScope scope, Object? node) {
  final theme = Theme.of(context).textTheme;
  if (node is Json && node.containsKey('text')) {
    final t = '${node['text']}'.replaceAll(RegExp(r'\s+'), ' ');
    return TextSpan(text: t);
  }
  final tag = _tag(node);
  if (!scope.holds(_attr(node, 'visible_if'))) return const TextSpan(text: '');
  if (tag == 'br') return const TextSpan(text: '\n');
  if (tag == 'g-label') {
    final name = _attr(node, 'name');
    final text = _attr(node, 'text') ?? (name == null ? '' : _labelFor(scope, name));
    return TextSpan(
      text: text,
      style: theme.labelMedium?.copyWith(color: GrimoireColors.textDim),
    );
  }
  if (tag == 'g-value') {
    final name = _attr(node, 'name');
    final formula = _attr(node, 'formula');
    final computed = (scope.controller.document?['computed'] as Json?) ?? const {};
    if (name != null && computed.containsKey(name)) {
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: ComputedValue(name: name, plain: true),
      );
    }
    final value = formula != null
        ? scope.value(formula)
        : name == null
        ? ''
        : (scope.row != null && scope.row!.row.containsKey(name)
              ? scope.row!.row[name]
              : scope.sheet.context[name]);
    final def = name == null ? null : scope.controller.fieldDef(name);
    return TextSpan(
      text: displayValue(value, def: def, entries: scope.controller.entries),
    );
  }
  if (_inlineTags.contains(tag)) {
    final kids = _children(node);
    final spans = <InlineSpan>[];
    for (final k in kids) {
      final s = _inlineSpan(context, scope, k);
      if (s == null) return null; // holds a control: not inline
      spans.add(s);
    }
    final style = switch (tag) {
      'strong' || 'b' => const TextStyle(fontWeight: FontWeight.w600),
      'em' || 'i' => const TextStyle(fontStyle: FontStyle.italic),
      'u' => const TextStyle(decoration: TextDecoration.underline),
      's' => const TextStyle(decoration: TextDecoration.lineThrough),
      'small' => theme.bodySmall?.copyWith(color: GrimoireColors.textMuted),
      _ => _isCaption(node) ? theme.labelSmall?.copyWith(color: GrimoireColors.textMuted) : null,
    };
    return TextSpan(style: style, children: spans);
  }
  return null;
}

/// A `<span class="tiny">`-style caption printed under a box.
bool _isCaption(Object? node) {
  final cls = _attr(node, 'class') ?? '';
  return RegExp(r'\b(tiny|caption|label|small|hint|sub)\b').hasMatch(cls);
}

String _labelFor(SheetScope scope, String name) {
  final def =
      scope.controller.fieldDef(name) ?? (scope.controller.document?['computed'] as Json?)?[name];
  return def is Json ? labelOf(def, name) : name;
}

List<FlowItem> _render(BuildContext context, SheetScope scope, Object? node) {
  if (!scope.holds(_attr(node, 'visible_if'))) return const [];
  final tag = _tag(node);
  final theme = Theme.of(context).textTheme;
  switch (tag) {
    case 'g-field':
      final name = _attr(node, 'name');
      if (name == null) return const [];
      final binding = bindField(scope, name, readOnly: _attrs(node).containsKey('readonly'));
      if (binding == null) return const [];
      if (binding.def['visible_if'] is String &&
          scope.row == null &&
          !scope.sheet.fieldVisible(name)) {
        return const [];
      }
      final compact = _attr(node, 'variant') == 'compact';
      final stepper = _attrs(node).containsKey('stepper') ? (_attr(node, 'stepper') ?? '') : null;
      final width = preferredWidth(binding.def, compact: compact, stepper: stepper != null);
      final control = FieldControl(
        key: ValueKey('${scope.row?.field}.${scope.row?.index}.$name'),
        binding: binding,
        label: _attr(node, 'label'),
        compact: compact,
        stepper: stepper,
        placeholder: _attr(node, 'placeholder'),
      );
      if (binding.type == 'checkbox') return [FlowItem(control)];
      return [width == null ? FlowItem.full(control) : FlowItem(control, width: width)];
    case 'g-computed':
      final name = _attr(node, 'name');
      if (name == null) return const [];
      return [FlowItem(ComputedValue(name: name, label: _attr(node, 'label')))];
    case 'g-if':
      if (!scope.holds(_attr(node, 'test'))) return const [];
      return renderNodes(context, _children(node));
    case 'g-order' || 'g-order-item' || 'figure' || 'main':
      return renderNodes(context, _children(node));
    case 'g-section':
      return [FlowItem.full(SheetSection(title: _attr(node, 'title'), children: _children(node)))];
    case 'g-tabs':
      return [
        FlowItem.full(AstTabs(tabs: _children(node).where((n) => _tag(n) == 'g-tab').toList())),
      ];
    case 'g-repeat':
      return [FlowItem.full(AstRepeat(node: node! as Json))];
    case 'g-option':
      return [FlowItem(OptionBox(attrs: _attrs(node)))];
    case 'g-tier':
      return [FlowItem(TierSelect(attrs: _attrs(node)), width: 160)];
    case 'g-pips':
      return [FlowItem(PipsRow(attrs: _attrs(node)))];
    case 'g-portrait':
      return [FlowItem(const SheetPortrait(), width: 240)];
    case 'g-action':
      final action = findAction(scope.controller.document, _attr(node, 'name'));
      final prompt = _attr(node, 'prompt');
      if (action == null && prompt == null) return const [];
      return [FlowItem(ActionButton(node: node! as Json, action: action))];
    case 'hr':
      return const [FlowItem.full(Divider())];
    case 'img' || 'g-style':
      return const [];
    case 'table':
      return [FlowItem.full(AstTable(node: node! as Json))];
    case 'ul' || 'ol':
      final items = _children(node).where((n) => _tag(n) == 'li').toList();
      return [
        FlowItem.full(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_children(items[i]).every((k) => _inlineSpan(context, scope, k) != null))
                      SizedBox(width: 20, child: Text(tag == 'ol' ? '${i + 1}.' : '•')),
                    Expanded(child: SheetFlow(renderNodes(context, _children(items[i])))),
                  ],
                ),
            ],
          ),
        ),
      ];
    case 'details':
      final summary = _children(node).where((n) => _tag(n) == 'summary').firstOrNull;
      final rest = _children(node).where((n) => _tag(n) != 'summary').toList();
      return [
        FlowItem.full(
          ExpansionTile(
            initiallyExpanded: _attrs(node).containsKey('open'),
            tilePadding: EdgeInsets.zero,
            title: summary == null
                ? const Text('Details')
                : SheetFlow(renderNodes(context, _children(summary))),
            children: [SheetFlow(renderNodes(context, rest))],
          ),
        ),
      ];
  }
  if (_headings.contains(tag)) {
    final level = int.parse(tag.substring(1));
    final style = switch (level) {
      1 => theme.headlineSmall,
      2 => theme.titleLarge,
      3 => theme.titleMedium,
      _ => theme.titleSmall,
    };
    final spans = [for (final k in _children(node)) _inlineSpan(context, scope, k)];
    if (spans.every((s) => s != null)) {
      return [
        FlowItem.line(
          Text.rich(
            TextSpan(children: spans.cast<InlineSpan>()),
            style: style?.copyWith(color: GrimoireColors.accent),
          ),
        ),
      ];
    }
  }
  // A container (div, section, header, p, fieldset...).
  final items = renderNodes(context, _children(node));
  if (items.isEmpty) return const [];
  if (_inlineTags.contains(tag)) {
    // An inline element holding a control (`<label><g-option/>Blinded</label>`) reads as one line.
    return [FlowItem(CompactBlock(items))];
  }
  if (_isCell(node, items)) {
    // One control and its caption: stacked, sized by the control.
    return [
      FlowItem(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final i in items)
              i.width != null ? SizedBox(width: i.width, child: i.widget) : i.widget,
          ],
        ),
      ),
    ];
  }
  if (tag == 'fieldset') {
    return [FlowItem.full(SheetSection(title: null, prebuilt: SheetFlow(items)))];
  }
  if (_isCompact(node, items)) return [FlowItem(CompactBlock(items))];
  return [FlowItem.full(SheetFlow(items))];
}

bool _wide(Object? n) => _wideTags.contains(_tag(n)) || _children(n).any(_wide);

/// A small container: one or two controls and their captions, kept together.
bool _isCell(Object? node, List<FlowItem> items) {
  if (items.length > 4 || items.any((i) => i.full || i.line)) return false;
  if (_children(node).any(_wide)) return false;
  return items.where((i) => i.isControl).length <= 2;
}

/// A small group with nothing wide in it - an ability score's heading, value
/// and boxes - sized by its contents, so several sit side by side.
bool _isCompact(Object? node, List<FlowItem> items) {
  if (items.length > 8 || items.any((i) => i.full)) return false;
  if (_children(node).any(_wide)) return false;
  return items.where((i) => i.isControl).length <= 6;
}

/// A titled card: `<g-section>`, a fieldset, a simple layout's section.
class SheetSection extends StatelessWidget {
  const SheetSection({super.key, this.title, this.children = const [], this.prebuilt});

  final String? title;
  final List<Object?> children;
  final Widget? prebuilt;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title!.isNotEmpty) ...[
            Text(title!, style: text.titleMedium?.copyWith(color: GrimoireColors.accent)),
            const SizedBox(height: 12),
          ],
          prebuilt ?? SheetFlow(renderNodes(context, children)),
        ],
      ),
    );
  }
}

/// `<g-tabs>`: pages, one drawn at a time.
class AstTabs extends StatefulWidget {
  const AstTabs({super.key, required this.tabs});

  final List<Object?> tabs;

  @override
  State<AstTabs> createState() => _AstTabsState();
}

class _AstTabsState extends State<AstTabs> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final visible = [
      for (final t in widget.tabs)
        if (scope.holds(_attr(t, 'visible_if'))) t,
    ];
    if (visible.isEmpty) return const SizedBox.shrink();
    final index = _index.clamp(0, visible.length - 1);
    String title(int i) {
      final from = _attr(visible[i], 'title_from');
      final named = from == null ? '' : toText(scope.value(from)).trim();
      final t = named.isNotEmpty ? named : (_attr(visible[i], 'title') ?? 'Page ${i + 1}');
      return t.length > 40 ? '${t.substring(0, 40)}…' : t;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 4,
          children: [
            for (var i = 0; i < visible.length; i++)
              ChoiceChip(
                label: Text(title(i)),
                selected: i == index,
                onSelected: (_) => setState(() => _index = i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SheetFlow(renderNodes(context, _children(visible[index]))),
      ],
    );
  }
}

/// `<g-repeat over where>`: its contents once per row of a list or entry of a content list.
class AstRepeat extends StatelessWidget {
  const AstRepeat({super.key, required this.node});

  final Json node;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final over = _attr(node, 'over');
    if (over == null) return const SizedBox.shrink();
    final c = scope.controller;
    final def = c.fieldDef(over);
    final isEntries = def?['type'] == 'content_list';
    final source = scope.sheet.context[over];
    final rows = <Json>[];
    if (isEntries) {
      final sheet = scope.sheet.scope;
      for (final item in source is List ? source : const []) {
        final row = entryRow(def, item, sheet, c.entries);
        if (row != null) rows.add(row);
      }
    } else {
      for (final r in source is List ? source : const []) {
        if (r is Json) rows.add(r);
      }
    }
    final where = _attr(node, 'where');
    final drawn = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final row = RowScope(field: over, index: i, row: rows[i], isEntryList: isEntries);
      final rowScope = scope.withRow(row, const SizedBox());
      if (where != null && !rowScope.holds(where)) continue;
      drawn.add(
        scope.withRow(
          row,
          Builder(builder: (context) => SheetFlow(renderNodes(context, _children(node)))),
        ),
      );
    }
    final editable = c.editable && !scope.readOnly && def?['type'] == 'list' && where == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in drawn.indexed) ...[if (i > 0) const Divider(height: 16), w],
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => c.addRow(over),
              icon: const Icon(Icons.add, size: 16),
              label: Text((def?['add_label'] as String?) ?? 'Add row'),
            ),
          ),
      ],
    );
  }
}

/// A `<table>`: rows of cells, a cell's `colspan` as its share of the row.
class AstTable extends StatelessWidget {
  const AstTable({super.key, required this.node});

  final Json node;

  @override
  Widget build(BuildContext context) {
    final rows = <Object?>[];
    void collect(Object? n) {
      for (final k in _children(n)) {
        final t = _tag(k);
        if (t == 'tr') {
          rows.add(k);
        } else if (t == 'thead' || t == 'tbody' || t == 'tfoot') {
          collect(k);
        }
      }
    }

    collect(node);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final cell in _children(row).where((c) => _tag(c) == 'td' || _tag(c) == 'th'))
                  Expanded(
                    flex: int.tryParse(_attr(cell, 'colspan') ?? '') ?? 1,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: DefaultTextStyle.merge(
                        style: _tag(cell) == 'th'
                            ? text.labelMedium?.copyWith(color: GrimoireColors.textDim)
                            : null,
                        child: SheetFlow(renderNodes(context, _children(cell)), spacing: 6),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A `<g-action>`: a button for one of the sheet's `actions` (a rest, a level
/// gained). Pressing it works out every step against the sheet as it stands
/// and saves the result like an edit by hand, after the action's `confirm`
/// question when it has one; the prompts the action names open after. With
/// `prompt` instead of `name`, the button opens that prompt alone, to make a
/// choice again.
class ActionButton extends StatelessWidget {
  const ActionButton({super.key, required this.node, required this.action});

  final Json node;
  final Json? action;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final name = action?['name'] as String?;
    final promptName = _attr(node, 'prompt');
    final prompt = action == null ? findPrompt(c.document, promptName) : null;
    final label =
        _attr(node, 'label') ??
        (action?['label'] as String?) ??
        (prompt?['label'] as String?) ??
        name ??
        'Action';
    final editable = (action != null || prompt != null) && c.editable && !scope.readOnly;
    return OutlinedButton(
      key: Key('action-${name ?? promptName}'),
      onPressed: !editable
          ? null
          : name != null
          ? () => _press(context, c, name)
          : () => c.openPrompt(PromptRequest(prompt: promptName!)),
      child: Text(label),
    );
  }

  Future<void> _press(BuildContext context, SheetController c, String name) async {
    final question = action?['confirm'];
    if (question is String && question.trim().isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text((action?['label'] as String?) ?? 'Go ahead'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    c.runAction(name);
  }
}

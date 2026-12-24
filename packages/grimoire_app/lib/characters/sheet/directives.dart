import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../portrait.dart';
import 'binding.dart';
import 'field_controls.dart';
import 'sheet_scope.dart';

/// `<g-option field value label>`: one checkbox for one option of a
/// multiselect. `label` names it for screen readers; the template draws any
/// visible text itself.
class OptionBox extends StatelessWidget {
  const OptionBox({super.key, required this.attrs});

  final Json attrs;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final field = attrs['field'] as String?;
    final value = attrs['value'];
    final binding = field == null ? null : bindField(scope, field);
    if (binding == null || binding.type != 'multiselect') return const SizedBox.shrink();
    final chosen = binding.value is List ? binding.value! as List : const [];
    final has = chosen.any((v) => valuesEqual(v, value));
    final label = (attrs['label'] as String?) ?? '$value';
    final onChanged = binding.onChanged;
    return Tooltip(
      message: label,
      child: Checkbox(
        semanticLabel: label,
        value: has,
        onChanged: onChanged == null
            ? null
            : (on) => onChanged(
                on == true
                    ? [...chosen, value]
                    : chosen.where((v) => !valuesEqual(v, value)).toList(),
              ),
      ),
    );
  }
}

/// `<g-tier value fields labels titles>`: which rung of a ladder of
/// multiselects holds [value]; choosing a rung adds it to every list up to
/// that rung and removes it above.
class TierSelect extends StatelessWidget {
  const TierSelect({super.key, required this.attrs});

  final Json attrs;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final value = attrs['value'];
    final ladder = '${attrs['fields'] ?? ''}'
        .split(RegExp(r'\s+'))
        .where((n) => c.fieldDef(n)?['type'] == 'multiselect')
        .toList();
    if (ladder.isEmpty || value == null) return const SizedBox.shrink();
    final lists = [
      for (final n in ladder)
        scope.sheet.context[n] is List ? scope.sheet.context[n]! as List : const <Object?>[],
    ];
    var level = 0;
    for (var i = 0; i < lists.length; i++) {
      if (lists[i].contains(value)) level = i + 1;
    }
    final labels = '${attrs['labels'] ?? ''}'.split('|');
    final titles = '${attrs['titles'] ?? ''}'.split('|');
    while (labels.length < ladder.length + 1) {
      labels.add('${labels.length}');
    }
    final editable = c.editable && !scope.readOnly;
    void choose(int rung) {
      for (var i = 0; i < ladder.length; i++) {
        final def = c.fieldDef(ladder[i])!;
        final has = lists[i].contains(value);
        final want = i < rung;
        if (has == want) continue;
        final updated = want ? [...lists[i], value] : lists[i].where((v) => v != value).toList();
        c.set(ladder[i], coerceValue(def, updated));
      }
    }

    return Tooltip(
      message: '${attrs['label'] ?? value}',
      child: DropdownButtonFormField<int>(
        initialValue: level,
        isExpanded: true,
        selectedItemBuilder: (_) => [for (final l in labels) Text(l)],
        items: [
          for (var i = 0; i <= ladder.length; i++)
            DropdownMenuItem(
              value: i,
              child: Text(i < titles.length && titles[i].isNotEmpty ? titles[i] : labels[i]),
            ),
        ],
        onChanged: editable ? (v) => choose(v ?? 0) : null,
      ),
    );
  }
}

/// `<g-pips count value label>`: tick boxes, the first [value] ticked. Ticking
/// one uses everything up to it; unticking the last ticked gives it back.
/// `label` names them for screen readers.
class PipsRow extends StatelessWidget {
  const PipsRow({super.key, required this.attrs});

  final Json attrs;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final countAttr = '${attrs['count'] ?? 0}';
    final count = (int.tryParse(countAttr) ?? toNumber(scope.value(countAttr)).toInt()).clamp(
      0,
      30,
    );
    final valueName = attrs['value'] as String?;
    final binding = valueName == null ? null : bindField(scope, valueName);
    final used = toNumber(binding?.value).toInt().clamp(0, count);
    final label = (attrs['label'] as String?) ?? valueName ?? '';
    final onChanged = binding?.onChanged;
    if (count == 0) return const Text('—');
    return Wrap(
      spacing: 2,
      children: [
        for (var i = 0; i < count; i++)
          SizedBox(
            width: 28,
            height: 28,
            child: Checkbox(
              semanticLabel: '$label ${i + 1}',
              value: i < used,
              onChanged: onChanged == null ? null : (_) => onChanged(i < used ? i : i + 1),
            ),
          ),
      ],
    );
  }
}

/// `<g-portrait>`: the character's art, large.
class SheetPortrait extends StatelessWidget {
  const SheetPortrait({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SheetScope.of(context).controller;
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: CharacterPortrait(controller: c, large: true),
    );
  }
}

/// A sheet laid out by its JSON `layout`: titled sections of fields and
/// computed values, plus a "Derived" section when the layout names none.
class SimpleSheet extends StatelessWidget {
  const SimpleSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final doc = c.document ?? const {};
    final computed = (doc['computed'] as Json?) ?? const {};
    var sections = [
      for (final s in (doc['layout'] as List?) ?? const [])
        if (s is Json) s,
    ];
    if (sections.isEmpty) {
      sections = [
        {'title': doc['name'] ?? 'Character', 'fields': c.fields.keys.toList()},
      ];
    }
    final mentioned = <String>{};
    List<String> names(Json s) => [
      for (final f in [...?(s['fields'] as List?), ...?(s['rows'] as List?)])
        if (f is String) f else if (f is Map && f['field'] is String) f['field']! as String,
    ];
    for (final s in sections) {
      mentioned.addAll(names(s));
    }
    if (computed.isNotEmpty && !computed.keys.any(mentioned.contains)) {
      sections = [
        ...sections,
        {'title': 'Derived', 'fields': computed.keys.toList()},
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in sections)
          if (scope.holds(s['visible_if'] as String?))
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _SimpleSection(title: s['title'] as String?, names: names(s)),
            ),
      ],
    );
  }
}

class _SimpleSection extends StatelessWidget {
  const _SimpleSection({required this.title, required this.names});

  final String? title;
  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final computed = (c.document?['computed'] as Json?) ?? const {};
    final text = Theme.of(context).textTheme;
    final children = <Widget>[];
    for (final name in names) {
      if (computed.containsKey(name)) {
        children.add(ComputedValue(name: name));
        continue;
      }
      final binding = bindField(scope, name);
      if (binding == null || !scope.sheet.fieldVisible(name)) continue;
      final width = binding.type == 'checkbox' ? 200.0 : preferredWidth(binding.def);
      final control = FieldControl(binding: binding);
      children.add(
        width == null
            ? SizedBox(width: double.infinity, child: control)
            : SizedBox(width: width, child: control),
      );
    }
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
          if (title != null) ...[
            Text(title!, style: text.titleMedium?.copyWith(color: GrimoireColors.accent)),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: children,
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

// The controls a metadata editor is made of. Mirrors the web's TagPicker,
// LookupCombobox, LinkListEditor and AccessLevelPicker.

/// A heading over a group of fields.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
  );
}

/// Values as chips, added by typing (with [suggestions]) and taken away from
/// their chip. [check] says why a value can't be added, if it can't.
class ChipsInput extends StatefulWidget {
  const ChipsInput({
    super.key,
    required this.label,
    required this.values,
    required this.onChanged,
    this.suggestions = const [],
    this.check,
    this.hint = 'Add…',
  });

  final String label;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final List<String> suggestions;
  final String? Function(String)? check;
  final String hint;

  @override
  State<ChipsInput> createState() => _ChipsInputState();
}

class _ChipsInputState extends State<ChipsInput> {
  String? _problem;
  TextEditingController? _text;

  void _add(String typed) {
    final next = [...widget.values];
    String? problem;
    for (final raw in typed.split(',')) {
      final v = raw.trim();
      if (v.isEmpty) continue;
      problem = widget.check?.call(v);
      if (problem != null) break;
      if (!next.any((x) => x.toLowerCase() == v.toLowerCase())) next.add(v);
    }
    setState(() => _problem = problem);
    if (problem == null) _text?.clear();
    if (next.length != widget.values.length) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FieldLabel(widget.label),
      if (widget.values.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in widget.values)
                InputChip(
                  key: Key('${widget.label}-chip-$v'),
                  label: Text(v, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  deleteButtonTooltipMessage: 'Remove',
                  onDeleted: () => widget.onChanged([...widget.values.where((x) => x != v)]),
                ),
            ],
          ),
        ),
      Autocomplete<String>(
        optionsBuilder: (v) {
          final q = v.text.trim().toLowerCase();
          if (q.isEmpty) return const [];
          return [
            for (final s in widget.suggestions)
              if (s.toLowerCase().contains(q) &&
                  !widget.values.any((x) => x.toLowerCase() == s.toLowerCase()))
                s,
          ].take(12);
        },
        onSelected: _add,
        fieldViewBuilder: (context, controller, focus, submit) {
          _text = controller;
          return TextField(
            key: Key('${widget.label}-input'),
            controller: controller,
            focusNode: focus,
            decoration: InputDecoration(hintText: widget.hint, isDense: true, errorText: _problem),
            onSubmitted: (v) {
              _add(v);
              focus.requestFocus();
            },
          );
        },
      ),
    ],
  );
}

/// Text with suggestions from a list, any other value allowed too.
class SuggestField extends StatelessWidget {
  const SuggestField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.suggestions = const [],
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String> suggestions;

  @override
  Widget build(BuildContext context) => Autocomplete<String>(
    initialValue: TextEditingValue(text: value),
    optionsBuilder: (v) {
      final q = v.text.trim().toLowerCase();
      return [
        for (final s in suggestions)
          if (q.isEmpty || s.toLowerCase().contains(q)) s,
      ].take(12);
    },
    onSelected: onChanged,
    fieldViewBuilder: (context, controller, focus, submit) => TextField(
      key: Key('field-$label'),
      controller: controller,
      focusNode: focus,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: onChanged,
    ),
  );
}

/// A plain text field bound to a value.
class TextValueField extends StatefulWidget {
  const TextValueField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.lines = 1,
    this.digits = false,
    this.width,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final int lines;
  final bool digits;
  final double? width;

  @override
  State<TextValueField> createState() => _TextValueFieldState();
}

class _TextValueFieldState extends State<TextValueField> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(TextValueField old) {
    super.didUpdateWidget(old);
    // Set from outside (a fetched value): shown, unless being typed already.
    if (widget.value != _c.text && widget.value != old.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      key: Key('field-${widget.label}'),
      controller: _c,
      minLines: widget.lines > 1 ? 3 : 1,
      maxLines: widget.lines,
      keyboardType: widget.digits ? TextInputType.number : null,
      inputFormatters: widget.digits ? [FilteringTextInputFormatter.digitsOnly] : null,
      decoration: InputDecoration(labelText: widget.label, isDense: true),
      onChanged: widget.onChanged,
    );
    return widget.width == null ? field : SizedBox(width: widget.width, child: field);
  }
}

/// Links as rows of a label and an address, added to and taken from.
class LinksEditor extends StatelessWidget {
  const LinksEditor({
    super.key,
    required this.label,
    required this.links,
    required this.onChanged,
    this.nameLabel = 'Label',
  });

  final String label;
  final List<EditLink> links;
  final ValueChanged<List<EditLink>> onChanged;
  final String nameLabel;

  @override
  Widget build(BuildContext context) {
    final rows = links.isEmpty ? const <EditLink>[(label: '', url: '')] : links;
    void set(int i, EditLink l) =>
        onChanged([for (var j = 0; j < rows.length; j++) j == i ? l : rows[j]]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        for (var i = 0; i < rows.length; i++)
          Padding(
            key: Key('$label-row-$i'),
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 180,
                  child: _RowField(
                    key: Key('$label-name-$i'),
                    hint: nameLabel,
                    value: rows[i].label,
                    onChanged: (v) => set(i, (label: v, url: rows[i].url)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _RowField(
                    key: Key('$label-url-$i'),
                    hint: 'https://…',
                    value: rows[i].url,
                    onChanged: (v) => set(i, (label: rows[i].label, url: v)),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  iconSize: 16,
                  icon: const Icon(Icons.close),
                  onPressed: () => onChanged([
                    for (var j = 0; j < rows.length; j++)
                      if (j != i) rows[j],
                  ]),
                ),
              ],
            ),
          ),
        TextButton.icon(
          key: Key('$label-add'),
          onPressed: () => onChanged([...rows, (label: '', url: '')]),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add'),
        ),
      ],
    );
  }
}

class _RowField extends StatefulWidget {
  const _RowField({super.key, required this.hint, required this.value, required this.onChanged});

  final String hint;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_RowField> createState() => _RowFieldState();
}

class _RowFieldState extends State<_RowField> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    decoration: InputDecoration(hintText: widget.hint, isDense: true),
    onChanged: widget.onChanged,
  );
}

/// Who can see it: everyone, GMs and admins, or admins only, or (a book)
/// whatever its category, folder and system say. Admins only.
class AccessLevelField extends StatelessWidget {
  const AccessLevelField({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowInherit = false,
    this.effective,
  });

  /// Null is inherit (a book's).
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowInherit;

  /// What the level comes to, shown when it is inherited.
  final String? effective;

  @override
  Widget build(BuildContext context) {
    final items = <String?>[if (allowInherit) null, ...accessLevelNames.keys];
    return DropdownButtonFormField<String?>(
      key: const Key('field-access'),
      initialValue: items.contains(value) ? value : (allowInherit ? null : ''),
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Who can see it',
        isDense: true,
        helperText: value == null && effective != null
            ? 'Now: ${accessLevelNames[effective] ?? accessLevelNames['']!}'
            : null,
      ),
      items: [
        for (final v in items)
          DropdownMenuItem(
            value: v,
            child: Text(v == null ? 'As its category and system say' : accessLevelNames[v]!),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

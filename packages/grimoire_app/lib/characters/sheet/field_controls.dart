import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../sheet_controller.dart';
import 'binding.dart';
import 'entry_field.dart';
import 'image_field.dart';
import 'list_field.dart';
import 'sheet_scope.dart';

/// How wide a field wants to be in a flowing sheet; null means the full width.
double? preferredWidth(Json def, {bool compact = false, bool stepper = false}) =>
    switch (def['type'] ?? 'text') {
      'number' => compact ? 64 : (stepper ? 150 : 100),
      'checkbox' => null, // sized by its label
      'select' => 200,
      'multiselect' => 320,
      'textarea' || 'list' || 'content_list' => null,
      'content_ref' => 260,
      'image' => 200,
      _ => 220,
    };

/// A field's control, drawn for its type, with its label above unless hidden.
class FieldControl extends StatelessWidget {
  const FieldControl({
    super.key,
    required this.binding,
    this.label,
    this.compact = false,
    this.stepper,
    this.placeholder,
  });

  final Binding binding;

  /// '' hides the label; null uses the field's own.
  final String? label;
  final bool compact;

  /// `stepper` attribute: '' for −/+, 'reset' to add a reset button.
  final String? stepper;
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final b = binding;
    final text = Theme.of(context).textTheme;
    final shownLabel = label ?? b.label;
    final control = switch (b.type) {
      'number' => _NumberBox(binding: b, compact: compact, stepper: stepper),
      'checkbox' => _CheckBox(binding: b, label: shownLabel),
      'select' => _Select(binding: b),
      'multiselect' => _MultiSelect(binding: b),
      'textarea' => _TextBox(binding: b, multiline: true, placeholder: placeholder),
      'list' => ListFieldEditor(binding: b),
      'content_ref' || 'content_list' => EntryField(binding: b),
      'image' => ImageFieldBox(binding: b),
      _ => _TextBox(binding: b, placeholder: placeholder),
    };
    if (b.type == 'checkbox' || shownLabel.isEmpty) return _withReset(control);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  shownLabel,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium?.copyWith(color: GrimoireColors.textDim),
                ),
              ),
              if (b.derived)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Worked out by the sheet - type to set your own',
                    child: Icon(Icons.link, size: 12, color: GrimoireColors.textMuted),
                  ),
                ),
            ],
          ),
        ),
        _withReset(control),
      ],
    );
  }

  Widget _withReset(Widget control) {
    if (binding.onReset == null) return control;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: control),
        IconButton(
          tooltip: 'Back to the automatic value',
          visualDensity: VisualDensity.compact,
          iconSize: 16,
          onPressed: binding.onReset,
          icon: const Icon(Icons.undo),
        ),
      ],
    );
  }
}

/// A text box that keeps what the player is typing, and follows outside
/// changes (a reset, the server's answer) only while it isn't focused.
class _TextBox extends StatefulWidget {
  const _TextBox({
    required this.binding,
    this.multiline = false,
    this.placeholder,
    this.number = false,
    this.compact = false,
  });

  final Binding binding;
  final bool multiline;
  final bool number;
  final bool compact;
  final String? placeholder;

  @override
  State<_TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<_TextBox> {
  late final _controller = TextEditingController(text: _shown);
  final _focus = FocusNode();

  String get _shown => widget.binding.value == null ? '' : toText(widget.binding.value);

  @override
  void didUpdateWidget(_TextBox old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != _shown) _controller.text = _shown;
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _controller.text != _shown && mounted) {
        setState(() => _controller.text = _shown);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.binding;
    final rows = (b.def['rows'] as num?)?.toInt() ?? 4;
    return TextField(
      controller: _controller,
      focusNode: _focus,
      readOnly: b.onChanged == null,
      minLines: widget.multiline ? rows.clamp(2, 12) : 1,
      maxLines: widget.multiline ? 30 : 1,
      textAlign: widget.compact ? TextAlign.center : TextAlign.start,
      keyboardType: widget.number
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : (widget.multiline ? TextInputType.multiline : TextInputType.text),
      inputFormatters: widget.number
          ? [FilteringTextInputFormatter.allow(RegExp(r'[-+0-9.]'))]
          : null,
      style: TextStyle(
        color: b.derived ? GrimoireColors.textDim : null,
        fontStyle: b.derived ? FontStyle.italic : null,
      ),
      decoration: InputDecoration(
        hintText: widget.placeholder ?? (b.def['placeholder'] as String?),
        contentPadding: widget.compact
            ? const EdgeInsets.symmetric(horizontal: 4, vertical: 8)
            : null,
      ),
      onChanged: b.onChanged == null
          ? null
          : (v) => b.onChanged!(widget.number ? (v.trim().isEmpty ? null : v) : v),
    );
  }
}

class _NumberBox extends StatelessWidget {
  const _NumberBox({required this.binding, this.compact = false, this.stepper});

  final Binding binding;
  final bool compact;
  final String? stepper;

  @override
  Widget build(BuildContext context) {
    final box = _TextBox(binding: binding, number: true, compact: compact || stepper != null);
    if (stepper == null || binding.onChanged == null) return box;
    final value = toNumber(binding.value);
    final min = binding.def['min'] as num?;
    final max = binding.def['max'] as num?;
    void step(int delta) {
      var next = value + delta;
      if (min != null && next < min) next = min;
      if (max != null && next > max) next = max;
      binding.onChanged!(next);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          icon: Icons.remove,
          onPressed: min != null && value <= min ? null : () => step(-1),
        ),
        SizedBox(width: 56, child: box),
        _StepButton(icon: Icons.add, onPressed: max != null && value >= max ? null : () => step(1)),
        if (stepper == 'reset')
          _StepButton(
            icon: Icons.restart_alt,
            tooltip: 'Reset',
            onPressed: () => binding.onChanged!(binding.def['default'] ?? 0),
          ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onPressed, this.tooltip});

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    iconSize: 16,
    onPressed: onPressed,
    icon: Icon(icon),
  );
}

class _CheckBox extends StatelessWidget {
  const _CheckBox({required this.binding, required this.label});

  final Binding binding;
  final String label;

  @override
  Widget build(BuildContext context) {
    final checked = truthy(binding.value);
    return InkWell(
      onTap: binding.onChanged == null ? null : () => binding.onChanged!(!checked),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: checked,
            onChanged: binding.onChanged == null ? null : (v) => binding.onChanged!(v ?? false),
          ),
          if (label.isNotEmpty) Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

List<({Object? value, String label})> optionsOf(Json def) => [
  for (final o in (def['options'] as List?) ?? const [])
    o is Map ? (value: o['value'], label: '${o['label'] ?? o['value']}') : (value: o, label: '$o'),
];

class _Select extends StatelessWidget {
  const _Select({required this.binding});

  final Binding binding;

  @override
  Widget build(BuildContext context) {
    final options = optionsOf(binding.def);
    final current = options.any((o) => o.value == binding.value && o.value != '')
        ? binding.value
        : null;
    // A sheet can name the empty choice itself ("Class" for "the class's own").
    final empty = options.where((o) => o.value == '' || o.value == null).firstOrNull?.label;
    return DropdownButtonFormField<Object?>(
      // The field shows the value it was built with; a new value makes a new one.
      key: ValueKey(current),
      initialValue: current,
      isExpanded: true,
      decoration: const InputDecoration(),
      items: [
        DropdownMenuItem(value: null, child: Text(empty == null || empty.isEmpty ? '—' : empty)),
        for (final o in options)
          if (o.value != null && o.value != '')
            DropdownMenuItem(
              value: o.value,
              child: Text(o.label, overflow: TextOverflow.ellipsis),
            ),
      ],
      onChanged: binding.onChanged == null ? null : (v) => binding.onChanged!(v ?? ''),
    );
  }
}

class _MultiSelect extends StatelessWidget {
  const _MultiSelect({required this.binding});

  final Binding binding;

  @override
  Widget build(BuildContext context) {
    final chosen = binding.value is List ? binding.value! as List : const [];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in optionsOf(binding.def))
          FilterChip(
            label: Text(o.label),
            selected: chosen.contains(o.value),
            onSelected: binding.onChanged == null
                ? null
                : (on) => binding.onChanged!(
                    on ? [...chosen, o.value] : chosen.where((v) => v != o.value).toList(),
                  ),
          ),
      ],
    );
  }
}

/// A computed value, which the player can click to override.
class ComputedValue extends StatelessWidget {
  const ComputedValue({super.key, required this.name, this.label, this.plain = false});

  final String name;

  /// '' hides the label; null uses the computed value's own.
  final String? label;

  /// Just the value, no label or box (`<g-value>`).
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final def = (c.document?['computed'] as Json?)?[name];
    final shownLabel = label ?? (def is Json ? labelOf(def, name) : name);
    final value = scope.sheet.computed[name];
    final overridden = c.isOverridden(name);
    final text = Theme.of(context).textTheme;
    final canEdit = c.editable && !scope.readOnly;
    final valueText = Text(
      displayValue(value),
      style: (plain ? text.bodyMedium : text.titleMedium)?.copyWith(
        color: overridden ? GrimoireColors.accentBright : null,
      ),
    );
    final body = plain
        ? valueText
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: GrimoireColors.card,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: overridden ? GrimoireColors.accent : GrimoireColors.border),
            ),
            child: valueText,
          );
    final tappable = !canEdit
        ? body
        : Tooltip(
            message: overridden
                ? 'Your own value - click to change or reset'
                : 'Click to set your own value',
            child: InkWell(onTap: () => _override(context, c, value, overridden), child: body),
          );
    if (plain || shownLabel.isEmpty) return tappable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(shownLabel, style: text.labelMedium?.copyWith(color: GrimoireColors.textDim)),
        ),
        tappable,
      ],
    );
  }

  Future<void> _override(
    BuildContext context,
    SheetController c,
    Object? value,
    bool overridden,
  ) async {
    final field = TextEditingController(text: displayValue(value));
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set your own value'),
        content: TextField(
          controller: field,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          if (overridden)
            TextButton(
              onPressed: () => Navigator.pop(context, '\u0000reset'),
              child: const Text('Use the formula'),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    field.dispose();
    if (result == null) return;
    if (result == '\u0000reset') {
      c.clearOverride(name);
    } else {
      final t = result.trim();
      final asNumber = num.tryParse(t);
      c.setOverride(name, asNumber ?? t);
    }
  }
}

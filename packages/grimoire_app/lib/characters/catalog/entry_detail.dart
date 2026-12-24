import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../sheet/binding.dart';
import '../sheet/field_controls.dart';

/// The field types a freeform entry can be given here. A content type's lists
/// and nested picks belong to the catalog, not to a custom entry.
const _editableTypes = {'text', 'textarea', 'number', 'checkbox', 'select', 'multiselect'};

/// One entry's own properties, laid out by its content type's fields: read
/// only for a catalog entry, or editable for a freeform one ([onChanged]).
class EntryDetail extends StatelessWidget {
  const EntryDetail({
    super.key,
    required this.values,
    required this.typeDefinition,
    this.onChanged,
    this.hideEmpty = false,
  });

  final Json values;
  final Json typeDefinition;

  /// Set for a freeform entry: a field changed to a value.
  final void Function(String key, Object? value)? onChanged;

  /// Leave out fields the entry has no value for.
  final bool hideEmpty;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final declared = (typeDefinition['fields'] as Json?) ?? const {};
    final identity = (typeDefinition['identity_field'] as String?) ?? 'name';
    final editing = onChanged != null;
    final fields = <MapEntry<String, Json>>[
      for (final MapEntry(:key, :value) in declared.entries)
        if (value is Json &&
            // The name is the row's heading already, or edited beside it.
            key != identity &&
            (!editing || _editableTypes.contains(value['type'] ?? 'text')) &&
            (editing || !hideEmpty || !_isEmpty(values[key])))
          MapEntry(key, value),
    ];
    if (fields.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GrimoireColors.bgDeep,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Cells of about 180 px across the width; a text area takes a row.
          final across = (box.maxWidth / 190).floor().clamp(1, 6);
          final cell = (box.maxWidth - (across - 1) * 10) / across;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final MapEntry(:key, value: def) in fields)
                SizedBox(
                  width: def['type'] == 'textarea' ? box.maxWidth : cell,
                  child: editing
                      ? FieldControl(
                          key: ValueKey('detail-$key'),
                          binding: Binding(
                            name: key,
                            def: def,
                            value: values[key],
                            label: labelOf(def, key),
                            onChanged: (v) => onChanged!(key, coerceValue(def, v)),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              labelOf(def, key),
                              style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
                            ),
                            const SizedBox(height: 2),
                            SelectableText(
                              _isEmpty(values[key]) ? '—' : displayValue(values[key], def: def),
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                ),
            ],
          );
        },
      ),
    );
  }

  static bool _isEmpty(Object? v) => v == null || v == '' || (v is List && v.isEmpty);
}

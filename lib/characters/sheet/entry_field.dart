import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../sheet_controller.dart';
import 'binding.dart';
import 'field_controls.dart';
import 'sheet_scope.dart';

/// A `content_ref` (one entry) or `content_list` (many) field: the picked
/// catalog entries and freeform ones, with the character's per-entry notes.
///
/// Picking from the catalog comes with the content browser; until then the
/// player can see, annotate and remove what is there.
class EntryField extends StatelessWidget {
  const EntryField({super.key, required this.binding});

  final Binding binding;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final entries = c.detail?.entries;
    final isList = binding.type == 'content_list';
    final text = Theme.of(context).textTheme;
    final items = isList
        ? [
            if (binding.value is List)
              for (final v in binding.value! as List)
                if (v is Json) v,
          ]
        : [if (binding.value is Json) binding.value! as Json];
    final perFields = (binding.def['per_entry_fields'] as Json?) ?? const {};
    final columns = [
      for (final col in (binding.def['display_columns'] as List?) ?? const [])
        col is Map
            ? (key: '${col['key']}', label: '${col['label'] ?? col['key']}')
            : (key: '$col', label: '$col'),
    ];
    final editable = binding.onChanged != null;

    final picker = Tooltip(
      message: 'Picking from the catalog is coming to the app next',
      child: TextButton.icon(
        onPressed: null,
        icon: const Icon(Icons.add, size: 16),
        label: Text((binding.def['add_label'] as String?) ?? (isList ? 'Add' : 'Choose')),
      ),
    );

    if (!isList) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: GrimoireColors.input,
          border: Border.all(color: GrimoireColors.border),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                items.isEmpty ? '—' : entryName(items.first, entries),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (editable && items.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                onPressed: () => binding.onChanged!(null),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                (binding.def['empty_text'] as String?) ?? 'Nothing here yet.',
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
            ),
          for (var i = 0; i < items.length; i++)
            _EntryRow(
              field: binding.name,
              index: i,
              item: items[i],
              entry: _resolved(items[i], entries),
              columns: columns,
              perFields: perFields,
              editable: editable,
              controller: c,
            ),
          if (editable) Align(alignment: Alignment.centerLeft, child: picker),
        ],
      ),
    );
  }

  static Json _resolved(Json item, Json? entries) {
    final per = (item['_per'] as Json?) ?? const {};
    if (item['_inline'] == true) return {...item, ...per};
    final entry = entries?['${item['_ref']}'];
    return {if (entry is Json) ...entry, ...per};
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.field,
    required this.index,
    required this.item,
    required this.entry,
    required this.columns,
    required this.perFields,
    required this.editable,
    required this.controller,
  });

  final String field;
  final int index;
  final Json item;
  final Json entry;
  final List<({String key, String label})> columns;
  final Json perFields;
  final bool editable;
  final SheetController controller;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = entryName(item, controller.detail?.entries);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: name.isEmpty ? '(unnamed)' : name),
                  if (item['_inline'] == true)
                    TextSpan(
                      text: '  freeform',
                      style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
                    ),
                ],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          for (final col in columns)
            Expanded(
              child: Tooltip(
                message: col.label,
                child: Text(
                  displayValue(entry[col.key]),
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                ),
              ),
            ),
          for (final per in perFields.entries)
            if (per.value is Json)
              SizedBox(
                width: preferredWidth(per.value! as Json, compact: true) ?? 120,
                child: FieldControl(
                  key: ValueKey('$field.$index.${per.key}'),
                  label: (per.value! as Json)['type'] == 'checkbox'
                      ? labelOf(per.value! as Json, per.key)
                      : '',
                  compact: true,
                  binding: Binding(
                    name: per.key,
                    def: per.value! as Json,
                    value: entry[per.key],
                    label: labelOf(per.value! as Json, per.key),
                    onChanged: editable
                        ? (v) => controller.setPerEntry(
                            field,
                            index,
                            per.key,
                            coerceValue(per.value! as Json, v),
                          )
                        : null,
                  ),
                ),
              ),
          if (editable)
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () => controller.removeEntry(field, index),
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

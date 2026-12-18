import 'package:grimoire_client/grimoire_client.dart';

import '../sheet_controller.dart';
import 'sheet_scope.dart';

/// What a field control shows and where its edits go: a top-level field, a
/// cell of the row being repeated, or a per-entry note on a picked entry.
class Binding {
  const Binding({
    required this.name,
    required this.def,
    required this.value,
    required this.label,
    this.onChanged,
    this.onReset,
    this.derived = false,
  });

  final String name;
  final Json def;
  final Object? value;
  final String label;

  /// Null when the value can't be edited here.
  final void Function(Object? value)? onChanged;

  /// Set for a `default_from` field the player has typed over: back to automatic.
  final void Function()? onReset;

  /// The value is the sheet's own (`default_from`), not the player's.
  final bool derived;

  String get type => (def['type'] as String?) ?? 'text';
}

String labelOf(Json? def, String name) {
  final label = def?['label'];
  if (label is String && label.isNotEmpty) return label;
  return name.replaceAll('_', ' ');
}

/// Binds field [name] in [scope], or null when the sheet declares no such field.
Binding? bindField(SheetScope scope, String name, {bool readOnly = false}) {
  final c = scope.controller;
  final editable = !scope.readOnly && !readOnly && c.editable;
  final row = scope.row;
  if (row != null) {
    final listDef = c.fieldDef(row.field);
    if (row.isEntryList) {
      final per = (listDef?['per_entry_fields'] as Json?)?[name];
      if (per is Json) {
        return Binding(
          name: name,
          def: per,
          value: row.row[name],
          label: labelOf(per, name),
          onChanged: editable
              ? (v) => c.setPerEntry(row.field, row.index, name, coerceValue(per, v))
              : null,
        );
      }
      if (row.row.containsKey(name)) {
        // One of the picked entry's own properties: shown, not edited here.
        return Binding(name: name, def: const {'type': 'text'}, value: row.row[name], label: name);
      }
    } else {
      final columns = (listDef?['columns'] as List?)?.whereType<Json>() ?? const <Json>[];
      for (final column in columns) {
        if (column['key'] != name) continue;
        final cellEditable = editable && column['readonly'] != true;
        return Binding(
          name: name,
          def: column,
          value: row.row[name],
          label: labelOf(column, name),
          onChanged: cellEditable
              ? (v) => c.setCell(row.field, row.index, name, coerceValue(column, v))
              : null,
        );
      }
    }
  }
  final def = c.fieldDef(name);
  if (def == null) return null;
  final hasDerived = def['default_from'] is String && (def['default_from'] as String).isNotEmpty;
  return Binding(
    name: name,
    def: def,
    value: scope.sheet.context[name],
    label: labelOf(def, name),
    derived: hasDerived && !c.isSet(name),
    onChanged: editable ? (v) => c.set(name, coerceValue(def, v, _contentTypes(c))) : null,
    onReset: editable && hasDerived && c.isSet(name) ? () => c.reset(name) : null,
  );
}

Json? _contentTypes(SheetController c) => c.document?['content_types'] as Json?;

/// A value as a sheet shows it: numbers without `.0`, lists joined, references by name.
String displayValue(Object? value, {Json? def, Json? entries}) {
  if (value == null) return '';
  if (def != null && def['type'] == 'select') {
    for (final o in (def['options'] as List?) ?? const []) {
      if (o is Map && o['value'] == value) return '${o['label'] ?? value}';
    }
  }
  if (value is Map) return entryName(value.cast<String, Object?>(), entries);
  if (value is List) {
    return value
        .map((v) => v is Map ? entryName(v.cast<String, Object?>(), entries) : toText(v))
        .join(', ');
  }
  if (value is bool) return value ? '✓' : '—';
  return toText(value);
}

/// What a picked or freeform entry is called.
String entryName(Json item, Json? entries) {
  if (item['_inline'] == true) return '${item['name'] ?? ''}';
  final entry = entries?['${item['_ref']}'];
  if (entry is Map && entry['name'] != null) return '${entry['name']}';
  return '${item['_ref'] ?? ''}';
}

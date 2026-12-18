// A content_list's rows as the sheet reads them: a port of the web app's
// entryRows.ts.
//
// A row is the catalog entry with the character's per-entry values (`_per`)
// on top (a freeform entry as written, `_inline` included), its id as `_ref`,
// and then the list's `row_computed` values, worked out in order.

import 'evaluator.dart';
import 'sheet.dart' show Json;
import 'values.dart';

/// The catalog entry a stored row stands for: a freeform entry is its own, a
/// reference's is looked up in [entries]. Null when it is not to hand.
Json? entryOf(Object? item, Object? entries) {
  if (item is! Json) return null;
  if (truthy(item['_inline'])) return item;
  final entry = entries is Json ? entries['${item['_ref']}'] : null;
  return entry is Json ? entry : null;
}

/// One row of a content_list as `row` reads it, or null for anything that is
/// not a row. A reference whose entry is not to hand reads as its per-entry
/// values and id alone.
///
/// [entries] defaults to the context's own `_entries`.
Json? entryRow(Json? definition, Object? item, Json? context, [Object? entries]) {
  if (item is! Json) return null;
  final per = item['_per'] is Json ? item['_per']! as Json : const <String, Object?>{};
  Json row;
  if (truthy(item['_inline'])) {
    row = {...item, ...per};
  } else {
    row = {...?entryOf(item, entries ?? context?['_entries']), ...per};
    if (item['_ref'] != null) row['_ref'] = '${item['_ref']}';
  }
  return withRowComputed(definition, row, context);
}

/// A content_list's `row_computed` (name -> formula), worked out in the order
/// declared with the row as `row` beside the sheet, so a later value reads an
/// earlier one. A formula that can't be worked out gives null.
Json withRowComputed(Json? definition, Json row, Json? context) {
  final formulas = definition?['row_computed'];
  if (formulas is! Json) return row;
  final result = <String, Object?>{...row};
  final scope = <String, Object?>{...?context, 'row': result};
  for (final MapEntry(key: name, value: formula) in formulas.entries) {
    final source = formula is Json ? formula['formula'] : formula;
    result[name] = source is String ? evaluate(source, scope, fallback: null) : null;
  }
  return result;
}

/// Whether a per-entry field is drawn on a row, and whether it is read-only
/// there. A broken `visible_if` shows the field and a broken `disabled_if`
/// leaves it editable: losing access to your own data is the worse failure.
({bool shown, bool locked}) perEntryState(Json? field, Json? row, Json? context) {
  final visibleIf = field?['visible_if'];
  final disabledIf = field?['disabled_if'];
  if (_blank(visibleIf) && _blank(disabledIf)) return (shown: true, locked: false);
  final scope = <String, Object?>{...?context, 'row': row ?? const <String, Object?>{}};
  return (
    shown: _blank(visibleIf) || truthy(evaluate(visibleIf!, scope, fallback: true)),
    locked: !_blank(disabledIf) && truthy(evaluate(disabledIf!, scope, fallback: false)),
  );
}

/// A row being added to a content_list, with its per-entry fields started:
/// each one it does not set already takes its `default`, then its
/// `default_from`, worked out once with the added entry as `row` beside the
/// sheet. An empty or failed result leaves the `default`. For a per-entry
/// content_ref a text result is the id of the entry to pick.
///
/// [entry] is the catalog entry [item] stands for, when the caller has it (a
/// fresh pick is not among the sheet's entries yet). [context] is read only
/// when a `default_from` needs it.
Json startEntryRow(Json? definition, Json item, Json? entry, Json Function() context) {
  final fields = definition?['per_entry_fields'];
  if (fields is! Json) return item;
  final given = item['_per'] is Json ? item['_per']! as Json : const <String, Object?>{};
  final per = <String, Object?>{};
  final deriving = <MapEntry<String, Json>>[];
  for (final MapEntry(:key, :value) in fields.entries) {
    if (value is! Json || given.containsKey(key)) continue;
    if (value.containsKey('default')) per[key] = value['default'];
    if (!_blank(value['default_from'])) deriving.add(MapEntry(key, value));
  }
  if (deriving.isNotEmpty) {
    final sheet = context();
    final table = entry != null && !truthy(item['_inline'])
        ? {'${item['_ref']}': entry}
        : sheet['_entries'];
    final row =
        entryRow(
          definition,
          {
            ...item,
            '_per': {...per, ...given},
          },
          sheet,
          table,
        ) ??
        const <String, Object?>{};
    final scope = <String, Object?>{...sheet, 'row': row};
    for (final MapEntry(:key, value: field) in deriving) {
      final source = field['default_from'];
      if (source is! String) continue;
      final value = _startingValue(field, evaluate(source, scope, fallback: null));
      if (value != null) per[key] = value;
    }
  }
  if (per.isEmpty) return item;
  return {
    ...item,
    '_per': {...per, ...given},
  };
}

/// A worked-out starting value as its field stores it, or null to leave the
/// field to its `default`.
Object? _startingValue(Json field, Object? value) {
  if (value == null || value == '') return null;
  switch (field['type']) {
    case 'number':
      final n = value is num ? value : num.tryParse('$value'.trim());
      return n != null && n.isFinite ? n : null;
    case 'checkbox':
      return truthy(value);
    case 'content_ref':
      if (value is String) return value.trim().isEmpty ? null : {'_ref': value.trim()};
      if (value is! Json) return null;
      final ref = value['_ref'];
      if (ref is! String || ref.isEmpty) return null;
      final source = value['_source'];
      return source is String && source.isNotEmpty
          ? {'_ref': ref, '_source': source}
          : {'_ref': ref};
    default:
      return value is Map || value is List ? null : toText(value);
  }
}

/// A field's `entry_note` shown beside one catalog entry: the formula's text,
/// worked out with the candidate as `entry` beside the sheet. An empty or
/// failed result, or one that is not text or a number, shows nothing.
String entryNoteText(Object? note, Json entry, Json? context) {
  if (note is! String || note.trim().isEmpty) return '';
  const failed = Object();
  final value = evaluate(note, {...?context, 'entry': entry}, fallback: failed);
  if (value is num) return value.isFinite ? toText(value) : '';
  return value is String ? value.trim() : '';
}

/// A catalog entry as an `entry_note` (or an `on_pick` rule) reads it: its own
/// properties, its name, and its id and source as `_ref` and `_source`.
Json noteEntry({
  required String entryId,
  String? source,
  String? name,
  Map<String, Object?>? data,
}) => {...?data, 'name': name, '_ref': entryId, '_source': source};

bool _blank(Object? v) => v == null || (v is String && v.trim().isEmpty);

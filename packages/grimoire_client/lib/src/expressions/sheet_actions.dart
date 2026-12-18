// A sheet's `actions` and a field's `on_change`: a port of the web app's
// sheetActions.ts.
//
// An action is a named button that changes several values at once - a rest
// that clears every "used" counter, a level gained as a new row of a list. A
// field's `on_change` is the same list of steps, run after the player changes
// that field. Steps are data, checked by the server when the sheet is
// installed, and worked out here into one patch of the character's values.
//
// Every formula reads the sheet as it stood when the steps started: they do
// not see each other's writes, so their order only matters when two write the
// same value - the later wins - and steps on the same list apply in turn.

import 'entry_rows.dart';
import 'evaluator.dart';
import 'sheet.dart' show Json, maxRows;
import 'values.dart';

const _failed = Object();

Object? _work(Object? source, Json context) =>
    source is String ? evaluate(source, context, fallback: _failed) : _failed;

/// The action called [name] in the sheet's `actions`, or null.
Json? findAction(Json? document, String? name) {
  final actions = document?['actions'];
  if (name == null || name.isEmpty || actions is! List) return null;
  for (final action in actions) {
    if (action is Json && action['name'] == name) return action;
  }
  return null;
}

List<Json> _steps(Json? action) => [
  for (final step in (action?['steps'] as List?) ?? const [])
    if (step is Json) step,
];

/// The prompts the steps open once their writes are made, in order.
List<String> actionPrompts(Json? action) => [
  for (final step in _steps(action))
    if (step['prompt'] case final String prompt when prompt.isNotEmpty) prompt,
];

/// A field's `on_change` steps as an action, so one planner runs both.
Json? onChangeAction(Json? document, String field) {
  final def = (document?['fields'] as Json?)?[field];
  final steps = def is Json ? def['on_change'] : null;
  if (steps is! List || steps.isEmpty) return null;
  return {'name': field, 'label': field, 'steps': steps};
}

/// The patch one press of [action] makes: field name -> new value, lists
/// written whole. Fields no step changes are left out. A write whose formula
/// fails is skipped rather than wiping the value.
///
/// [context] is the sheet as formulas read it (fields and computed values);
/// [entries] the resolved catalog entries, when the context has none.
Json planAction(
  Json action, {
  required Json? document,
  required Json? data,
  required Json context,
  Json entries = const {},
}) {
  final fields = (document?['fields'] as Json?) ?? const {};
  final patch = <String, Object?>{};
  final table = context['_entries'] ?? entries;

  // The rows of a list as this press has left them so far.
  List<Object?> rowsOf(String name) {
    final current = patch.containsKey(name) ? patch[name] : data?[name];
    return current is List ? current : const [];
  }

  for (final step in _steps(action)) {
    final each = step['each'];
    if (each is String) {
      final definition = fields[each];
      if (definition is! Json || !const {'list', 'content_list'}.contains(definition['type'])) {
        continue;
      }
      final isEntries = definition['type'] == 'content_list';
      final cells = step['set'] is Json ? step['set']! as Json : const <String, Object?>{};
      // The rows as the sheet reads them: a list's `default_from` cells
      // worked out, a picked entry with its per-entry values on top. A row
      // this press appended has no worked-out copy yet: it is read as written.
      final derived = patch.containsKey(each) ? null : context[each];
      var changed = false;
      final current = rowsOf(each);
      final next = <Object?>[];
      for (var index = 0; index < current.length; index++) {
        final raw = current[index];
        if (raw is! Json) {
          next.add(raw);
          continue;
        }
        Json row;
        if (isEntries) {
          row = entryRow(definition, raw, context, table) ?? const {};
        } else {
          final worked = derived is List && index < derived.length ? derived[index] : null;
          row = worked is Json ? worked : raw;
        }
        final rowContext = {...context, 'row': row};
        final where = step['where'];
        if (where is String && where.isNotEmpty) {
          final test = _work(where, rowContext);
          if (identical(test, _failed) || !truthy(test)) {
            next.add(raw);
            continue;
          }
        }
        final written = <String, Object?>{};
        for (final MapEntry(:key, value: source) in cells.entries) {
          final value = _work(source, rowContext);
          if (!identical(value, _failed)) written[key] = value;
        }
        if (written.isEmpty) {
          next.add(raw);
          continue;
        }
        changed = true;
        next.add(
          isEntries
              ? {
                  ...raw,
                  '_per': {...?(raw['_per'] as Json?), ...written},
                }
              : {...raw, ...written},
        );
      }
      if (changed) patch[each] = next;
      continue;
    }

    final append = step['append'];
    if (append is String) {
      if ((fields[append] as Json?)?['type'] != 'list') continue;
      final rows = rowsOf(append);
      if (rows.length >= maxRows) continue;
      final row = <String, Object?>{};
      final values = step['values'] is Json ? step['values']! as Json : const <String, Object?>{};
      for (final MapEntry(:key, value: source) in values.entries) {
        final value = _work(source, context);
        if (!identical(value, _failed)) row[key] = value;
      }
      patch[append] = [...rows, row];
      continue;
    }

    final set = step['set'];
    if (set is String) {
      if (!fields.containsKey(set)) continue;
      final value = _work(step['to'], context);
      if (!identical(value, _failed)) patch[set] = value;
    }
  }
  return patch;
}

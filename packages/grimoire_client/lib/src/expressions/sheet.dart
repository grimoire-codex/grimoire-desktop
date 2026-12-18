/// A character evaluated against its sheet: the context its formulas read,
/// its computed values, its validators, and value coercion.
///
/// Mirrors Grimoire's `backend/services/characters/schema/evaluation.py`. The
/// server recomputes on every save and is authoritative; this runs the same
/// rules locally so the sheet updates as the player types.
library;

import 'evaluator.dart';
import 'parser.dart';
import 'values.dart';

typedef Json = Map<String, Object?>;

/// Passes [computeValues] runs before giving up on values that keep changing.
const maxComputePasses = 12;

/// Rows a list or content list holds at most.
const maxRows = 500;

/// Where a character's overrides of computed values live in its data.
const overridesKey = '_overrides';

final _imageValue = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*-[0-9a-f]{16}\.(?:png|jpg|webp|gif)$');

/// What a field reads as when the character has no value for it.
Object? emptyValueFor(String? type) => switch (type ?? 'text') {
  'text' || 'textarea' || 'select' || 'image' => '',
  'checkbox' => false,
  'multiselect' || 'list' => <Object?>[],
  _ => 0,
};

Json _fields(Json document) {
  final f = document['fields'];
  return f is Json ? f : const {};
}

Json _computed(Json document) {
  final c = document['computed'];
  return c is Json ? c : const {};
}

// ------------------------------------------------------------- coercion

/// [value] coerced to its field's type, as the server stores it.
Object? coerceValue(Json? definition, Object? value, [Json? contentTypes]) {
  final type = (definition?['type'] as String?) ?? 'text';
  switch (type) {
    case 'checkbox':
      if (value is String) {
        return const {'true', '1', 'yes', 'on'}.contains(value.trim().toLowerCase());
      }
      return truthyPython(value);
    case 'number':
      if (value == null || value == '') return null;
      final double? parsed = switch (value) {
        bool b => b ? 1 : 0,
        num n => n.toDouble(),
        String s => double.tryParse(s.trim()),
        _ => null,
      };
      if (parsed == null || !parsed.isFinite) return null;
      num number = parsed == parsed.truncateToDouble() && parsed.abs() < 9e15
          ? parsed.toInt()
          : parsed;
      final low = definition?['min'];
      final high = definition?['max'];
      if (low is num && low > number) number = low;
      if (high is num && high < number) number = high;
      return number;
    case 'select':
      return _optionValues(definition).any((o) => _sameOption(o, value)) ? value : '';
    case 'multiselect':
      if (value is! List) return <Object?>[];
      return [
        for (final option in _optionValues(definition))
          if (value.any((v) => _sameOption(option, v))) option,
      ];
    case 'list':
      return _coerceRows(definition, value);
    case 'content_ref':
      return _coerceRef(definition, value, contentTypes);
    case 'content_list':
      if (value is! List) return <Object?>[];
      return [for (final item in value.take(maxRows)) ?_coerceRef(definition, item, contentTypes)];
    case 'image':
      return value is String && _imageValue.hasMatch(value) ? value : '';
    default:
      return value == null ? '' : pythonStr(value);
  }
}

/// Python's `str()` of a JSON value, which is what the server stores for text.
String pythonStr(Object value) => switch (value) {
  true => 'True',
  false => 'False',
  double d when d == d.truncateToDouble() && d.isFinite => d.toStringAsFixed(1),
  _ => '$value',
};

/// Python truthiness.
bool truthyPython(Object? v) => switch (v) {
  null => false,
  bool b => b,
  num n => n != 0,
  String s => s.isNotEmpty,
  List<Object?> l => l.isNotEmpty,
  Map<Object?, Object?> m => m.isNotEmpty,
  _ => true,
};

List<Object?> _optionValues(Json? definition) {
  final options = definition?['options'];
  if (options is! List) return const [];
  return [for (final o in options) o is Map ? o['value'] : o];
}

/// Option matching as Python's set membership does it: `1 == 1.0`, `True == 1`,
/// and a list or object is never an option.
bool _sameOption(Object? option, Object? value) {
  if (option is List || option is Map || value is List || value is Map) return false;
  if (option is num || option is bool) {
    if (value is! num && value is! bool) return false;
    return toNumber(option) == toNumber(value);
  }
  return option == value;
}

List<Object?> _coerceRows(Json? definition, Object? value) {
  if (value is! List) return <Object?>[];
  final columns = definition?['columns'];
  final cols = columns is List ? columns.whereType<Json>().toList() : const <Json>[];
  return [
    for (final row in value.take(maxRows))
      if (row is Json)
        <String, Object?>{
          for (final column in cols)
            if (column['key'] case final String key when key.isNotEmpty)
              key: row.containsKey(key)
                  ? coerceValue(column, row[key])
                  : column.containsKey('default') && column['default_from'] == null
                  ? coerceValue(column, column['default'])
                  : coerceValue(column, null),
        },
  ];
}

Object? _coerceRef(Json? definition, Object? value, Json? contentTypes) {
  if (value is! Json) {
    if (value is String && value.trim().isNotEmpty) return {'_ref': value.trim()};
    return null;
  }
  if (truthyPython(value['_inline'])) {
    final inline = <String, Object?>{'_inline': true};
    final name = value['name'];
    inline['name'] = name == null ? '' : pythonStr(name);
    final typeDef = contentTypes?[definition?['content_type']];
    final props = typeDef is Json && typeDef['fields'] is Json
        ? typeDef['fields']! as Json
        : const <String, Object?>{};
    props.forEach((key, declared) {
      if (key != 'name' && value.containsKey(key) && declared is Json) {
        inline[key] = coerceValue(declared, value[key]);
      }
    });
    final per = _coercePerEntry(definition, value['_per']);
    if (per.isNotEmpty) inline['_per'] = per;
    return inline;
  }
  final id = value['_ref'];
  if (id is! String || id.trim().isEmpty) return null;
  final ref = <String, Object?>{'_ref': id.trim()};
  final source = value['_source'];
  if (source is String && source.trim().isNotEmpty) ref['_source'] = source.trim();
  final per = _coercePerEntry(definition, value['_per']);
  if (per.isNotEmpty) ref['_per'] = per;
  return ref;
}

Json _coercePerEntry(Json? definition, Object? value) {
  final declared = definition?['per_entry_fields'];
  if (value is! Json || declared is! Json || declared.isEmpty) return const {};
  return {
    for (final e in value.entries)
      if (declared[e.key] is Json) e.key: coerceValue(declared[e.key]! as Json, e.value),
  };
}

// ------------------------------------------------------------- evaluation

/// Evaluates sheets with one shared per-row budget, as the server does per
/// computation. Make one per render.
class SheetEvaluator {
  SheetEvaluator(this.document, this.data, {this.entries});

  final Json document;
  final Json data;

  /// Catalog entries the character's references point at, keyed by id.
  final Json? entries;

  late final Json context = _buildContext();
  late final Json computed = _computeValues();

  /// Formulas, conditions and validators read fields and computed values together.
  late final Json scope = {...context, ...computed};

  Json _buildContext() {
    final budget = EachBudget();
    final fields = _fields(document);
    final ctx = <String, Object?>{};
    final deferred = <String, Json>{};
    fields.forEach((name, def) {
      final definition = def is Json ? def : const <String, Object?>{};
      if (data.containsKey(name)) {
        ctx[name] = data[name];
      } else if (definition['default_from'] != null && definition['default_from'] != '') {
        deferred[name] = definition;
      } else if (definition.containsKey('default')) {
        ctx[name] = definition['default'];
      } else {
        ctx[name] = emptyValueFor(definition['type'] as String?);
      }
    });
    data.forEach((key, value) => ctx.putIfAbsent(key, () => value));
    if (entries != null && entries!.isNotEmpty) ctx['_entries'] = entries;

    deferred.forEach(
      (name, def) => ctx.putIfAbsent(name, () => emptyValueFor(def['type'] as String?)),
    );
    deferred.forEach((name, def) {
      var derived = evaluate(def['default_from']! as String, ctx, fallback: null, budget: budget);
      if (derived == null || derived == '') {
        derived = def.containsKey('default')
            ? def['default']
            : emptyValueFor(def['type'] as String?);
      }
      ctx[name] = coerceValue(def, derived);
    });

    fields.forEach((name, def) {
      final derivedColumns = _derivedColumns(def);
      final rows = ctx[name];
      if (derivedColumns.isNotEmpty && rows is List) {
        ctx[name] = _deriveRows(derivedColumns, rows, ctx, budget);
      }
    });
    return ctx;
  }

  static List<Json> _derivedColumns(Object? def) {
    if (def is! Json || def['type'] != 'list') return const [];
    final columns = def['columns'];
    return [
      if (columns is List)
        for (final c in columns)
          if (c is Json && c['default_from'] != null && c['default_from'] != '') c,
    ];
  }

  static List<Object?> _deriveRows(
    List<Json> columns,
    List<Object?> rows,
    Json ctx,
    EachBudget budget,
  ) {
    final asts = <String, Node?>{};
    for (final column in columns) {
      try {
        asts[column['key']! as String] = parseCached(column['default_from']! as String);
      } on ExpressionError {
        asts[column['key']! as String] = null;
      }
    }
    return [
      for (final row in rows)
        if (row is! Json)
          row
        else
          () {
            final scope = {...ctx, ...row};
            final filled = Map<String, Object?>.of(row);
            for (final column in columns) {
              final key = column['key']! as String;
              if (row[key] != null && row[key] != '') continue;
              final ast = asts[key];
              var value = ast == null ? null : evaluate(ast, scope, fallback: null, budget: budget);
              if (value == null || value == '') value = column['default'];
              filled[key] = coerceValue(column, value);
            }
            return filled;
          }(),
    ];
  }

  /// The player's overrides of computed values, limited to names that exist.
  Json get overrides {
    final stored = data[overridesKey];
    final computed = _computed(document);
    if (stored is! Json) return const {};
    return {
      for (final e in stored.entries)
        if (computed.containsKey(e.key)) e.key: e.value,
    };
  }

  Json _computeValues() {
    final computed = _computed(document);
    if (computed.isEmpty) return const {};
    final ctx = Map<String, Object?>.of(context);
    final over = overrides;
    final results = <String, Object?>{...over};
    ctx.addAll(over);
    final budget = EachBudget();
    for (var pass = 0; pass < maxComputePasses; pass++) {
      var changed = false;
      for (final e in computed.entries) {
        if (over.containsKey(e.key)) continue;
        final def = e.value;
        final formula = def is Json ? def['formula'] : def;
        if (formula is! String) continue;
        final refused = budget.refused;
        final value = evaluate(formula, ctx, budget: budget);
        if (budget.refused > refused && results.containsKey(e.key)) continue;
        if (!_sameValue(results[e.key], value)) {
          results[e.key] = value;
          ctx[e.key] = value;
          changed = true;
        }
      }
      if (!changed) break;
    }
    return results;
  }

  /// Python `==` between two JSON values (`True == 1`, `1 == 1.0`), for the
  /// "did anything change" check.
  static bool _sameValue(Object? a, Object? b) {
    if ((a is num || a is bool) && (b is num || b is bool)) return toNumber(a) == toNumber(b);
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameValue(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final k in a.keys) {
        if (!b.containsKey(k) || !_sameValue(a[k], b[k])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Whether [condition] (a `visible_if` or `g-if`) holds. One that can't be
  /// worked out shows the field: hiding part of a sheet over a broken
  /// expression is worse.
  bool holds(String? condition, [Json? extra]) {
    if (condition == null || condition.trim().isEmpty) return true;
    return truthy(
      evaluate(condition, extra == null ? scope : {...scope, ...extra}, fallback: true),
    );
  }

  /// Any formula against the sheet, for `g-value formula`, `entry_note` and the like.
  Object? value(String formula, [Json? extra]) =>
      evaluate(formula, extra == null ? scope : {...scope, ...extra}, fallback: '');

  /// Whether field [name] is shown, by its own `visible_if`.
  bool fieldVisible(String name) {
    final def = _fields(document)[name];
    return def is! Json || holds(def['visible_if'] as String?);
  }

  /// The validators whose rule is false, skipping those on hidden fields and
  /// those whose rule can't be worked out.
  List<FiredValidator> validators() {
    final list = document['validators'];
    if (list is! List) return const [];
    const unevaluated = Object();
    return [
      for (final v in list)
        if (v is Json && v['rule'] is String)
          if (v['field'] is! String || fieldVisible(v['field']! as String))
            if (evaluate(v['rule']! as String, scope, fallback: unevaluated) case final outcome
                when !identical(outcome, unevaluated) && !truthy(outcome))
              FiredValidator(
                rule: v['rule']! as String,
                message: (v['message'] as String?) ?? '',
                severity: v['severity'] == 'error' ? 'error' : 'warning',
                field: v['field'] as String?,
              ),
    ];
  }
}

class FiredValidator {
  const FiredValidator({
    required this.rule,
    required this.message,
    required this.severity,
    this.field,
  });

  final String rule;
  final String message;
  final String severity;
  final String? field;

  bool get isError => severity == 'error';
}

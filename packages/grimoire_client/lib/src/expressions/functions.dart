/// The closed table of functions a formula may call.
///
/// Mirrors Grimoire's `expressions/functions.py`. Arguments arrive evaluated;
/// a function that can't use them throws [ArgumentError], which reads as 0.
library;

import 'values.dart';

const _maxRoundDigits = 15;

/// A joined string is capped, so a formula can't build something enormous.
const maxConcatLength = 1000;

typedef Fn = Object? Function(List<Object?> args, Map<String, Object?>? entries);

Object? _arg(List<Object?> args, int i, [Object? fallback]) => i < args.length ? args[i] : fallback;

void _arity(List<Object?> args, int min, int max) {
  if (args.length < min || args.length > max) throw ArgumentError('arity');
}

int _floorOf(num n) {
  bounded(n);
  return n is int ? n : n.floor();
}

int _ceilOf(num n) {
  bounded(n);
  return n is int ? n : n.ceil();
}

/// Rounds half away from zero on the number's shortest decimal spelling, so
/// `round(1.005, 2)` is 1.01 as written - Python's `Decimal(repr(x))`.
num _round(num value, int places) {
  if (value is int && places >= 0) return value;
  final negative = value < 0;
  var (digits, exponent) = _decimal(value.abs());
  // value = digits * 10^exponent; keep `places` digits after the point.
  final cut = -places - exponent; // how many trailing digits to drop
  BigInt kept;
  if (cut <= 0) {
    kept = digits * BigInt.from(10).pow(-cut);
  } else {
    final divisor = BigInt.from(10).pow(cut);
    kept = digits ~/ divisor;
    if ((digits % divisor) * BigInt.two >= divisor) kept += BigInt.one;
  }
  // kept * 10^-places
  if (places <= 0) {
    final whole = kept * BigInt.from(10).pow(-places);
    final n = whole.toInt();
    return negative && n != 0 ? -n : n;
  }
  final text = kept.toString().padLeft(places + 1, '0');
  final result = double.parse(
    '${text.substring(0, text.length - places)}.${text.substring(text.length - places)}',
  );
  return negative && result != 0 ? -result : result + 0.0;
}

/// A non-negative number as (integer digits, power of ten).
(BigInt, int) _decimal(num value) {
  if (value is int) return (BigInt.from(value), 0);
  final text = value.toString(); // shortest round-trip digits
  final ePos = text.indexOf('e');
  final mantissa = ePos < 0 ? text : text.substring(0, ePos);
  var exponent = ePos < 0 ? 0 : int.parse(text.substring(ePos + 1));
  final dot = mantissa.indexOf('.');
  var digits = mantissa;
  if (dot >= 0) {
    digits = mantissa.substring(0, dot) + mantissa.substring(dot + 1);
    exponent -= mantissa.length - dot - 1;
  }
  return (BigInt.parse(digits), exponent);
}

List<Object?> _flatten(List<Object?> values) => [
  for (final v in values)
    if (v is List) ...v else v,
];

num _minMax(List<Object?> args, bool isMax) {
  final values = _flatten(args).map(toNumber).toList();
  if (values.isEmpty) return 0;
  return values.reduce((a, b) => isMax ? (b > a ? b : a) : (b < a ? b : a));
}

num _sum(List<Object?> args) {
  num total = 0;
  for (final v in args) {
    if (v is List) {
      for (final item in v) {
        total += toNumber(item);
      }
    } else {
      total += toNumber(v);
    }
  }
  return total;
}

List<Map<String, Object?>> rowsOf(Object? value) => [
  if (value is List)
    for (final row in value)
      if (row is Map<String, Object?>) row,
];

/// Every entry a reference or list of references points at, the character's
/// per-entry notes laid over the catalog's own values.
List<Map<String, Object?>> resolveRefs(
  Object? value,
  Map<String, Object?>? entries, {
  bool withRef = false,
}) {
  final items = value is List ? value : [value];
  final table = entries ?? const <String, Object?>{};
  final out = <Map<String, Object?>>[];
  for (final item in items) {
    if (item is! Map<String, Object?>) continue;
    final per = item['_per'];
    final perMap = per is Map<String, Object?> ? per : const <String, Object?>{};
    if (truthyFlag(item['_inline'])) {
      out.add({...item, ...perMap});
      continue;
    }
    final entry = table[toText(item['_ref'])];
    if (entry is Map<String, Object?>) {
      final row = {...entry, ...perMap};
      if (withRef) row['_ref'] = toText(item['_ref']);
      out.add(row);
    }
  }
  return out;
}

/// Python truthiness of a stored flag (`item.get("_inline")`).
bool truthyFlag(Object? v) =>
    v != null && v != false && v != 0 && v != '' && !(v is List && v.isEmpty);

bool _isReference(Object? row) =>
    row is Map && (row.containsKey('_ref') || truthyFlag(row['_inline']));

Object? _readProp(Map<String, Object?> row, Object? prop) {
  final key = toText(prop);
  final v = row.containsKey(key) ? row[key] : '';
  return v ?? '';
}

final Map<String, Fn> functions = {
  'floor': (a, _) {
    _arity(a, 1, 1);
    return _floorOf(toNumber(a[0]));
  },
  'ceil': (a, _) {
    _arity(a, 1, 1);
    return _ceilOf(toNumber(a[0]));
  },
  'round': (a, _) {
    _arity(a, 1, 2);
    final places = toNumber(_arg(a, 1, 0)).clamp(-_maxRoundDigits, _maxRoundDigits).toInt();
    final number = bounded(toNumber(a[0]))! as num;
    return _round(number, places);
  },
  'abs': (a, _) {
    _arity(a, 1, 1);
    return toNumber(a[0]).abs();
  },
  'min': (a, _) => _minMax(a, false),
  'max': (a, _) => _minMax(a, true),
  'sum': (a, _) => _sum(a),
  'len': (a, _) {
    _arity(a, 1, 1);
    final v = a[0];
    if (v is List) return v.length;
    if (v is Map) return v.length;
    if (v is String) return v.runes.length;
    return 0;
  },
  'if': (a, _) {
    _arity(a, 3, 3);
    return truthy(a[0]) ? a[1] : a[2];
  },
  'clamp': (a, _) {
    _arity(a, 3, 3);
    final low = toNumber(a[1]);
    final high = toNumber(a[2]);
    final v = toNumber(a[0]);
    final inner = high < v ? high : v;
    return low > inner ? low : inner;
  },
  'signed': (a, _) {
    _arity(a, 1, 1);
    final n = toNumber(a[0]);
    return n < 0 ? toText(n) : '+${toText(n)}';
  },
  'concat': (a, _) {
    final text = a.where((v) => v != null && v != false).map(toText).join();
    return text.length > maxConcatLength ? text.substring(0, maxConcatLength) : text;
  },
  'count_where': (a, _) {
    _arity(a, 2, 3);
    final key = toText(a[1]);
    final expected = _arg(a, 2, true);
    return rowsOf(a[0]).where((r) => valuesEqual(r[key], expected)).length;
  },
  'sum_where': (a, _) {
    _arity(a, 2, 4);
    final key = toText(a[1]);
    final where = _arg(a, 2);
    final filterKey = where == null ? null : toText(where);
    final expected = _arg(a, 3, true);
    num total = 0;
    for (final row in rowsOf(a[0])) {
      if (filterKey != null && !valuesEqual(row[filterKey], expected)) continue;
      total += toNumber(row[key]);
    }
    return total;
  },
  'any_where': (a, _) {
    _arity(a, 2, 3);
    final key = toText(a[1]);
    final expected = _arg(a, 2, true);
    return rowsOf(a[0]).any((r) => valuesEqual(r[key], expected));
  },
  'column': (a, _) {
    _arity(a, 2, 2);
    final key = toText(a[1]);
    return [for (final r in rowsOf(a[0])) r[key]];
  },
  'contains': (a, _) {
    _arity(a, 2, 2);
    final hay = a[0];
    if (hay is List) return hay.any((item) => valuesEqual(item, a[1]));
    if (hay is String) return hay.toLowerCase().contains(toText(a[1]).trim().toLowerCase());
    return false;
  },
  'ref': (a, entries) {
    _arity(a, 2, 2);
    final found = resolveRefs(a[0], entries);
    return found.isEmpty ? '' : _readProp(found.first, a[1]);
  },
  'sum_refs': (a, entries) {
    _arity(a, 2, 2);
    final key = toText(a[1]);
    return resolveRefs(a[0], entries).fold<num>(0, (t, e) => t + toNumber(e[key]));
  },
  'has_ref': (a, _) {
    _arity(a, 2, 2);
    final items = a[0] is List ? a[0]! as List : [a[0]];
    final wanted = toText(a[1]).trim().toLowerCase();
    return items.any((i) => i is Map && toText(i['_ref'] ?? '').trim().toLowerCase() == wanted);
  },
  'count_refs': (a, entries) {
    _arity(a, 1, 3);
    final prop = _arg(a, 1);
    if (prop == null) {
      final items = a[0] is List ? a[0]! as List : const [];
      return items.whereType<Map<String, Object?>>().length;
    }
    final key = toText(prop);
    final expected = _arg(a, 2, true);
    return resolveRefs(a[0], entries).where((e) => valuesEqual(e[key], expected)).length;
  },
  'sum_qty': (a, entries) {
    _arity(a, 2, 3);
    final key = toText(a[1]);
    final qtyKey = toText(_arg(a, 2, 'qty'));
    Object? rows = a[0] is List ? a[0] : const <Object?>[];
    if ((rows! as List).any(_isReference)) rows = resolveRefs(rows, entries);
    num total = 0;
    for (final row in rowsOf(rows)) {
      final count = row[qtyKey];
      final multiplier = count == null || toText(count).trim().isEmpty ? 1 : toNumber(count);
      total += toNumber(row[key]) * multiplier;
    }
    return total;
  },
  'at': (a, entries) {
    _arity(a, 2, 3);
    final list = a[0];
    if (list is! List) return '';
    final index = _floorOf(toNumber(a[1]));
    if (index < -list.length || index >= list.length) return '';
    var item = list[index < 0 ? list.length + index : index];
    if (a.length < 3 || a[2] == null) return item ?? '';
    if (item is! Map<String, Object?>) return '';
    if (_isReference(item)) {
      final found = resolveRefs(item, entries);
      if (found.isEmpty) return '';
      item = found.first;
    }
    return _readProp(item, a[2]);
  },
};

/// Functions that read resolved catalog entries.
const entryAware = {'ref', 'sum_refs', 'count_refs', 'sum_qty', 'at'};

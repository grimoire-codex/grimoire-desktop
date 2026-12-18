/// Walking a parsed formula against a character's values.
///
/// Mirrors Grimoire's `expressions/evaluator.py` and `each.py`. Division by
/// zero and unknown names read as 0; a formula that can't be worked out at all
/// gives the caller's fallback.
library;

import 'functions.dart';
import 'parser.dart';
import 'values.dart';

/// The name a per-row formula reads its row through.
const rowName = 'row';

/// Rows a single per-row form visits.
const maxEachRows = 1000;

/// Work the per-row forms may do in one sheet computation, shared by every
/// form in it. See `each.py` for why one budget spans the whole sheet.
const maxEachWork = 1000000;

/// The per-row budget in progress, and the rows of the forms open in it.
class EachBudget {
  int left = maxEachWork;
  int refused = 0;
  final rows = <Object?>[];

  void spend(int amount) {
    left -= amount;
    if (left < 0) {
      refused++;
      throw const ExpressionError('Per-row forms did too much work');
    }
  }
}

final _cache = <String, Node>{};
const _cacheLimit = 4000;

/// [source] parsed, from a cache: a sheet evaluates the same formulas on every edit.
Node parseCached(String source) {
  final hit = _cache[source];
  if (hit != null) return hit;
  final node = parse(source);
  if (_cache.length >= _cacheLimit) _cache.remove(_cache.keys.first);
  return _cache[source] = node;
}

/// Evaluates [source] (a formula, or an already parsed [Node]) against
/// [context]; [fallback] when it can't be parsed or worked out.
///
/// Pass [budget] to share one per-row budget across many formulas, as a sheet
/// computation does.
Object? evaluate(
  Object source,
  Map<String, Object?> context, {
  Object? fallback = 0,
  EachBudget? budget,
}) {
  try {
    final node = source is Node ? source : parseCached(source as String);
    return _Evaluator(context, budget ?? EachBudget()).eval(node);
  } on ExpressionError {
    return fallback;
  } on StackOverflowError {
    return fallback;
  } on UnsupportedError {
    return fallback;
  }
}

class _Evaluator {
  _Evaluator(this.context, this.budget);

  final Map<String, Object?> context;
  final EachBudget budget;

  Object? eval(Node node) {
    switch (node) {
      case ConstNode(:final value):
        return value;
      case NameNode(:final path):
        return _lookup(path);
      case NegNode(:final operand):
        return bounded(_negate(toNumber(eval(operand))));
      case NotNode(:final operand):
        return !truthy(eval(operand));
      case AndNode(:final left, :final right):
        return truthy(eval(left)) && truthy(eval(right));
      case OrNode(:final left, :final right):
        return truthy(eval(left)) || truthy(eval(right));
      case CondNode(:final condition, :final whenTrue, :final whenFalse):
        return eval(truthy(eval(condition)) ? whenTrue : whenFalse);
      case CompareNode(:final op, :final left, :final right):
        return _compare(op, eval(left), eval(right));
      case CallNode(:final name, :final args):
        if (eachForms.contains(name)) return bounded(_each(name, args));
        final values = [for (final a in args) eval(a)];
        if (budget.rows.isNotEmpty) {
          budget.spend(1 + values.fold<int>(0, (n, v) => n + _valueCost(v)));
        }
        final entries = context['_entries'];
        try {
          return bounded(
            functions[name]!(
              values,
              entryAware.contains(name) && entries is Map<String, Object?> ? entries : null,
            ),
          );
        } on ArgumentError {
          return 0; // wrong arity, or an argument the function can't use
        } on TypeError {
          return 0;
        }
      case BinaryNode(:final op, :final left, :final right):
        final a = bounded(toNumber(eval(left)))! as num;
        final b = bounded(toNumber(eval(right)))! as num;
        return _binary(op, a, b);
    }
  }

  static num _negate(num n) => n is double ? -n : -(n as int);

  Object? _binary(String op, num a, num b) {
    switch (op) {
      case '+':
        return bounded(a + b);
      case '-':
        return bounded(a - b);
      case '*':
        // An int product past 2^63 wraps silently in Dart; check in floating point first.
        if ((a.toDouble() * b.toDouble()).abs() > maxMagnitude) {
          throw const ExpressionError('Result is too large');
        }
        return bounded(a * b);
      case '/':
        if (b == 0) return 0;
        final result = a / b;
        return bounded(result == result.truncateToDouble() ? result.toInt() : result);
      case '%':
        if (b == 0) return 0;
        return _floorMod(a, b);
    }
    throw ExpressionError('Unsupported operator $op');
  }

  /// Floored modulo: the remainder takes the divisor's sign, as in Python.
  static num _floorMod(num a, num b) {
    if (a is int && b is int) {
      final r = a.remainder(b);
      return r != 0 && (r < 0) != (b < 0) ? r + b : r;
    }
    var r = a.toDouble().remainder(b.toDouble());
    if (r != 0 && (r < 0) != (b < 0)) r += b;
    return r + 0.0; // turns -0.0 into 0.0
  }

  static bool _compare(String op, Object? left, Object? right) {
    if (op == '==') return valuesEqual(left, right);
    if (op == '!=') return !valuesEqual(left, right);
    final a = toNumber(left);
    final b = toNumber(right);
    return switch (op) {
      '<' => a < b,
      '<=' => a <= b,
      '>' => a > b,
      _ => a >= b,
    };
  }

  Object? _lookup(List<String> path) {
    if (budget.rows.isNotEmpty) {
      final Object start = path.first == rowName ? {rowName: budget.rows.last} : context;
      final value = _lookupIn(path, start);
      budget.spend(_valueCost(value));
      return value;
    }
    return _lookupIn(path, context);
  }

  static Object? _lookupIn(List<String> path, Object? current) {
    var at = current;
    for (final key in path) {
      if (at is! Map) return 0;
      at = at[key];
      if (at == null) return 0;
    }
    return at;
  }

  Object? _each(String name, List<Node> args) {
    if (args.isEmpty) return 0;
    final rows = _eachRows(eval(args.first));
    final Node? formula;
    final Node? where;
    final List<Node> rest;
    if (name == 'count_each') {
      formula = null;
      where = args.length > 1 ? args[1] : null;
      rest = args.length > 2 ? args.sublist(2) : const [];
    } else {
      if (args.length < 2) return 0;
      formula = args[1];
      where = args.length > 2 ? args[2] : null;
      rest = args.length > 3 ? args.sublist(3) : const [];
    }
    final extra = name == 'max_each' || name == 'min_each' ? 1 : 0;
    if (rest.length > extra) return 0;

    final results = <num>[];
    if (rows.isNotEmpty) {
      final perRow =
          1 + (where != null ? nodeSize(where) : 0) + (formula != null ? nodeSize(formula) : 0);
      budget.rows.add(null);
      try {
        for (final row in rows) {
          budget.spend(perRow);
          budget.rows[budget.rows.length - 1] = row;
          if (where != null && !truthy(eval(where))) continue;
          results.add(formula == null ? 1 : toNumber(eval(formula)));
        }
      } finally {
        budget.rows.removeLast();
      }
    }
    if (name == 'sum_each' || name == 'count_each') {
      return results.fold<num>(0, (t, v) => t + v);
    }
    if (results.isEmpty) return rest.isNotEmpty ? eval(rest.first) : 0;
    return results.reduce((x, y) => name == 'max_each' ? (y > x ? y : x) : (y < x ? y : x));
  }

  List<Map<String, Object?>> _eachRows(Object? value) {
    var v = value;
    if (v is Map) v = [v];
    if (v is! List) return const [];
    final cut = v.length > maxEachRows ? v.sublist(0, maxEachRows) : v;
    final entries = context['_entries'];
    if (cut.any((i) => i is Map && (i.containsKey('_ref') || truthyFlag(i['_inline'])))) {
      return resolveRefs(cut, entries is Map<String, Object?> ? entries : null, withRef: true);
    }
    return rowsOf(cut);
  }

  static int _valueCost(Object? value) {
    if (value is List) return value.length;
    if (value is Map) return value.length;
    if (value is String) return value.length ~/ 100;
    return 0;
  }
}

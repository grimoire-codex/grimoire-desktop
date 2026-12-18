/// How the formula language reads values, and the error and bound it shares.
///
/// Mirrors Grimoire's `backend/services/characters/expressions/values.py` (and
/// the browser's `values.ts`). The engines must agree, so a change there almost
/// always needs the same change here; `test/formula_parity_test.dart` runs the
/// table all of them share.
library;

/// An expression could not be parsed, or used something not in the language.
class ExpressionError implements Exception {
  const ExpressionError(this.message);

  final String message;

  @override
  String toString() => 'ExpressionError: $message';
}

/// The largest magnitude any step may produce.
const maxMagnitude = 1000000000000000; // 10^15

/// The longest number accepted, in characters: a literal, or text read as a number.
const maxNumberLength = 32;

final _numberText = RegExp(r'^[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)$');

/// A value as a number, nonsense reading as 0.
num toNumber(Object? value) {
  if (value is bool) return value ? 1 : 0;
  if (value is double) return value.isFinite ? value : 0;
  if (value is int) return value;
  if (value is String) {
    final text = value.trim();
    if (text.length > maxNumberLength || !_numberText.hasMatch(text)) return 0;
    if (text.contains('.')) return double.parse(text.endsWith('.') ? '${text}0' : text);
    return int.parse(text);
  }
  if (value is List) return value.length;
  if (value is Map) return value.length;
  return 0;
}

/// A double spelled as the browser's `String(number)` spells it: a whole number
/// without `.0`, the exponent where JavaScript switches to one.
String numberText(double number) {
  if (number.isNaN) return 'NaN';
  if (number.isInfinite) return number > 0 ? 'Infinity' : '-Infinity';
  if (number == number.truncateToDouble() && number.abs() < 1e21) {
    return number.toStringAsFixed(0).replaceFirst(RegExp(r'^-0$'), '0');
  }
  // Dart and JavaScript share the shortest round-trip digits and the exponent
  // thresholds; Dart only adds a `.0` to whole numbers, handled above.
  return number.toString();
}

/// A value as text, spelled the same way by every engine.
String toText(Object? value) {
  if (value == null) return '';
  if (value is bool) return value ? 'true' : 'false';
  if (value is double) return numberText(value);
  if (value is int || value is String) return '$value';
  if (value is List) return value.map(toText).join(', ');
  return '';
}

/// Truthiness, with the sheet-shaped exception that "0" is false.
bool truthy(Object? value) {
  if (value is String) {
    final text = value.trim();
    return text.isNotEmpty && text != '0' && text != 'false' && text != 'False';
  }
  if (value is List) return value.isNotEmpty;
  if (value is Map) return value.isNotEmpty;
  if (value is num || value is bool) return toNumber(value) != 0;
  return value != null;
}

bool valuesEqual(Object? left, Object? right) {
  final collection = left is List || left is Map || right is List || right is Map;
  if (collection && (left is String || right is String)) return false;
  if (left is String || right is String) {
    return toText(left).trim().toLowerCase() == toText(right).trim().toLowerCase();
  }
  return toNumber(left) == toNumber(right);
}

/// [value], unless it is a number past [maxMagnitude] or not finite.
Object? bounded(Object? value) {
  if (value is! num) return value;
  if (value is double && !value.isFinite) throw const ExpressionError('Result is not finite');
  if (value.abs() > maxMagnitude) throw const ExpressionError('Result is too large');
  return value;
}

/// A whole double as an int, so `6 / 2` prints as 3.
num normalized(num value) =>
    value is double && value == value.truncateToDouble() && value.abs() <= maxMagnitude
    ? value.toInt()
    : value;

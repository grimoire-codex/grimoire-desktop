/// Lenient readers for decoded JSON, used by the generated models.
///
/// Each returns null when the value is missing or of the wrong type, so a
/// server a version ahead of or behind this client degrades to empty fields
/// rather than a crash.
library;

String? readString(Object? v) => v is String ? v : null;

int? readInt(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

double? readDouble(Object? v) => v is num ? v.toDouble() : null;

bool? readBool(Object? v) => v is bool ? v : null;

T? readObject<T>(Object? v, T Function(Map<String, Object?>) parse) =>
    v is Map<String, Object?> ? parse(v) : null;

/// A list of [v]'s items read by [read], dropping any that don't parse.
List<T>? readList<T extends Object>(Object? v, T? Function(Object?) read) {
  if (v is! List) return null;
  final out = <T>[];
  for (final item in v) {
    final parsed = read(item);
    if (parsed != null) out.add(parsed);
  }
  return out;
}

/// [v]'s items read by [read], keeping those that are null or don't parse as
/// null, so each stays in its place.
List<T?>? readNullableList<T extends Object>(Object? v, T? Function(Object?) read) =>
    v is List ? [for (final item in v) read(item)] : null;

/// A string-keyed map of [v]'s values read by [read], dropping any that don't parse.
Map<String, T>? readMap<T extends Object>(Object? v, T? Function(Object?) read) {
  if (v is! Map) return null;
  final out = <String, T>{};
  v.forEach((key, value) {
    final parsed = read(value);
    if (key is String && parsed != null) out[key] = parsed;
  });
  return out;
}

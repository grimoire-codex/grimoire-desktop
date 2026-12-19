// The catalog an `entry` or `entries` prompt step chooses from: a port of the
// web app's promptCatalog.ts.
//
// Reading and filtering are kept apart. The read asks the server for the
// step's fixed `filters`, page by page, and two steps reading the same content
// type with the same `filters` share it. The `filter` formula is worked out
// here, against the answers as they stand, so an option whose prerequisite is
// ticked in the same step shows at once and one whose prerequisite is
// unticked goes.

import 'dart:convert';

import '../generated/models.g.dart' show CatalogResponse;
import 'evaluator.dart';
import 'on_pick.dart' show jsString;
import 'parser.dart';
import 'sheet.dart' show Json;
import 'sheet_prompts.dart';
import 'values.dart' show ExpressionError;

// The most catalog entries a step reads, in pages of the catalog's largest
// size. A feat list is a few hundred; a filter narrows the rest.
const entryPageSize = 200;
const entryMaxPages = 10;

const _failed = Object();

/// Reads one page of one content type for an `entry` or `entries` step, with
/// the step's fixed [filters]: a call to `GrimoireClient.browseContent`.
typedef BrowseEntries = Future<CatalogResponse> Function(
  String contentType,
  Map<String, String> filters,
  int page,
  int pageSize,
);

/// A step's read of the catalog: its [entries], or the [error] why it
/// could not be read.
class CatalogRead {
  const CatalogRead.entries(List<Json> this.entries) : error = null;
  const CatalogRead.failed(String this.error) : entries = null;

  final List<Json>? entries;
  final String? error;
}

Map<String, String> _filters(Json step) => {
  for (final MapEntry(:key, :value) in ((step['filters'] as Json?) ?? const {}).entries)
    key: jsString(value),
};

/// Which read of the catalog a step needs: its content type and its fixed
/// `filters`, in a stable order so the same filters written in another order
/// share the read. Null for a step that reads no catalog.
String? catalogKey(Json step) {
  final type = step['type'];
  final contentType = step['content_type'];
  if ((type != 'entry' && type != 'entries') || contentType is! String || contentType.isEmpty) {
    return null;
  }
  final filters = _filters(step).entries.map((e) => [e.key, e.value]).toList()
    ..sort((a, b) => a[0].compareTo(b[0]));
  return jsonEncode([contentType, filters]);
}

/// Every entry of one content type the step's fixed `filters` let through,
/// read in pages, as `entry` answers.
Future<List<Json>> loadCatalog(Json step, BrowseEntries browse) async {
  final found = <Json>[];
  final contentType = step['content_type'] is String ? step['content_type']! as String : '';
  final filters = _filters(step);
  for (var page = 1; page <= entryMaxPages; page++) {
    final result = await browse(contentType, filters, page, entryPageSize);
    final rows = result.entries;
    for (final row in rows) {
      found.add(
        entryAnswer(entryId: row.entryId, source: row.source, name: row.name, data: row.data),
      );
    }
    if (rows.length < entryPageSize || page * entryPageSize >= result.total) break;
  }
  return found;
}

// Each `filter` is parsed once, however many entries and answers it is
// worked out for. One that does not parse is remembered as such.
final _parsed = <String, Object>{};

Object _filterNode(String source) => _parsed.putIfAbsent(source, () {
  try {
    return parse(source);
  } on ExpressionError {
    return _failed;
  } on FormatException {
    return _failed;
  }
});

/// Whether [entry] passes a step's `filter`, read with the candidate as
/// `entry` beside [context]. One that fails to work out is left out, and a
/// `filter` that does not parse lets nothing through.
bool passesFilter(Json step, Json entry, Json context) {
  final filter = step['filter'];
  if (filter is! String || filter.isEmpty) return true;
  final node = _filterNode(filter);
  if (identical(node, _failed)) return false;
  final value = evaluate(node, {...context, 'entry': entry}, fallback: _failed);
  return !identical(value, _failed) && jsTruthy(value);
}

/// The entries of a catalog read that a step's `filter` lets through.
List<Json> filterCatalog(Json step, List<Json> catalog, Json context) => [
  for (final entry in catalog)
    if (passesFilter(step, entry, context)) entry,
];

/// An entry's identity: the same id from two sources is two entries.
String entryKey(Json entry) =>
    '${jsString(entry['_source'] ?? '')}:${jsString(entry['_ref'] ?? '')}';

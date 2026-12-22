import 'dart:convert';

import 'package:http/http.dart' as http;

/// Metadata sources (scraper add-ons, Grimoire Codex DB) and what they find,
/// and a book's or system's Grimoire Codex DB comparison and sends.
class FakeMetadata {
  /// Sources offered, by kind (`books`, `systems`).
  final sources = <String, List<Map<String, Object?>>>{};

  /// What a search finds: candidates by source id.
  final found = <String, List<Map<String, Object?>>>{};

  /// What a match holds, by identity (or the pasted text): field to value.
  final details = <String, Map<String, Object?>>{};

  /// Comparisons with Grimoire Codex DB, by `kind/id`.
  final compare = <String, Map<String, Object?>>{};

  /// Sends to Grimoire Codex DB: `kind/id` and the body.
  final sent = <(String, Map<String, Object?>)>[];

  /// What a send answers.
  Map<String, Object?> submitAnswer = {
    'status': 'pending',
    'linked': true,
    'codex_id': 'cx1',
    'edit_url': 'https://codex.example/edits/1',
  };

  /// Unlinks asked for, as `kind/id`.
  final unlinked = <String>[];

  http.Response? handle(
    http.Request r,
    List<Map<String, Object?>> systems,
    List<Map<String, Object?>> books,
  ) {
    final path = r.url.path;
    final codex = RegExp(r'^/api/codex/(books|systems)/([^/]+)/(compare|submit|link)$')
        .firstMatch(path);
    if (codex != null) {
      final key = '${codex.group(1)}/${Uri.decodeComponent(codex.group(2)!)}';
      switch (codex.group(3)) {
        case 'compare':
          final c = compare[key];
          return c == null ? _json({'detail': 'Not found'}, 404) : _json(c);
        case 'submit':
          sent.add((key, (jsonDecode(r.body) as Map).cast<String, Object?>()));
          return _json(submitAnswer);
        case 'link':
          unlinked.add(key);
          final list = codex.group(1) == 'books' ? books : systems;
          for (final x in list) {
            if (x['id'] == Uri.decodeComponent(codex.group(2)!)) x['codex_id'] = null;
          }
          return _json({'status': 'ok'});
      }
    }
    final m = RegExp(r'^/api/(books|systems)/([^/]+)/metadata-(sources|search|fetch)$')
        .firstMatch(path);
    if (m == null) return null;
    final kind = m.group(1)!;
    final id = Uri.decodeComponent(m.group(2)!);
    final item = (kind == 'books' ? books : systems).where((x) => x['id'] == id).firstOrNull;
    if (item == null) return _json({'detail': 'Not found'}, 404);
    final body = r.body.isEmpty
        ? <String, Object?>{}
        : (jsonDecode(r.body) as Map).cast<String, Object?>();
    switch (m.group(3)) {
      case 'sources':
        return _json({'sources': sources[kind] ?? const []});
      case 'search':
        return _json({
          'query': body['query'],
          'results': found['${body['source_id']}'] ?? const [],
        });
      default:
        final key = '${body['identity'] ?? body['paste'] ?? ''}';
        final incoming = details[key];
        if (incoming == null) return _json({'detail': 'Nothing found for that.'}, 404);
        bool blank(Object? v) => v == null || v == '' || (v is List && v.isEmpty);
        return _json({
          'source_id': body['source_id'],
          'identity': key,
          'url': 'https://source.example/$key',
          'attribution': 'The Source',
          'fields': [
            for (final MapEntry(key: field, value: value) in incoming.entries)
              {
                'field': field,
                'current': item[field],
                'incoming': value,
                'status': blank(item[field])
                    ? 'only_incoming'
                    : jsonEncode(item[field]) == jsonEncode(value)
                    ? 'same'
                    : 'differs',
              },
          ],
        });
    }
  }

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

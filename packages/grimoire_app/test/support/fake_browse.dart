import 'dart:convert';

import 'package:http/http.dart' as http;

/// What a person keeps on the server about browsing: saved filters, pins and
/// favorites.
class FakeBrowse {
  /// Saved filters (SavedFilterOut JSON), in the order made.
  final filters = <Map<String, Object?>>[];

  /// Pins (PinOut JSON), oldest first.
  final pins = <Map<String, Object?>>[];

  /// Favorites as `type:id`.
  final favorites = <String>{};

  /// Writes refused with a server error, by method and path prefix.
  final refuse = <String>{};
  var _seq = 0;

  void addFilter(String scope, String name, Map<String, Object?> state, {bool isDefault = false}) =>
      filters.add({
        'id': 'f${++_seq}',
        'scope': scope,
        'name': name,
        'state': state,
        'is_default': isDefault,
      });

  http.Response? handle(
    http.Request r, {
    List<Map<String, Object?>> systems = const [],
    List<Map<String, Object?>> books = const [],
  }) {
    final path = r.url.path;
    if (!path.startsWith('/api/saved-filters') &&
        !path.startsWith('/api/pins') &&
        !path.startsWith('/api/favorites')) {
      return null;
    }
    if (r.method != 'GET' && refuse.any((p) => '${r.method} $path'.startsWith(p))) {
      return _json({'detail': 'Not now'}, 500);
    }
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();
    final q = r.url.queryParameters;
    final one = RegExp(r'^/api/(saved-filters|pins)/([^/]+)$').firstMatch(path);
    switch ((r.method, path)) {
      case ('GET', '/api/saved-filters'):
        return _json({
          'filters': [
            for (final f in filters)
              if (f['scope'] == q['scope']) f,
          ],
        });
      case ('POST', '/api/saved-filters'):
        final b = body();
        if (b['is_default'] == true) {
          for (final f in filters) {
            if (f['scope'] == b['scope']) f['is_default'] = false;
          }
        }
        final same = filters
            .where((f) => f['scope'] == b['scope'] && f['name'] == b['name'])
            .firstOrNull;
        if (same != null) {
          same
            ..['state'] = b['state']
            ..['is_default'] = b['is_default'];
          return _json(same);
        }
        addFilter(
          '${b['scope']}',
          '${b['name']}',
          (b['state']! as Map).cast(),
          isDefault: b['is_default'] == true,
        );
        return _json(filters.last, 201);
      case ('GET', '/api/pins'):
        return _json({
          'pins': [
            for (final p in pins)
              if (p['collection'] == q['collection']) p,
          ],
        });
      case ('POST', '/api/pins'):
        final b = body();
        final pin = {'id': 'p${++_seq}', 'collection': b['collection'], 'target': b['target']};
        pins.add(pin);
        return _json(pin, 201);
      case ('GET', '/api/favorites'):
        return _json({
          'favorites': [
            for (final f in favorites)
              {'item_type': f.split(':').first, 'item_id': f.split(':').skip(1).join(':')},
          ],
          'items': [for (final f in favorites) _describe(f, systems, books)],
        });
      case ('POST', '/api/favorites'):
        final b = body();
        favorites.add('${b['item_type']}:${b['item_id']}');
        return _json({'ok': true}, 201);
    }
    if (one != null) {
      final list = one.group(1) == 'pins' ? pins : filters;
      final item = list.where((x) => x['id'] == one.group(2)).firstOrNull;
      if (item == null) return _json({'detail': 'Not found'}, 404);
      if (r.method == 'DELETE') {
        list.remove(item);
        return http.Response('', 204);
      }
      if (r.method == 'PATCH') {
        final b = body();
        if (b['is_default'] == true) {
          for (final f in filters) {
            if (f['scope'] == item['scope']) f['is_default'] = false;
          }
        }
        item.addAll(b);
        return _json(item);
      }
    }
    final fav = RegExp(r'^/api/favorites/([^/]+)/(.+)$').firstMatch(path);
    if (fav != null && r.method == 'DELETE') {
      favorites.remove('${fav.group(1)}:${Uri.decodeComponent(fav.group(2)!)}');
      return http.Response('', 204);
    }
    return null;
  }

  /// A favorite as the server describes it.
  static Map<String, Object?> _describe(
    String key,
    List<Map<String, Object?>> systems,
    List<Map<String, Object?>> books,
  ) {
    final type = key.split(':').first;
    final id = key.split(':').skip(1).join(':');
    final system = systems.where((x) => x['id'] == id).firstOrNull;
    final book = books.where((x) => x['id'] == id).firstOrNull;
    return switch (type) {
      'system' => {'item_type': 'system', 'item_id': id, 'name': system?['name'] ?? id},
      'book' => {
        'item_type': 'book',
        'item_id': id,
        'title': book?['title'] ?? id,
        'page_count': book?['page_count'],
      },
      'tag' => {'item_type': 'tag', 'item_id': id, 'display': id, 'internal': id, 'count': 1},
      _ => {'item_type': type, 'item_id': id, 'filename': '$id.png', 'has_thumbnail': false},
    };
  }

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

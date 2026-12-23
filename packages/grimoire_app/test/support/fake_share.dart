import 'dart:convert';

import 'package:http/http.dart' as http;

/// Share links (ShareLinkOut JSON), everyone's, newest first, with each
/// create's body kept.
class FakeShare {
  final links = <Map<String, Object?>>[];
  final created = <Map<String, Object?>>[];

  /// Requests refused with a server error, by `METHOD path` prefix.
  final refuse = <String>{};

  /// The public address links are built on (the server's BASE_URL).
  String baseUrl = 'https://share.example';
  var _seq = 0;

  /// Adds a link of [userId]'s to item [id] of [type].
  Map<String, Object?> add(
    String userId,
    String type,
    String id, {
    String name = 'Item',
    String label = '',
    String state = 'active',
    bool password = false,
    String filename = 'item.png',
  }) {
    final n = ++_seq;
    final link = <String, Object?>{
      'id': 'sl$n',
      'user_id': userId,
      'username': userId,
      'resource_type': type,
      'resource_id': id,
      'resource_name': name,
      'label': label,
      'filename': filename,
      'has_password': password,
      'state': state,
      'use_count': 0,
      'url': '$baseUrl/share/tok$n',
      'file_url': '$baseUrl/api/share/tok$n/$filename',
    };
    links.insert(0, link);
    return link;
  }

  http.Response? handle(http.Request r, Map<String, Object?> me) {
    final path = r.url.path;
    if (!path.startsWith('/api/share-links')) return null;
    if (refuse.any((p) => '${r.method} $path'.startsWith(p))) {
      return _json({'detail': 'Not now'}, 500);
    }
    final q = r.url.queryParameters;
    final one = RegExp(r'^/api/share-links/([^/]+)(/revoke)?$').firstMatch(path);
    final user = RegExp(r'^/api/share-links/users/([^/]+)$').firstMatch(path);
    if (r.method == 'GET' && path == '/api/share-links') {
      return _json([
        for (final l in links)
          if (l['user_id'] == me['id'] &&
              (q['resource_type'] == null || l['resource_type'] == q['resource_type']) &&
              (q['resource_id'] == null || l['resource_id'] == q['resource_id']))
            l,
      ]);
    }
    if (r.method == 'GET' && user != null) {
      return _json([
        for (final l in links)
          if (l['user_id'] == Uri.decodeComponent(user.group(1)!)) l,
      ]);
    }
    if (r.method == 'POST' && path == '/api/share-links') {
      final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
      created.add(b);
      final link = add(
        '${me['id']}',
        '${b['resource_type']}',
        '${b['resource_id']}',
        label: '${b['label'] ?? ''}',
        password: (b['password'] as String?)?.isNotEmpty ?? false,
      );
      if (b['expires_in_days'] != null) link['expires_at'] = '2027-01-08T00:00:00';
      return _json(link);
    }
    if (one != null) {
      final link = links.where((l) => l['id'] == one.group(1)).firstOrNull;
      if (link == null) return _json({'detail': 'Not found'}, 404);
      if (r.method == 'POST' && one.group(2) != null) {
        link['state'] = 'revoked';
        link['revoked_at'] = '2027-01-01T00:00:00';
        return _json(link);
      }
      if (r.method == 'DELETE') {
        links.remove(link);
        return _json({'status': 'ok'});
      }
    }
    return _json({'detail': 'Not found'}, 404);
  }
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

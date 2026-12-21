import 'dart:convert';

import 'package:http/http.dart' as http;

/// The signed-in user's own settings on the fake server: preferences, the
/// password, devices, the OPDS feed and API keys.
class FakeAccount {
  /// The account's password, checked when it is changed.
  String password = 'secret';

  /// Whether the server's OPDS feed is on, and whether this user has a URL.
  bool opdsEnabled = true;
  bool opdsToken = false;
  var _opdsSeq = 0;

  /// Signed-in devices, the first being this one.
  final sessions = <Map<String, Object?>>[
    {
      'id': 's-this',
      'origin': 'password',
      'current': true,
      'user_agent': 'GrimoireDesktop/0.1 (macOS)',
      'ip_address': '10.0.0.2',
      'last_used_at': '2026-12-21T10:00:00',
    },
    {
      'id': 's-phone',
      'origin': 'oidc',
      'current': false,
      'user_agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/604.1',
      'ip_address': '10.0.0.9',
      'last_used_at': '2026-12-20T08:30:00',
    },
    {
      'id': 's-pc',
      'origin': 'password',
      'current': false,
      'user_agent': 'Mozilla/5.0 (Windows NT 10.0) Chrome/130.0 Safari/537.36',
      'ip_address': null,
      'last_used_at': null,
      'created_at': '2026-12-01T09:00:00',
    },
  ];

  /// API keys by id; their secrets are `gk_<id>`, or `gk_<id>_<n>` once regenerated.
  final keys = <String, Map<String, Object?>>{};
  var _keySeq = 0;

  /// What a key can be given.
  final permissions = <Map<String, Object?>>[
    {
      'id': 'stats',
      'group': 'library',
      'description': 'Library counts',
      'levels': ['none', 'read'],
      'tags': [],
    },
    {
      'id': 'books',
      'group': 'library',
      'description': 'Books and files',
      'levels': ['none', 'read', 'write'],
      'tags': [],
    },
    {
      'id': 'maps',
      'group': 'media',
      'description': 'Maps and folders',
      'levels': ['none', 'read', 'write'],
      'tags': [],
    },
    {
      'id': 'users',
      'group': 'admin',
      'description': 'User accounts',
      'levels': ['none', 'read', 'write'],
      'tags': [],
    },
  ];

  /// Preference writes, as sent.
  final preferences = <Map<String, Object?>>[];
  bool deleted = false;

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  Map<String, Object?> _opds() => {
    'opds_enabled': opdsEnabled,
    'has_token': opdsToken,
    'feed_url': opdsToken ? 'https://grimoire.example/opds/v2/t$_opdsSeq' : null,
    'feed_urls': opdsToken
        ? [
            {'version': 'v2', 'url': 'https://grimoire.example/opds/v2/t$_opdsSeq'},
            {'version': 'v1', 'url': 'https://grimoire.example/opds/t$_opdsSeq'},
          ]
        : null,
  };

  Map<String, Object?> _key(Map<String, Object?> k) => {...k}..remove('secret');

  /// Answers the account's endpoints for user [me]; null for anything else.
  http.Response? handle(http.Request r, Map<String, Object?> me) {
    final path = r.url.path;
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();
    switch ((r.method, path)) {
      case ('GET', '/api/auth/sessions'):
        return _json(sessions);
      case ('DELETE', '/api/auth/sessions/others'):
        final before = sessions.length;
        sessions.removeWhere((s) => s['current'] != true);
        return _json({'ok': true, 'revoked': before - sessions.length, 'kept_current': true});
      case ('PATCH', '/api/users/me/preferences'):
        final b = body();
        preferences.add(b);
        for (final k in ['display_name', 'email', 'allow_explicit', 'sidebar_stats']) {
          if (b.containsKey(k)) me[k] = b[k];
        }
        if (b['allow_explicit'] == true && me['explicit_locked'] == true) {
          return _json({'detail': 'An admin has turned explicit content off for you'}, 403);
        }
        return _json({
          for (final k in [
            'display_name',
            'email',
            'allow_explicit',
            'sidebar_stats',
            'explicit_locked',
          ])
            k: me[k],
        });
      case ('PATCH', '/api/users/me/password'):
        final b = body();
        if (b['current_password'] != password) {
          return _json({'detail': 'Current password is incorrect'}, 400);
        }
        password = b['new_password']! as String;
        return _json({'ok': true});
      case ('DELETE', '/api/users/me'):
        if (me['role'] == 'admin') {
          return _json({'detail': 'Admin accounts cannot be self-deleted'}, 400);
        }
        deleted = true;
        return http.Response('', 204);
      case ('GET', '/api/users/me/opds'):
        return _json(_opds());
      case ('POST', '/api/users/me/opds/generate'):
        opdsToken = true;
        _opdsSeq++;
        return _json(_opds());
      case ('DELETE', '/api/users/me/opds'):
        opdsToken = false;
        return _json(_opds());
      case ('GET', '/api/api-keys/permissions'):
        return _json(permissions);
      case ('GET', '/api/api-keys'):
        final all = r.url.queryParameters['all'] == 'true';
        return _json([
          for (final k in keys.values)
            if (all || k['user_id'] == me['id']) _key(k),
        ]);
      case ('POST', '/api/api-keys'):
        final b = body();
        final id = 'k${++_keySeq}';
        keys[id] = {
          'id': id,
          'name': b['name'],
          'prefix': 'gk_$id',
          'kind': 'key',
          'permissions': b['permissions'] ?? const {},
          'expires_at': b['expires_at'],
          'expired': false,
          'created_at': '2026-12-21T10:00:00',
          'last_used_at': null,
          'user_id': me['id'],
          'username': me['username'],
        };
        return _json({'api_key': _key(keys[id]!), 'key': 'gk_$id'}, 201);
    }
    final one = RegExp(r'^/api/(?:auth/sessions|api-keys)/([^/]+)(/regenerate)?$').firstMatch(path);
    if (one == null) return null;
    final id = one.group(1)!;
    if (path.startsWith('/api/auth/sessions/')) {
      if (r.method != 'DELETE') return null;
      sessions.removeWhere((s) => s['id'] == id);
      return _json({'ok': true});
    }
    final k = keys[id];
    if (k == null) return _json({'detail': 'API key not found'}, 404);
    if (one.group(2) != null) {
      final n = (k['regenerated'] as int? ?? 0) + 1;
      k['regenerated'] = n;
      return _json({'api_key': _key(k), 'key': 'gk_${id}_$n'});
    }
    switch (r.method) {
      case 'PATCH':
        final b = body();
        if (b['name'] != null) k['name'] = b['name'];
        if (b['permissions'] != null) k['permissions'] = b['permissions'];
        if (b.containsKey('expires_at')) k['expires_at'] = b['expires_at'];
        return _json(_key(k));
      case 'DELETE':
        keys.remove(id);
        return http.Response('', 204);
    }
    return null;
  }
}

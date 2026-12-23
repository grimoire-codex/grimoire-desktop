import 'dart:convert';

import 'package:http/http.dart' as http;

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(String detail) => _json({'detail': detail}, 400);

/// The server's accounts as an admin manages them: users, guests, access
/// grants and the campaigns each one runs, with the server's own refusals.
class FakePeople {
  /// Every account by id, guests included (`is_guest`). The signed-in admin is
  /// `u1`, as `FakeGrimoire.me` says.
  final users = <String, Map<String, Object?>>{
    'u1': user('u1', 'gm', role: 'admin', email: 'gm@example.com', campaigns: 1),
    'u2': user(
      'u2',
      'sam',
      role: 'gm',
      lastActive: '2026-12-21T09:00:00',
      lastLogin: '2026-12-20T18:00:00',
    ),
    'u3': user('u3', 'rae', allowExplicit: false),
  };

  /// Guests' campaign or league, and who invited them, by guest id.
  final guestPlaces = <String, Map<String, Object?>>{};

  /// Access grants by id (AccessGrantOut JSON).
  final grants = <String, Map<String, Object?>>{};
  var _seq = 0;

  /// The systems grants can name (the fake server's own) and the library's
  /// books, with their restrictions.
  List<Map<String, Object?>> systems = const [];
  final books = <Map<String, Object?>>[];

  /// The campaigns each account runs (AdminCampaignOut JSON).
  final campaigns = <String, List<Map<String, Object?>>>{};

  /// Whether this server signs people in with passwords.
  bool passwords = true;

  /// What a share-link override comes to for a role, as the server's defaults.
  static bool shareDefault(String role) => role != 'player';

  static Map<String, Object?> user(
    String id,
    String username, {
    String role = 'player',
    String? email,
    bool allowExplicit = true,
    int campaigns = 0,
    String? lastActive,
    String? lastLogin,
  }) => {
    'id': id,
    'username': username,
    'display_name': null,
    'email': email,
    'role': role,
    'allow_explicit': allowExplicit,
    'explicit_locked': !allowExplicit,
    'campaign_access': true,
    'api_keys_enabled': false,
    'share_links': 'role',
    'campaign_count': campaigns,
    'oidc_linked': false,
    'created_at': '2026-12-01T10:00:00',
    'last_login_at': lastLogin,
    'last_active_at': lastActive,
  };

  /// Adds guest [id], a member of [campaign] invited by [invitedBy].
  void addGuest(String id, String name, {String? campaign, String? league, String? invitedBy}) {
    users[id] = {...user(id, id, role: 'guest'), 'display_name': name, 'is_guest': true};
    guestPlaces[id] = {
      'campaign_id': campaign == null ? null : 'c-$campaign',
      'campaign_name': campaign,
      'league_id': league == null ? null : 'l-$league',
      'league_name': league,
      'guest_scope': league == null ? 'ttrpg' : 'wargame',
      'invited_by': invitedBy,
    };
  }

  bool _guest(Map<String, Object?> u) => u['is_guest'] == true;

  Map<String, Object?> _out(Map<String, Object?> u) {
    final role = '${u['role']}';
    final override = '${u['share_links'] ?? 'role'}';
    return {
      ...u,
      'share_links_allowed': switch (override) {
        'allow' => true,
        'deny' => false,
        _ => shareDefault(role),
      },
      'share_links_source': override == 'role' ? 'role' : 'user',
    }..remove('is_guest');
  }

  Map<String, Object?> _updateOut(Map<String, Object?> u) {
    final out = _out(u);
    return {
      for (final k in const [
        'id',
        'username',
        'email',
        'role',
        'allow_explicit',
        'explicit_locked',
        'campaign_access',
        'api_keys_enabled',
        'share_links',
        'share_links_allowed',
        'share_links_source',
      ])
        k: out[k],
    };
  }

  int get _admins => users.values.where((u) => u['role'] == 'admin').length;

  bool _taken(String username) =>
      users.values.any((u) => '${u['username']}'.toLowerCase() == username.toLowerCase());

  String? _passwordProblem(Object? password) =>
      password is String && password.length < 8 ? 'Password must be at least 8 characters' : null;

  /// Answers the people endpoints for admin [me]; null for anything else.
  http.Response? handle(http.Request r, Map<String, Object?> me) {
    final path = r.url.path;
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();
    if (path == '/api/books' && r.method == 'GET') {
      final limit = int.parse(r.url.queryParameters['limit'] ?? '100');
      final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
      return _json({'books': books.skip(offset).take(limit).toList(), 'total': books.length});
    }
    final byUser = RegExp(r'^/api/campaigns/admin/by-user/([^/]+)$').firstMatch(path);
    if (byUser != null) return _json(campaigns[byUser.group(1)] ?? const []);
    if (!path.startsWith('/api/users') || path.startsWith('/api/users/me')) return null;
    if (me['role'] != 'admin') return _json({'detail': 'Admin access required'}, 403);

    switch ((r.method, path)) {
      case ('GET', '/api/users'):
        final list = [
          for (final u in users.values)
            if (!_guest(u)) _out(u),
        ]..sort((a, b) => '${a['username']}'.compareTo('${b['username']}'));
        return _json(list);
      case ('POST', '/api/users'):
        final b = body();
        final name = '${b['username']}'.trim();
        if (_taken(name)) return _refused('Username already exists');
        final problem = _passwordProblem(b['password']);
        if (problem != null) return _json({'detail': problem}, 422);
        final id = 'n${++_seq}';
        users[id] = {
          ...user(id, name, role: '${b['role'] ?? 'player'}', email: b['email'] as String?),
          'allow_explicit': b['allow_explicit'] ?? true,
          'campaign_access': b['campaign_access'] ?? true,
          'api_keys_enabled': b['api_keys_enabled'] ?? false,
          'created_at': null,
          'last_login_at': null,
          'last_active_at': null,
        };
        return _json(
          _out(users[id]!)
            ..remove('created_at')
            ..remove('display_name'),
          201,
        );
      case ('GET', '/api/users/guests'):
        return _json([
          for (final u in users.values)
            if (_guest(u))
              {
                'id': u['id'],
                'display_name': u['display_name'],
                'created_at': u['created_at'],
                ...?guestPlaces[u['id']],
              },
        ]);
    }

    final grantsPath = RegExp(r'^/api/users/([^/]+)/access-grants(?:/([^/]+))?$').firstMatch(path);
    if (grantsPath != null) return _grants(r, grantsPath.group(1)!, grantsPath.group(2), body);

    final action = RegExp(r'^/api/users/([^/]+)(?:/(convert|merge))?$').firstMatch(path);
    if (action == null) return null;
    final id = action.group(1)!;
    final u = users[id];
    if (u == null) return _json({'detail': 'User not found'}, 404);
    switch ((r.method, action.group(2))) {
      case ('PATCH', null):
        final b = body();
        final role = b['role'] as String?;
        if (role != null && role != u['role']) {
          if (_guest(u)) return _refused('Convert a guest to a permanent user to change its role');
          if (u['role'] == 'admin' && _admins <= 1) return _refused('Cannot demote the last admin');
          if (u['role'] == 'gm') grants.removeWhere((_, g) => g['user_id'] == id);
          u['role'] = role;
        }
        final problem = _passwordProblem(b['password']);
        if (problem != null) return _json({'detail': problem}, 422);
        if (b['password'] != null) u['password'] = b['password'];
        if (b['email'] != null) {
          final email = '${b['email']}'.trim().toLowerCase();
          if (email.isNotEmpty && users.values.any((o) => o['id'] != id && o['email'] == email)) {
            return _refused('Email already in use');
          }
          u['email'] = email.isEmpty ? null : email;
        }
        if (b['allow_explicit'] != null) {
          u['allow_explicit'] = b['allow_explicit'];
          u['explicit_locked'] = b['allow_explicit'] != true;
        }
        for (final k in const ['campaign_access', 'api_keys_enabled', 'share_links']) {
          if (b[k] != null) u[k] = b[k];
        }
        return _json(_updateOut(u));
      case ('DELETE', null):
        if (id == me['id']) return _refused('Cannot delete your own account');
        if (u['role'] == 'admin' && _admins <= 1) return _refused('Cannot delete the last admin');
        users.remove(id);
        guestPlaces.remove(id);
        grants.removeWhere((_, g) => g['user_id'] == id);
        return http.Response('', 204);
      case ('POST', 'convert'):
        if (!_guest(u)) return _refused('User is not a guest');
        final b = body();
        final name = '${b['username']}'.trim();
        if (_taken(name)) return _refused('Username already exists');
        if (passwords && (b['password'] == null || b['password'] == '')) {
          return _refused('Password is required');
        }
        final problem = _passwordProblem(b['password']);
        if (problem != null) return _json({'detail': problem}, 422);
        u
          ..remove('is_guest')
          ..['username'] = name
          ..['role'] = b['role'] ?? 'player';
        guestPlaces.remove(id);
        return _json(_out(u));
      case ('POST', 'merge'):
        final sources = (body()['source_ids'] as List).cast<String>();
        if (sources.contains(id)) return _refused('Cannot merge an account into itself');
        for (final s in sources) {
          final source = users[s];
          if (source == null) return _json({'detail': 'Source account not found'}, 404);
          if (!_guest(source)) {
            return _refused('Only guest accounts can be merged into another account');
          }
        }
        for (final s in sources) {
          users.remove(s);
          guestPlaces.remove(s);
        }
        return _json({
          'id': id,
          'display_name': u['display_name'],
          'merged_ids': sources,
          'memberships_moved': sources.length,
        });
    }
    return null;
  }

  http.Response _grants(
    http.Request r,
    String userId,
    String? grantId,
    Map<String, Object?> Function() body,
  ) {
    final u = users[userId];
    if (u == null) return _json({'detail': 'User not found'}, 404);
    switch (r.method) {
      case 'GET':
        return _json([
          for (final g in grants.values)
            if (g['user_id'] == userId) g,
        ]);
      case 'POST':
        if (u['role'] != 'gm') {
          return _refused(
            'Only GMs can hold access grants — admins already have full access, and players '
            'cannot be granted past a restriction',
          );
        }
        final b = body();
        final type = '${b['scope_type']}';
        final scope = '${b['scope_id']}';
        final named = [...(type == 'system' ? systems : books)]
            .where((x) => x['id'] == scope)
            .firstOrNull;
        if (named == null) return _json({'detail': 'No such $type'}, 404);
        final existing = grants.values
            .where(
              (g) => g['user_id'] == userId && g['scope_type'] == type && g['scope_id'] == scope,
            )
            .firstOrNull;
        final grant =
            existing ??
            {
              'id': 'gr${++_seq}',
              'user_id': userId,
              'scope_type': type,
              'scope_id': scope,
              'scope_name': named['name'] ?? named['title'],
            };
        grant['level'] = b['level'];
        grants['${grant['id']}'] = grant;
        return _json(grant, 201);
      case 'DELETE':
        if (grants.remove(grantId) == null) return _json({'detail': 'Grant not found'}, 404);
        return http.Response('', 204);
    }
    return _json({'detail': 'Method not allowed'}, 405);
  }
}

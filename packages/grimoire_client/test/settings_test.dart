import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

ApiKeyPermissionOut perm(String id, List<String> levels) =>
    ApiKeyPermissionOut(id: id, group: 'library', description: id, levels: levels);

void main() {
  group('devices', () {
    test('named by app, browser and system', () {
      expect(describeDevice('GrimoireDesktop/0.1 (macOS)'), 'Grimoire Desktop on macOS');
      expect(describeDevice('GrimoireDesktop/0.1'), 'Grimoire Desktop');
      expect(
        describeDevice('Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) Chrome/130 Safari/537'),
        'Chrome on macOS',
      );
      expect(describeDevice('Mozilla/5.0 (Windows NT 10.0) Chrome/130 Edg/130'), 'Edge on Windows');
      expect(describeDevice('Mozilla/5.0 (iPhone; CPU iPhone OS 18) Safari/604'), 'Safari on iOS');
      expect(describeDevice('Mozilla/5.0 (X11; Linux) Firefox/131'), 'Firefox on Linux');
      expect(describeDevice('curl/8.1'), isNull);
      expect(describeDevice(null), isNull);
      expect(sessionOrigin('oidc'), 'Single sign-on');
      expect(sessionOrigin('guest'), 'Guest code');
      expect(sessionOrigin('password'), 'Password');
    });
  });

  group('API keys', () {
    final perms = [
      perm('stats', ['none', 'read']),
      perm('books', ['none', 'read', 'write']),
      perm('users', ['none', 'read', 'write']),
    ];

    test('All permissions sets a floor no area falls under, nor rises past its own top', () {
      final levels = {'*': 'write', 'books': 'read'};
      expect(effectiveLevel(levels, perms[0]), 'read', reason: 'stats offers only Read');
      expect(effectiveLevel(levels, perms[1]), 'write');
      expect(effectiveLevel({'books': 'read'}, perms[1]), 'read');
      expect(effectiveLevel(const {}, perms[2]), 'none');
    });

    test('a key lists the floor, then each area above it', () {
      expect(grantedPermissions({'*': 'read', 'books': 'write', 'stats': 'read'}, perms), [
        (id: '*', level: 'read'),
        (id: 'books', level: 'write'),
      ]);
      expect(grantedPermissions(const {}, perms), isEmpty);
      expect(storedLevels({'*': 'none', 'books': 'write', 'users': 'none'}), {'books': 'write'});
      expect(permissionLabel('*'), 'All permissions');
      expect(permissionLabel('share-links'), 'Share links');
      expect(permissionLabel('future-area'), 'future-area');
      expect(levelRank('write') > levelRank('read'), isTrue);
    });

    test('lifetimes', () {
      final now = DateTime.utc(2026, 12, 21, 10);
      expect(expiryAfter(30, now), '2027-01-20T10:00:00.000Z');
      expect(expiryAfter(null, now), isNull);
      expect(
        [for (final d in keyLifetimes) lifetimeLabel(d)],
        ['30 days', '90 days', '1 year', 'Never expires'],
      );
    });
  });

  test('sidebar stats are named, unknown ones by id', () {
    expect(statLabel('library_size_mb'), 'Library Size');
    expect(statLabel('map_variants'), 'Map Variants');
    expect(statLabel('new_stat'), 'new_stat');
    final all = [for (final g in sidebarStatGroups) ...g.stats.keys];
    expect(all.toSet().length, all.length);
    expect(all.length, 27, reason: 'the web lists 27');
  });

  test('client: devices, preferences, password, account, OPDS and keys', () async {
    final sent = <http.Request>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        sent.add(r);
        final p = r.url.path;
        if (p == '/api/auth/sessions') {
          return _json([
            {'id': 's1', 'origin': 'password', 'current': true},
          ]);
        }
        if (p == '/api/auth/sessions/others') {
          return _json({'ok': true, 'revoked': 2, 'kept_current': true});
        }
        if (p.startsWith('/api/users/me/opds')) return _json({'opds_enabled': true});
        if (p == '/api/users/me/preferences') return _json({'allow_explicit': true});
        if (p == '/api/api-keys/permissions') {
          return _json([
            {
              'id': 'books',
              'group': 'library',
              'description': 'B',
              'levels': ['none', 'read'],
              'tags': [],
            },
          ]);
        }
        final key = {
          'id': 'k1',
          'user_id': 'u1',
          'name': 'Home',
          'prefix': 'gk_ab',
          'permissions': {'books': 'read'},
          'expired': false,
        };
        if (p == '/api/api-keys' && r.method == 'GET') return _json([key]);
        if (r.method == 'POST' && p.startsWith('/api/api-keys')) {
          return _json({'api_key': key, 'key': 'gk_secret'});
        }
        if (r.method == 'PATCH' && p.startsWith('/api/api-keys')) return _json(key);
        return http.Response('', 204);
      }),
    );
    expect((await client.sessions()).single.current, isTrue);
    await client.revokeSession('s9');
    expect(await client.revokeOtherSessions(), 2);
    await client.updatePreferences(const PreferencesUpdate(displayName: 'Hunter'));
    await client.useDefaultSidebarStats();
    await client.changePassword('old', 'new-password');
    await client.deleteAccount();
    await client.opds();
    await client.regenerateOpds();
    await client.disableOpds();
    expect((await client.apiKeys()).single.prefix, 'gk_ab');
    await client.apiKeys(all: true);
    expect((await client.apiKeyPermissions()).single.levels, ['none', 'read']);
    final made = await client.createApiKey(
      const ApiKeyCreate(name: 'Home', permissions: {'books': 'read'}),
    );
    expect(made.key, 'gk_secret');
    await client.updateApiKey('k1', const ApiKeyUpdate(name: 'Dash'));
    await client.updateApiKey('k1', const ApiKeyUpdate(), neverExpires: true);
    expect((await client.regenerateApiKey('k1')).key, 'gk_secret');
    await client.revokeApiKey('k1');
    expect(
      [for (final r in sent) '${r.method} ${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}'],
      [
        'GET /api/auth/sessions',
        'DELETE /api/auth/sessions/s9',
        'DELETE /api/auth/sessions/others',
        'PATCH /api/users/me/preferences',
        'PATCH /api/users/me/preferences',
        'PATCH /api/users/me/password',
        'DELETE /api/users/me',
        'GET /api/users/me/opds',
        'POST /api/users/me/opds/generate',
        'DELETE /api/users/me/opds',
        'GET /api/api-keys',
        'GET /api/api-keys?all=true',
        'GET /api/api-keys/permissions',
        'POST /api/api-keys',
        'PATCH /api/api-keys/k1',
        'PATCH /api/api-keys/k1',
        'POST /api/api-keys/k1/regenerate',
        'DELETE /api/api-keys/k1',
      ],
    );
    expect(jsonDecode(sent[3].body), {'display_name': 'Hunter'});
    expect(jsonDecode(sent[4].body), {'sidebar_stats': null}, reason: 'back to the default');
    expect(jsonDecode(sent[5].body), {'current_password': 'old', 'new_password': 'new-password'});
    expect(jsonDecode(sent[13].body), {
      'name': 'Home',
      'permissions': {'books': 'read'},
    }, reason: 'no expiry sent for one left unset');
    expect(jsonDecode(sent[14].body), {'name': 'Dash'});
    expect(jsonDecode(sent[15].body), {'expires_at': null}, reason: 'never expires');
  });
}

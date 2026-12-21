import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('categories: the restrictable ones in shelf order, then any others stored', () {
    expect(restrictableCategories(const {}), [
      'starter-set',
      'supplement',
      'adventure',
      'handout',
      'map',
      'magazine',
      'homebrew',
    ]);
    // A category the server has a restriction for, but this list doesn't
    // name, still shows so it can be lifted; core never does.
    final stored = {'zines': 'gm', 'core': 'admin', 'army-book': 'admin'};
    expect(restrictableCategories(stored).skip(7), ['army-book', 'zines']);
    expect(categoryLabel('supplement'), 'Supplements & Sourcebooks');
    expect(categoryLabel('zines'), 'zines');
    expect(categoryLevel(stored, 'zines'), 'gm');
    expect(categoryLevel(stored, 'map'), 'open');
    expect(categoryLevel({'map': 'nonsense'}, 'map'), 'open');
  });

  test('a category level change keeps the others and drops "open"', () {
    final stored = <String, Object?>{'map': 'gm', 'adventure': 'admin'};
    expect(withCategoryLevel(stored, 'map', 'admin'), {'map': 'admin', 'adventure': 'admin'});
    expect(withCategoryLevel(stored, 'adventure', 'open'), {'map': 'gm'});
    expect(withCategoryLevel(const {}, 'homebrew', 'gm'), {'homebrew': 'gm'});
    expect(stored, {'map': 'gm', 'adventure': 'admin'}, reason: 'left as it was');
  });

  test('only folders inside a book collection can be restricted', () {
    expect(inBookCollection('books/Mothership/GM'), isTrue);
    expect(inBookCollection('Armory/Army Books'), isTrue);
    expect(inBookCollection('armoury/x'), isTrue);
    expect(inBookCollection('books'), isFalse);
    expect(inBookCollection('books/'), isFalse);
    expect(inBookCollection('maps/Dungeons'), isFalse);
    expect(inBookCollection(''), isFalse);
  });

  test('button colors take the CSS hex forms, alpha last', () {
    expect(hexColor('#1a2b3c'), 0xFF1A2B3C);
    expect(hexColor(' #ABC '), 0xFFAABBCC);
    expect(hexColor('#abcd'), 0xDDAABBCC);
    expect(hexColor('#11223380'), 0x80112233);
    expect(hexColor(''), isNull);
    expect(hexColor('red'), isNull);
    expect(hexColor('#12345'), isNull);
    expect(buttonRadius('0'), 0);
    expect(buttonRadius('40'), 40);
    expect(buttonRadius('41'), isNull);
    expect(buttonRadius('4.5'), isNull);
    expect(buttonRadius(''), isNull);
    expect(buttonValueError('oidc_button_bg_color', '#fff'), isNull);
    expect(buttonValueError('oidc_button_bg_color', ''), isNull);
    expect(buttonValueError('oidc_button_text_color', 'blue'), contains('hex color'));
    expect(buttonValueError('oidc_button_radius', '50'), contains('0 to 40'));
    expect(buttonValueError('oidc_button_text', 'anything at all'), isNull);
  });

  test('Autopopulate takes the issuer and fills only empty, unpinned endpoints', () {
    final doc = DiscoverResponse.fromJson({
      'issuer': 'https://idp.example/realms/main',
      'authorization_endpoint': 'https://idp.example/auth',
      'token_endpoint': 'https://idp.example/token',
      'userinfo_endpoint': 'https://idp.example/userinfo',
      'jwks_uri': 'https://idp.example/jwks',
      'end_session_endpoint': '',
    });
    final current = {
      'oidc_issuer_url': 'https://idp.example/realms/main/',
      'oidc_token_endpoint': 'https://custom/token',
    };
    final changes = discoveryChanges(doc, (k) => current[k] ?? '', (k) => k == 'oidc_jwks_uri');
    expect(changes, {
      'oidc_issuer_url': 'https://idp.example/realms/main',
      'oidc_token_issuer': 'https://idp.example/realms/main',
      'oidc_authorization_endpoint': 'https://idp.example/auth',
      'oidc_userinfo_endpoint': 'https://idp.example/userinfo',
    });
    // A pinned issuer is left alone too.
    expect(discoveryChanges(doc, (k) => 'set', (k) => k == 'oidc_issuer_url'), isEmpty);
  });

  test('settings are read by name, with their environment pins', () {
    final s = SettingsResponse.fromJson({
      'oidc_client_id': 'grimoire',
      'oidc_client_id_env_locked': true,
      'oidc_enabled': true,
    });
    expect(settingText(s, 'oidc_client_id'), 'grimoire');
    expect(settingLocked(s, 'oidc_client_id'), isTrue);
    expect(settingLocked(s, 'oidc_issuer_url'), isFalse);
    expect(settingValue(s, 'oidc_enabled'), isTrue);
    expect(settingText(s, 'oidc_groups_claim'), '');
    // Three switches are pinned under the name of what they turn on.
    final pinned = SettingsResponse.fromJson({
      'password_auth_env_locked': true,
      'guest_access_env_locked': true,
      'library_watch_env_locked': true,
    });
    expect(settingLocked(pinned, 'password_auth_enabled'), isTrue);
    expect(settingLocked(pinned, 'guest_access_enabled'), isTrue);
    expect(settingLocked(pinned, 'library_watch_enabled'), isTrue);
    expect(pinKey('oidc_enabled'), 'oidc_enabled_env_locked');
  });

  test('client: settings, folder restrictions, browsing and sign-on calls', () async {
    final sent = <(String, String, Object?)>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://grimoire.example'),
      httpClient: MockClient((r) async {
        final isJson = r.headers['content-type']?.startsWith('application/json') ?? false;
        sent.add((
          r.method,
          '${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}',
          isJson && r.body.isNotEmpty ? jsonDecode(r.body) : null,
        ));
        final path = r.url.path;
        if (path == '/api/settings' || path == '/api/settings/oidc-button-icon') {
          return _json({
            'password_auth_enabled': true,
            'restricted_categories': {'map': 'gm'},
          });
        }
        if (path == '/api/settings/folder-access' && r.method == 'GET') {
          return _json({
            'rules': [
              {'path': 'books/X/GM', 'level': 'gm', 'exists': true, 'books': 3},
            ],
          });
        }
        if (path == '/api/settings/folder-access' && r.method == 'PUT') {
          return _json({'path': 'books/X/GM', 'level': 'admin', 'exists': true, 'books': 3});
        }
        if (path == '/api/settings/folder-access') return _json({'status': 'ok'});
        if (path == '/api/files/browse') {
          return _json({
            'path': 'books',
            'writable': true,
            'entries': [
              {'name': 'X', 'path': 'books/X', 'is_dir': true},
            ],
            'total': 1,
          });
        }
        if (path == '/api/auth/openid/discover') return _json({'issuer': 'https://idp'});
        if (path.endsWith('-links')) return _json({'links': 4});
        if (path == '/api/auth/openid/button-icon') return http.Response('PNG', 200);
        return _json({'detail': 'no'}, 404);
      }),
    );
    expect((await client.serverSettings()).restrictedCategories, {'map': 'gm'});
    await client.updateServerSettings({
      'restricted_categories': {'map': 'admin'},
    });
    final rules = await client.folderRestrictions();
    expect(rules.single.books, 3);
    expect((await client.restrictFolder('books/X/GM', 'admin')).level, 'admin');
    await client.liftFolderRestriction('books/X/GM');
    expect((await client.browseFolder('books')).entries.single.isDir, isTrue);
    expect((await client.discoverOidc('https://idp')).issuer, 'https://idp');
    expect(await client.keepOidcLinks(), 4);
    expect(await client.forgetOidcLinks(), 4);
    await client.uploadOidcButtonIcon(
      const Upload([1, 2], filename: 'logo.png', contentType: 'image/png'),
    );
    await client.removeOidcButtonIcon();
    expect(utf8.decode(await client.oidcButtonIcon('/api/auth/openid/button-icon?v=abc')), 'PNG');
    expect(sent.map((s) => '${s.$1} ${s.$2}'), [
      'GET /api/settings',
      'PATCH /api/settings',
      'GET /api/settings/folder-access',
      'PUT /api/settings/folder-access',
      'DELETE /api/settings/folder-access?path=books%2FX%2FGM',
      'GET /api/files/browse?path=books',
      'POST /api/auth/openid/discover',
      'POST /api/auth/openid/keep-links',
      'POST /api/auth/openid/forget-links',
      'POST /api/settings/oidc-button-icon',
      'DELETE /api/settings/oidc-button-icon',
      'GET /api/auth/openid/button-icon?v=abc',
    ]);
    expect(sent[1].$3, {
      'restricted_categories': {'map': 'admin'},
    });
    expect(sent[3].$3, {'path': 'books/X/GM', 'level': 'admin'});
    expect(sent[6].$3, {'issuer_url': 'https://idp'});
  });
}

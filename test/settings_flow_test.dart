import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

FakeGrimoire server({String role = 'admin'}) => FakeGrimoire()
  ..me = {
    'id': 'u1',
    'username': 'gm',
    'role': role,
    'campaign_access': true,
    'allow_explicit': true,
    'api_keys_allowed': true,
    'oidc_linked': false,
  };

Future<void> open(WidgetTester tester, FakeGrimoire s, {String area = ''}) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  if (area.isNotEmpty) await tapKey(tester, 'area-$area');
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

List<(String, Object?)> writes(FakeGrimoire s) => [
  for (final r in s.requests)
    if (r.method != 'GET')
      ('${r.method} ${r.url.path}', r.body.isEmpty ? null : jsonDecode(r.body)),
];

void main() {
  testWidgets('the profile saves, and leaving unsaved edits asks first', (tester) async {
    final s = server();
    await open(tester, s);
    expect(find.text('Account'), findsWidgets);
    await tester.enterText(find.byKey(const Key('display-name-field')), 'Hunter the GM');
    await tapKey(tester, 'display-name-save');
    expect(s.account.preferences.last, {'display_name': 'Hunter the GM'});
    expect(s.me['display_name'], 'Hunter the GM');

    await tester.enterText(find.byKey(const Key('email-field')), 'gm@example.org');
    await tester.pump();
    await tapKey(tester, 'area-preferences');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('section-profile')), findsOneWidget);
    // Leaving Settings asks too.
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tapKey(tester, 'discard-confirm');
    expect(find.byKey(const Key('section-profile')), findsNothing);
    expect(s.account.preferences, hasLength(1), reason: 'the email was not saved');
  });

  testWidgets('a password change is checked, then made', (tester) async {
    final s = server();
    await open(tester, s);
    Future<void> fill(String current, String next, String again) async {
      await tester.enterText(find.byKey(const Key('password-current')), current);
      await tester.enterText(find.byKey(const Key('password-new')), next);
      await tester.enterText(find.byKey(const Key('password-again')), again);
      await tapKey(tester, 'password-save');
    }

    await fill('secret', 'longer-one', 'longer-two');
    expect(find.text('The new passwords do not match.'), findsOneWidget);
    await fill('secret', 'short', 'short');
    expect(find.text('The new password must be at least 8 characters.'), findsOneWidget);
    await fill('wrong', 'long enough', 'long enough');
    expect(find.text('Current password is incorrect'), findsOneWidget);
    await fill('secret', 'long enough', 'long enough');
    expect(s.account.password, 'long enough');
    expect(find.text('Password updated.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('password-new'))).controller!.text, '');
  });

  testWidgets('devices are named, and signed out one by one or all at once', (tester) async {
    final s = server();
    await open(tester, s);
    expect(find.text('Grimoire Desktop on macOS (this device)'), findsOneWidget);
    expect(find.text('Safari on iOS'), findsOneWidget);
    expect(find.textContaining('Single sign-on · 10.0.0.9'), findsOneWidget);
    expect(find.text('Chrome on Windows'), findsOneWidget);
    expect(find.byKey(const Key('session-revoke-s-this')), findsNothing);
    await tapKey(tester, 'session-revoke-s-phone');
    expect(find.text('Safari on iOS'), findsNothing);
    await tapKey(tester, 'sessions-revoke-others');
    expect(s.account.sessions.single['id'], 's-this');
    expect(find.byKey(const Key('sessions-revoke-others')), findsNothing);
  });

  testWidgets('an admin can\'t delete their own account; a player can, and is signed out', (
    tester,
  ) async {
    final admin = server();
    await open(tester, admin);
    expect(tester.widget<FilledButton>(find.byKey(const Key('delete-account'))).onPressed, isNull);
    expect(find.textContaining('Admin accounts cannot be deleted'), findsOneWidget);
  });

  testWidgets('a player deletes their account and is signed out', (tester) async {
    final s = server(role: 'player');
    await open(tester, s);
    await tapKey(tester, 'delete-account');
    await tapKey(tester, 'confirm');
    expect(s.account.deleted, isTrue);
    expect(find.text('Sign in to grimoire.example'), findsOneWidget);
  });

  testWidgets('explicit content, and a lock an admin put on it', (tester) async {
    final s = server();
    await open(tester, s, area: 'preferences');
    await tapKey(tester, 'explicit-switch');
    expect(s.account.preferences.last, {'allow_explicit': false});
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('explicit-switch'))).value, isFalse);

    s.me['explicit_locked'] = true;
    await tester.pumpWidget(const SizedBox());
    await open(tester, s, area: 'preferences');
    expect(find.text('An admin has turned this off for your account.'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byKey(const Key('explicit-switch'))).onChanged,
      isNull,
    );
  });

  testWidgets('sidebar stats: the default, made your own, ordered, and back', (tester) async {
    final s = server()..uiSettings['sidebar_stats'] = ['game_systems', 'books'];
    await open(tester, s, area: 'preferences');
    expect(find.textContaining('default stats your admin chose'), findsOneWidget);
    expect(find.text('1. Systems'), findsOneWidget);
    expect(find.text('2. Books'), findsOneWidget);
    await tapKey(tester, 'stat-maps');
    await tapKey(tester, 'stat-up-maps');
    expect(find.text('2. Maps'), findsOneWidget);
    await tapKey(tester, 'stat-books');
    await tapKey(tester, 'stats-save');
    expect(s.account.preferences.last, {
      'sidebar_stats': ['game_systems', 'maps'],
    });
    expect(find.textContaining('You chose these stats'), findsOneWidget);
    await tapKey(tester, 'stats-default');
    expect(s.account.preferences.last, {'sidebar_stats': null});
    expect(find.textContaining('default stats your admin chose'), findsOneWidget);
  });

  testWidgets('the OPDS feed: on, its versions, copied, a new URL, off', (tester) async {
    final s = server();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await open(tester, s, area: 'connections');
    await tapKey(tester, 'opds-enable');
    expect(find.text('https://grimoire.example/opds/v2/t1'), findsOneWidget);
    await tapKey(tester, 'opds-version');
    await tester.tap(find.text('v1 - all books (the original)').last);
    await tester.pumpAndSettle();
    expect(find.text('https://grimoire.example/opds/t1'), findsOneWidget);
    await tapKey(tester, 'opds-copy');
    expect(copied, 'https://grimoire.example/opds/t1');
    await tapKey(tester, 'opds-regenerate');
    expect(find.text('https://grimoire.example/opds/t2'), findsOneWidget);
    await tapKey(tester, 'opds-disable');
    await tapKey(tester, 'confirm');
    expect(s.account.opdsToken, isFalse);
    expect(find.byKey(const Key('opds-enable')), findsOneWidget);
  });

  testWidgets('API keys: made with levels and an expiry, shown once, edited, renewed, revoked', (
    tester,
  ) async {
    final s = server()
      ..uiSettings['api_keys_enabled'] = true
      ..uiSettings['mcp_enabled'] = true;
    await open(tester, s, area: 'connections');
    await tapKey(tester, 'key-create');
    await tapKey(tester, 'key-save');
    expect(find.text('Give the key a name.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('key-name')), 'Homepage');
    await tapKey(tester, 'key-expiry');
    await tester.tap(find.text('30 days').last);
    await tester.pumpAndSettle();
    // All permissions at Read, then Maps raised to Read and write.
    await tester.tap(
      find.descendant(of: find.byKey(const Key('level-*')), matching: find.text('Read')),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('perm-group-media')),
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('key-dialog-body')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapKey(tester, 'perm-group-media');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('level-maps')),
        matching: find.text('Read and write'),
      ),
    );
    await tester.pumpAndSettle();
    // Below the floor can't be picked.
    final noAccess = find.descendant(
      of: find.byKey(const Key('level-maps')),
      matching: find.text('No access'),
    );
    await tester.tap(noAccess);
    await tester.pumpAndSettle();
    await tapKey(tester, 'key-save');

    final made = writes(s).last;
    expect(made.$1, 'POST /api/api-keys');
    final body = (made.$2! as Map).cast<String, Object?>();
    expect(body['name'], 'Homepage');
    expect(body['permissions'], {'*': 'read', 'maps': 'write'});
    expect(DateTime.parse(body['expires_at']! as String).difference(DateTime.now()).inDays, 29);

    expect(find.byKey(const Key('key-reveal')), findsOneWidget);
    expect(find.text('gk_k1'), findsOneWidget);
    expect(
      find.text('curl -H "X-API-Key: gk_k1" https://grimoire.example/api/stats'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reveal-mcp')), findsOneWidget);
    await tapKey(tester, 'reveal-done');
    expect(find.textContaining('All permissions: Read · Maps: Read and write'), findsOneWidget);

    // An edit keeps the expiry unless it is changed.
    await tapKey(tester, 'key-edit-k1');
    await tester.enterText(find.byKey(const Key('key-name')), 'Dashboard');
    await tapKey(tester, 'key-save');
    final edit = writes(s).last;
    expect(edit.$1, 'PATCH /api/api-keys/k1');
    expect((edit.$2! as Map).containsKey('expires_at'), isFalse);
    expect((edit.$2! as Map)['name'], 'Dashboard');
    await tapKey(tester, 'key-edit-k1');
    await tapKey(tester, 'key-expiry');
    await tester.tap(find.text('Never expires').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'key-save');
    expect((writes(s).last.$2! as Map)['expires_at'], isNull);
    expect((writes(s).last.$2! as Map).containsKey('expires_at'), isTrue);

    await tapKey(tester, 'key-regenerate-k1');
    await tapKey(tester, 'confirm');
    expect(find.text('gk_k1_1'), findsOneWidget);
    await tapKey(tester, 'reveal-done');
    await tapKey(tester, 'key-revoke-k1');
    await tapKey(tester, 'confirm');
    expect(s.account.keys, isEmpty);
    expect(find.text('No API keys yet.'), findsOneWidget);
  });

  testWidgets('no API keys where the server or the account doesn\'t allow them', (tester) async {
    final s = server();
    await open(tester, s, area: 'connections');
    expect(find.byKey(const Key('section-api-keys')), findsNothing);
    expect(find.byKey(const Key('section-opds')), findsOneWidget);
  });

  testWidgets('search finds a section and opens its area', (tester) async {
    final s = server();
    await open(tester, s);
    await tester.enterText(find.byKey(const Key('settings-search')), 'kavita');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hit-opds')), findsOneWidget);
    expect(find.byKey(const Key('hit-profile')), findsNothing);
    await tapKey(tester, 'hit-opds');
    expect(find.byKey(const Key('section-opds')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('settings-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_people.dart';
import 'support/fakes.dart';
import 'support/settings_helpers.dart';

Finder inRow(String userId, Finder f) =>
    find.descendant(of: find.byKey(Key('user-$userId')), matching: f);

Future<void> openUser(WidgetTester tester, String id) => tapKey(tester, 'user-row-$id');

Future<void> pickMenu(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('People is the admin\'s alone, listed under Server and found by search', (
    tester,
  ) async {
    final player = server(role: 'player');
    await open(tester, player);
    expect(find.byKey(const Key('area-people')), findsNothing);
    expect(find.text('SERVER'), findsNothing);
    await tester.enterText(find.byKey(const Key('settings-search')), 'merge');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
    expect(player.requests.where((r) => r.url.path.startsWith('/api/users/')), isEmpty);
  });

  testWidgets('the users list: roles, permissions, activity, owned campaigns', (tester) async {
    final s = server()
      ..uiSettings['api_keys_enabled'] = true
      ..uiSettings['share_links_enabled'] = true;
    s.people.users['u2']!['api_keys_enabled'] = true;
    s.people.users['u3']!['oidc_linked'] = true;
    await open(tester, s);
    expect(find.text('SERVER'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('settings-search')), 'merge');
    await tester.pumpAndSettle();
    await tapKey(tester, 'hit-guests');
    expect(find.text('People'), findsWidgets);

    expect(find.text('3 users'), findsOneWidget);
    // In name order, the admin's own marked.
    final names = [
      for (final id in ['u1', 'u3', 'u2']) tester.getTopLeft(find.byKey(Key('user-$id'))).dy,
    ];
    expect(names, [...names]..sort());
    expect(inRow('u1', find.text('(you)')), findsOneWidget);
    expect(inRow('u1', find.text('gm@example.com')), findsOneWidget);
    expect(inRow('u1', find.text('ADMIN')), findsOneWidget);
    expect(inRow('u2', find.text('GM')), findsOneWidget);
    expect(inRow('u3', find.text('PLAYER')), findsOneWidget);
    expect(inRow('u3', find.text('OIDC')), findsOneWidget);
    // Admins always hold keys; a GM shares by role; rae has explicit off.
    expect(inRow('u1', find.text('API keys')), findsOneWidget);
    expect(inRow('u2', find.text('API keys')), findsOneWidget);
    expect(inRow('u2', find.text('Share links')), findsOneWidget);
    expect(inRow('u3', find.text('Share links')), findsNothing);
    expect(inRow('u3', find.text('Explicit')), findsNothing);
    expect(inRow('u3', find.text('API keys')), findsNothing);
    expect(inRow('u1', find.text('Never')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('user-active-u2'))).data, isNot('Never'));
    expect(inRow('u1', find.text('1')), findsOneWidget);

    // Nothing more is fetched until a row is opened.
    expect(s.requests.where((r) => r.url.path.contains('access-grants')), isEmpty);
    await openUser(tester, 'u2');
    expect(find.byKey(const Key('user-editor-u2')), findsOneWidget);
    expect(find.text('Library access grants'), findsOneWidget);
    // One editor at a time.
    await openUser(tester, 'u3');
    expect(find.byKey(const Key('user-editor-u2')), findsNothing);
    expect(find.byKey(const Key('user-editor-u3')), findsOneWidget);
    expect(find.textContaining('Only GMs can hold access grants'), findsOneWidget);
    await openUser(tester, 'u3');
    expect(find.byKey(const Key('user-editor-u3')), findsNothing);
  });

  testWidgets('adding a user checks the form, and sends only what was chosen', (tester) async {
    final s = server()..uiSettings['api_keys_enabled'] = true;
    await open(tester, s, area: 'people');
    await tapKey(tester, 'add-user');
    await tapKey(tester, 'add-user-save');
    expect(find.text('Give the account a username.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('new-username')), 'ava');
    await tester.enterText(find.byKey(const Key('new-password')), 'short');
    await tapKey(tester, 'add-user-save');
    expect(find.text('Password must be at least 8 characters.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('new-password')), 'long enough');
    await tester.enterText(find.byKey(const Key('new-email')), 'ava@example.com');
    await pickMenu(tester, 'role-picker', 'GM');
    await tapKey(tester, 'new-api-keys');
    await tapKey(tester, 'new-explicit');
    await tapKey(tester, 'add-user-save');

    expectWrote(s, 'POST /api/users', {
      'username': 'ava',
      'password': 'long enough',
      'role': 'gm',
      'email': 'ava@example.com',
      'allow_explicit': false,
      'campaign_access': true,
      'api_keys_enabled': true,
    });
    expect(find.byKey(const Key('add-user-dialog')), findsNothing);
    expect(find.text('Added ava.'), findsOneWidget);
    expect(find.text('4 users'), findsOneWidget);
    // Placed by name, before gm.
    expect(
      tester.getTopLeft(find.byKey(const Key('user-n1'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('user-u1'))).dy),
    );

    // A name already taken is the server's to refuse, and is shown.
    await tapKey(tester, 'add-user');
    await tester.enterText(find.byKey(const Key('new-username')), 'Sam');
    await tester.enterText(find.byKey(const Key('new-password')), 'long enough');
    await tapKey(tester, 'add-user-save');
    expect(find.text('Username already exists'), findsOneWidget);
  });

  testWidgets('with sign-in by OIDC only there is no password to give, and no keys to grant', (
    tester,
  ) async {
    final s = server()..passwordAuth = false;
    await open(tester, s, area: 'people');
    await tapKey(tester, 'add-user');
    expect(find.byKey(const Key('new-password')), findsNothing);
    expect(find.byKey(const Key('new-api-keys')), findsNothing);
    await tester.enterText(find.byKey(const Key('new-username')), 'ava');
    await tapKey(tester, 'add-user-save');
    expect(writes(s).last.$2, {
      'username': 'ava',
      'role': 'player',
      'allow_explicit': true,
      'campaign_access': true,
    });
    // Nor a password to set for anyone.
    await openUser(tester, 'u2');
    expect(find.byKey(const Key('set-password-u2')), findsNothing);
  });

  testWidgets('the editor changes role, permissions, email and password', (tester) async {
    final s = server()
      ..uiSettings['api_keys_enabled'] = true
      ..uiSettings['share_links_enabled'] = true;
    await open(tester, s, area: 'people');
    await openUser(tester, 'u3');

    await tapKey(tester, 'perm-campaigns-u3');
    expectWrote(s, 'PATCH /api/users/u3', {'campaign_access': false});
    expect(inRow('u3', find.text('Campaigns')), findsOneWidget, reason: 'only the editor says it');
    await tapKey(tester, 'perm-api-keys-u3');
    expect(writes(s).last.$2, {'api_keys_enabled': true});
    expect(inRow('u3', find.text('API keys')), findsNWidgets(2), reason: 'badge and toggle');
    await tapKey(tester, 'perm-explicit-u3');
    expect(writes(s).last.$2, {'allow_explicit': true});
    expect(find.text('Not allowed (from role)'), findsOneWidget);
    await pickMenu(tester, 'perm-share-links-u3', 'Allow');
    expect(writes(s).last.$2, {'share_links': 'allow'});
    expect(find.text('Allowed (set for this user)'), findsOneWidget);

    await pickMenu(tester, 'user-role-u3', 'GM');
    expect(writes(s).last.$2, {'role': 'gm'});
    expect(inRow('u3', find.text('GM')), findsWidgets);
    expect(find.textContaining("rae's role is now GM. They were signed out"), findsOneWidget);
    expect(find.text('Library access grants'), findsOneWidget);

    // Email: saved, refused when taken, cleared.
    await tester.enterText(find.byKey(const Key('user-email-u3')), 'GM@example.com');
    await tapKey(tester, 'user-email-save-u3');
    expect(writes(s).last.$2, {'email': 'GM@example.com'});
    expect(find.text('Email already in use'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('user-email-u3')), 'rae@example.com');
    await tapKey(tester, 'user-email-save-u3');
    expect(inRow('u3', find.text('rae@example.com')), findsNWidgets(2));
    expect(find.text('Email saved.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('user-email-u3')), '');
    await tapKey(tester, 'user-email-save-u3');
    expect(writes(s).last.$2, {'email': ''});
    expect(find.text('Email removed.'), findsOneWidget);
    expect(s.people.users['u3']!['email'], isNull);

    // Password: too short is caught here; a good one says what it did.
    await tapKey(tester, 'set-password-u3');
    await tester.enterText(find.byKey(const Key('new-password-u3')), 'short');
    await tapKey(tester, 'save-password-u3');
    expect(find.text('At least 8 characters.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('new-password-u3')), 'long enough');
    await tapKey(tester, 'save-password-u3');
    expect(writes(s).last.$2, {'password': 'long enough'});
    expect(find.textContaining('password is set, and they were signed out'), findsOneWidget);
    expect(find.byKey(const Key('new-password-u3')), findsNothing);
  });

  testWidgets('an admin can\'t change their own role, explicit setting or account here', (
    tester,
  ) async {
    final s = server()..uiSettings['api_keys_enabled'] = true;
    await open(tester, s, area: 'people');
    await openUser(tester, 'u1');
    final role = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const Key('user-role-u1')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(role.onChanged, isNull);
    expect(
      tester.widget<CheckboxListTile>(find.byKey(const Key('perm-explicit-u1'))).onChanged,
      isNull,
    );
    // Admins hold keys whatever the switch says.
    final keys = tester.widget<CheckboxListTile>(find.byKey(const Key('perm-api-keys-u1')));
    expect((keys.value, keys.onChanged), (true, null));
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('delete-user-u1'))).onPressed,
      isNull,
    );
    expect(find.byKey(const Key('set-password-u1')), findsNothing);
    expect(find.text('Library access grants'), findsNothing);
  });

  testWidgets('an unsaved email asks before Settings is left', (tester) async {
    final s = server();
    await open(tester, s, area: 'people');
    await openUser(tester, 'u2');
    await tester.enterText(find.byKey(const Key('user-email-u2')), 'sam@example.com');
    await tester.pump();
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    // Closing the row lets it go.
    await openUser(tester, 'u2');
    await tester.pump();
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
    expect(find.text('Change password'), findsOneWidget);
  });

  testWidgets('deleting a user says what goes with them', (tester) async {
    final s = server();
    s.people.users['u2']!['campaign_count'] = 2;
    await open(tester, s, area: 'people');
    await openUser(tester, 'u2');
    await tapKey(tester, 'delete-user-u2');
    expect(find.text('Delete sam?'), findsOneWidget);
    expect(
      find.textContaining('characters and armies and the 2 campaigns they run'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.people.users, contains('u2'));
    await tapKey(tester, 'delete-user-u2');
    await tapKey(tester, 'confirm');
    expectWrote(s, 'DELETE /api/users/u2', null);
    expect(find.byKey(const Key('user-u2')), findsNothing);
    expect(find.text('Deleted sam.'), findsOneWidget);
    expect(find.text('2 users'), findsOneWidget);
  });

  testWidgets('a GM is granted admin-only systems and books, and grants are revoked', (
    tester,
  ) async {
    final s = FakeGrimoire(
      systems: [
        {'id': 's1', 'name': 'Secret Rules', 'access_level': 'admin'},
        {'id': 's2', 'name': 'GM Toolkit', 'access_level': 'gm'},
        {'id': 's3', 'name': 'Open Game'},
      ],
    )..me = server().me;
    // Two pages of books, the admin-only one on the second.
    for (var i = 0; i < 600; i++) {
      s.people.books.add({
        'id': 'b$i',
        'title': 'Book $i',
        'effective_access_level': i == 555 ? 'admin' : (i == 3 ? 'gm' : ''),
      });
    }
    s.people.grants['old'] = {
      'id': 'old',
      'user_id': 'u2',
      'scope_type': 'system',
      'scope_id': 's2',
      'scope_name': 'GM Toolkit',
      'level': 'gm',
    };
    await open(tester, s, area: 'people');
    await openUser(tester, 'u2');
    // A grant made at the web's default level does nothing; it says so.
    expect(find.textContaining('no effect: GMs already see this level'), findsOneWidget);

    await tapKey(tester, 'grant-system');
    expect(find.byKey(const Key('grant-option-s1')), findsOneWidget);
    expect(find.byKey(const Key('grant-option-s2')), findsNothing);
    expect(find.byKey(const Key('grant-option-s3')), findsNothing);
    expect(tester.widget<FilledButton>(find.byKey(const Key('grant-save'))).onPressed, isNull);
    await tapKey(tester, 'grant-option-s1');
    await tapKey(tester, 'grant-save');
    expectWrote(s, 'POST /api/users/u2/access-grants', {
      'scope_type': 'system',
      'scope_id': 's1',
      'level': 'admin',
    });
    expect(find.text('sam can now see Secret Rules.'), findsOneWidget);
    expect(find.byKey(const Key('grant-gr1')), findsOneWidget);

    await tapKey(tester, 'grant-book');
    expect(find.byKey(const Key('grant-option-b555')), findsOneWidget);
    expect(find.byKey(const Key('grant-option-b3')), findsNothing);
    final pages = [
      for (final r in s.requests)
        if (r.url.path == '/api/books') r.url.queryParameters['offset'],
    ];
    expect(pages, ['0', '500']);
    await tester.enterText(find.byKey(const Key('grant-search')), 'nothing like it');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('grant-search')), '555');
    await tester.pumpAndSettle();
    await tapKey(tester, 'grant-option-b555');
    await tapKey(tester, 'grant-save');
    expect(writes(s).last.$2, {'scope_type': 'book', 'scope_id': 'b555', 'level': 'admin'});

    await tapKey(tester, 'revoke-grant-old');
    expectWrote(s, 'DELETE /api/users/u2/access-grants/old', null);
    expect(find.text('Revoked GM Toolkit.'), findsOneWidget);
    expect(find.byKey(const Key('grant-old')), findsNothing);

    // Changing a GM's role drops their grants: asked first.
    await pickMenu(tester, 'user-role-u2', 'Player');
    expect(find.textContaining('their 2 grants are removed'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.people.users['u2']!['role'], 'gm');
    expect(
      find.descendant(of: find.byKey(const Key('user-role-u2')), matching: find.text('GM')),
      findsOneWidget,
    );
    await pickMenu(tester, 'user-role-u2', 'Player');
    await tapKey(tester, 'confirm');
    expect(s.people.grants, isEmpty);
    expect(find.textContaining('Only GMs can hold access grants'), findsOneWidget);
  });

  testWidgets('a user\'s campaigns load only once asked for', (tester) async {
    final s = server();
    s.people.campaigns['u2'] = [
      {
        'id': 'c1',
        'name': 'Saltmarsh',
        'is_gm_campaign': true,
        'system_name': 'D&D 5e',
        'description': 'Smugglers.',
      },
    ];
    await open(tester, s, area: 'people');
    await openUser(tester, 'u2');
    bool fetched() => s.requests.any((r) => r.url.path.contains('/admin/by-user/'));
    expect(fetched(), isFalse);
    await tapKey(tester, 'user-campaigns-u2');
    expect(fetched(), isTrue);
    expect(find.text('Saltmarsh'), findsOneWidget);
    expect(find.text('D&D 5e'), findsOneWidget);
    expect(find.text('Smugglers.'), findsOneWidget);
    await openUser(tester, 'u3');
    await tapKey(tester, 'user-campaigns-u3');
    expect(find.text('No campaigns.'), findsOneWidget);
  });

  testWidgets('guests are listed by campaign or league, converted and deleted', (tester) async {
    final s = server();
    s.people
      ..addGuest('g1', 'Pip', campaign: 'Saltmarsh', invitedBy: 'sam')
      ..addGuest('g2', 'Moss', league: 'Kill Team', invitedBy: 'gm')
      ..addGuest('g3', 'Wren');
    await open(tester, s, area: 'people');
    Finder guest(String id, Finder f) =>
        find.descendant(of: find.byKey(Key('guest-$id')), matching: f);
    expect(guest('g1', find.text('Saltmarsh')), findsOneWidget);
    expect(guest('g2', find.text('Kill Team (league)')), findsOneWidget);
    expect(guest('g3', find.text('—')), findsNWidgets(2));

    await tapKey(tester, 'convert-guest-g1');
    await tapKey(tester, 'convert-save');
    expect(find.text('Give the account a username.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('convert-username')), 'sam');
    await tester.enterText(find.byKey(const Key('convert-password')), 'long enough');
    await tapKey(tester, 'convert-save');
    expect(find.text('Username already exists'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('convert-username')), 'pip');
    await pickMenu(tester, 'convert-role', 'GM');
    await tapKey(tester, 'convert-save');
    expectWrote(s, 'POST /api/users/g1/convert', {
      'username': 'pip',
      'password': 'long enough',
      'role': 'gm',
    });
    expect(find.byKey(const Key('guest-g1')), findsNothing);
    expect(find.byKey(const Key('user-g1')), findsOneWidget);
    expect(find.text('4 users'), findsOneWidget);
    expect(find.text('Pip is now pip, a permanent account.'), findsOneWidget);

    await tapKey(tester, 'delete-guest-g3');
    expect(find.text('Delete Wren?'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expectWrote(s, 'DELETE /api/users/g3', null);
    expect(find.byKey(const Key('guest-g3')), findsNothing);

    await tapKey(tester, 'delete-guest-g2');
    await tapKey(tester, 'confirm');
    expect(find.text('No guests yet.'), findsOneWidget);
  });

  testWidgets('guests merge into one of themselves, or into an existing account', (tester) async {
    final s = server();
    s.people
      ..addGuest('g1', 'Pip', campaign: 'Saltmarsh')
      ..addGuest('g2', 'Pip again', campaign: 'Hoard')
      ..addGuest('g3', 'Wren', campaign: 'Hoard');
    await open(tester, s, area: 'people');
    expect(find.byKey(const Key('merge-bar')), findsNothing);

    // One guest can only go into a permanent account.
    await tapKey(tester, 'select-guest-g3');
    expect(find.text('Merge this account into:'), findsOneWidget);
    await tapKey(tester, 'merge-target');
    expect(find.text('GUEST ACCOUNTS'), findsNothing);
    expect(find.text('EXISTING USERS'), findsOneWidget);
    await tester.tap(find.text('rae').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'merge');
    expect(find.text('Merge into rae?'), findsOneWidget);
    expect(
      find.textContaining("This guest's campaigns, notes and characters move to rae"),
      findsOneWidget,
    );
    await tapKey(tester, 'confirm');
    expectWrote(s, 'POST /api/users/u3/merge', {
      'source_ids': ['g3'],
    });
    expect(find.byKey(const Key('guest-g3')), findsNothing);
    expect(find.text('Merged a guest account into rae.'), findsOneWidget);
    expect(find.byKey(const Key('merge-bar')), findsNothing);

    // Two can also go into one of themselves, which is kept.
    await tapKey(tester, 'select-guest-g1');
    await tapKey(tester, 'select-guest-g2');
    expect(find.text('Merge 2 selected accounts into:'), findsOneWidget);
    await tapKey(tester, 'merge-target');
    expect(find.text('GUEST ACCOUNTS'), findsOneWidget);
    await tester.tap(find.text('Pip — Saltmarsh').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'merge');
    await tapKey(tester, 'confirm');
    expectWrote(s, 'POST /api/users/g1/merge', {
      'source_ids': ['g2'],
    });
    expect(find.byKey(const Key('guest-g1')), findsOneWidget);
    expect(find.byKey(const Key('guest-g2')), findsNothing);
  });

  testWidgets('a refused change is said, and the row keeps its old value', (tester) async {
    final s = server();
    // The only other admin: the server won't demote the last one.
    s.people.users['u1']!['role'] = 'player';
    s.people.users['u4'] = FakePeople.user('u4', 'zed', role: 'admin');
    await open(tester, s, area: 'people');
    await openUser(tester, 'u4');
    await pickMenu(tester, 'user-role-u4', 'Player');
    expect(find.text('Cannot demote the last admin'), findsOneWidget);
    expect(inRow('u4', find.text('ADMIN')), findsOneWidget);
    // The menu shows the saved role again, not the refused one.
    expect(
      find.descendant(of: find.byKey(const Key('user-role-u4')), matching: find.text('Admin')),
      findsOneWidget,
    );
  });
}

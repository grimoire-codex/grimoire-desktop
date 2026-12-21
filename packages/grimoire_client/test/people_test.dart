import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, Object?> userJson(
  String id, {
  String role = 'player',
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'username': id,
  'role': role,
  'allow_explicit': true,
  'campaign_access': true,
  'api_keys_enabled': false,
  'campaign_count': 0,
  'oidc_linked': false,
  ...extra,
};

UserOut user(String id, {String role = 'player', Map<String, Object?> extra = const {}}) =>
    UserOut.fromJson(userJson(id, role: role, extra: extra));

GuestAccountOut guest(String id, {String? campaign, String? league, String scope = 'ttrpg'}) =>
    GuestAccountOut.fromJson({
      'id': id,
      'display_name': id == 'nameless' ? null : 'Guest $id',
      'campaign_name': campaign,
      'league_name': league,
      'guest_scope': scope,
    });

void main() {
  test('roles and access levels are worded as on the web', () {
    expect([for (final r in accountRoles) roleLabel(r)], ['Player', 'GM', 'Admin']);
    expect(roleLabel(null), 'Player');
    expect(accessLevelLabel('gm'), 'GMs and admins only');
    expect(accessLevelLabel('admin'), 'Admins only');
    // GMs already see what is kept to GMs, so only admin-only is grantable.
    expect(grantable('admin'), isTrue);
    expect(grantable('gm'), isFalse);
    expect(grantable(''), isFalse);
    expect(grantable(null), isFalse);
  });

  test('permission badges follow the account and what the server allows', () {
    final player = user('p', extra: {'share_links_allowed': true});
    expect(permissionBadges(player, apiKeysOn: true, shareLinksOn: true), [
      'Campaigns',
      'Share links',
      'Explicit',
    ]);
    // Admins always hold keys; nobody does while keys are off on the server.
    final admin = user(
      'a',
      role: 'admin',
      extra: {'allow_explicit': false, 'campaign_access': false},
    );
    expect(permissionBadges(admin, apiKeysOn: true, shareLinksOn: false), ['API keys']);
    expect(permissionBadges(admin, apiKeysOn: false, shareLinksOn: false), isEmpty);
    expect(holdsApiKeys(user('k', extra: {'api_keys_enabled': true})), isTrue);
    expect(holdsApiKeys(player), isFalse);
  });

  test('the share-link line says what it comes to and why', () {
    expect(
      shareLinksStatus(user('a', extra: {'share_links_allowed': true})),
      'Allowed (from role)',
    );
    expect(
      shareLinksStatus(user('b', extra: {'share_links_source': 'user'})),
      'Not allowed (set for this user)',
    );
    expect(
      shareLinksStatus(user('c', extra: {'share_links_source': 'disabled'})),
      'Not allowed (turned off on this server)',
    );
  });

  test('an update keeps what it does not answer, and clears a removed email', () {
    final before = user(
      'u',
      extra: {
        'email': 'old@example.com',
        'campaign_count': 3,
        'last_active_at': '2026-12-01T10:00:00',
      },
    );
    final after = withUpdate(
      before,
      UserUpdateResponse.fromJson({
        'id': 'u',
        'username': 'u',
        'email': null,
        'role': 'gm',
        'allow_explicit': false,
        'campaign_access': true,
        'api_keys_enabled': true,
      }),
    );
    expect(after.role, 'gm');
    expect(after.email, isNull);
    expect(after.allowExplicit, isFalse);
    expect(after.apiKeysEnabled, isTrue);
    expect(after.campaignCount, 3);
    expect(after.lastActiveAt, '2026-12-01T10:00:00');
  });

  test('activity reads as the web words it, and fades with age', () {
    final now = DateTime.utc(2026, 12, 21, 12);
    String ago(Duration d) => timeAgo(now.subtract(d), now);
    expect(ago(const Duration(seconds: 20)), 'just now');
    expect(timeAgo(now.add(const Duration(minutes: 5)), now), 'just now');
    expect(ago(const Duration(minutes: 1)), '1 minute ago');
    expect(ago(const Duration(minutes: 5)), '5 minutes ago');
    expect(ago(const Duration(hours: 1)), '1 hour ago');
    expect(ago(const Duration(hours: 3)), '3 hours ago');
    expect(ago(const Duration(days: 1)), 'yesterday');
    expect(ago(const Duration(days: 4)), '4 days ago');
    expect(ago(const Duration(days: 31)), 'last month');
    expect(ago(const Duration(days: 95)), '3 months ago');
    expect(ago(const Duration(days: 365)), 'last year');
    expect(ago(const Duration(days: 800)), '2 years ago');

    expect(recency(null, now), Recency.never);
    expect(recency(now.subtract(const Duration(hours: 3)), now), Recency.day);
    expect(recency(now.subtract(const Duration(days: 3)), now), Recency.month);
    expect(recency(now.subtract(const Duration(days: 40)), now), Recency.older);

    expect(utcTime('2026-12-21T10:00:00'), DateTime.utc(2026, 12, 21, 10));
    expect(utcTime('2026-12-21T10:00:00+01:00'), DateTime.utc(2026, 12, 21, 9));
    expect(utcTime(''), isNull);
  });

  test('guests are placed by campaign or league, and merged without the target', () {
    expect(guestPlace(guest('1', campaign: 'Saltmarsh')), 'Saltmarsh');
    expect(guestPlace(guest('2', league: 'Kill Team', scope: 'wargame')), 'Kill Team (league)');
    expect(guestPlace(guest('3', scope: 'wargame')), isNull);
    expect(guestPlace(guest('4')), isNull);
    expect(guestAccountName(guest('5')), 'Guest 5');
    expect(guestAccountName(guest('nameless')), 'nameless');

    expect(mergeSources(['a', 'b', 'c'], 'b'), ['a', 'c']);
    expect(mergeSources(['a'], 'u1'), ['a']);

    final guests = [guest('a'), guest('b'), guest('c')];
    final users = [user('u1')];
    final one = mergeTargets(guests, {'a'}, users);
    expect(one.guests, isEmpty, reason: 'one guest can only go into a permanent account');
    expect(one.users.single.id, 'u1');
    final two = mergeTargets(guests, {'a', 'c'}, users);
    expect([for (final g in two.guests) g.id], ['a', 'c']);
  });

  test('people calls reach the server as the web sends them', () async {
    final sent = <http.Request>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        sent.add(r);
        final p = r.url.path;
        if (p == '/api/users' && r.method == 'GET') return _json([userJson('u1')]);
        if (p == '/api/users' || p.endsWith('/convert')) return _json(userJson('u2'), 201);
        if (p == '/api/users/guests') {
          return _json([
            {'id': 'g1', 'guest_scope': 'ttrpg'},
          ]);
        }
        if (p.endsWith('/merge')) {
          return _json({
            'id': 'u1',
            'merged_ids': ['g1'],
            'memberships_moved': 1,
          });
        }
        if (p.endsWith('/access-grants') && r.method == 'GET') return _json([]);
        if (p.contains('/access-grants') && r.method == 'POST') {
          return _json({
            'id': 'gr1',
            'user_id': 'u1',
            'scope_type': 'book',
            'scope_id': 'b1',
            'scope_name': 'Book',
            'level': 'admin',
          }, 201);
        }
        if (p.startsWith('/api/campaigns/admin/by-user/')) {
          return _json([
            {'id': 'c1', 'name': 'Saltmarsh', 'is_gm_campaign': true},
          ]);
        }
        if (r.method == 'PATCH') {
          return _json({...userJson('u1'), 'email': null});
        }
        return http.Response('', 204);
      }),
    );
    expect((await client.users()).single.id, 'u1');
    await client.createUser(const UserCreate(username: 'sam', role: 'gm', campaignAccess: true));
    await client.updateUser('u1', const UserUpdate(email: ''));
    await client.deleteUser('u1');
    expect((await client.guestAccounts()).single.id, 'g1');
    await client.convertGuest('g1', const GuestConvert(username: 'sam', role: 'player'));
    expect((await client.mergeGuests('u1', ['g1', 'g2'])).membershipsMoved, 1);
    expect(await client.accessGrants('u1'), isEmpty);
    await client.grantAccess(
      'u1',
      const AccessGrantCreate(scopeType: 'book', scopeId: 'b1', level: 'admin'),
    );
    await client.revokeAccessGrant('u1', 'gr1');
    expect((await client.userCampaigns('u1')).single.name, 'Saltmarsh');

    final calls = [for (final r in sent) '${r.method} ${r.url.path}'];
    expect(calls, [
      'GET /api/users',
      'POST /api/users',
      'PATCH /api/users/u1',
      'DELETE /api/users/u1',
      'GET /api/users/guests',
      'POST /api/users/g1/convert',
      'POST /api/users/u1/merge',
      'GET /api/users/u1/access-grants',
      'POST /api/users/u1/access-grants',
      'DELETE /api/users/u1/access-grants/gr1',
      'GET /api/campaigns/admin/by-user/u1',
    ]);
    Object? body(int i) => jsonDecode(sent[i].body);
    // Unset fields stay out; an empty email is sent, because it clears one.
    expect(body(1), {'username': 'sam', 'role': 'gm', 'campaign_access': true});
    expect(body(2), {'email': ''});
    expect(body(5), {'username': 'sam', 'role': 'player'});
    expect(body(6), {
      'source_ids': ['g1', 'g2'],
    });
    expect(body(8), {'scope_type': 'book', 'scope_id': 'b1', 'level': 'admin'});
  });

  test('restricted books are gathered from every page of the library', () async {
    final offsets = <String?>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        offsets.add(r.url.queryParameters['offset']);
        final offset = int.parse(r.url.queryParameters['offset']!);
        expect(r.url.queryParameters['limit'], '500');
        final all = [
          for (var i = 0; i < 1203; i++)
            {'id': 'b$i', 'title': 'Book $i', 'effective_access_level': i % 400 == 7 ? 'gm' : ''},
        ];
        return _json({'books': all.skip(offset).take(500).toList(), 'total': all.length});
      }),
    );
    expect([for (final b in await client.restrictedBooks()) b.id], ['b7', 'b407', 'b807']);
    expect(offsets, ['0', '500', '1000']);
  });
}

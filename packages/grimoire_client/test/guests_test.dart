import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, {int status = 200, Map<String, String>? headers}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json', ...?headers},
    );

Map<String, Object?> _guest(String id, {String? nickname, String code = 'ABCDE12345'}) => {
  'id': id,
  'user_id': 'user-$id',
  'nickname': nickname,
  'guest_code': code,
  'status': 'accepted',
  'character_name': null,
  'has_art': false,
  'has_sheet': false,
  'has_token': false,
};

void main() {
  group('parseGuestInvite', () {
    test('a bare code is cleaned the way the server compares it', () {
      expect(parseGuestInvite('  abcde-12345 '), (server: null, code: 'ABCDE12345'));
      expect(parseGuestInvite('ABCDE 12345'), (server: null, code: 'ABCDE12345'));
    });

    test('nothing to read is null', () {
      expect(parseGuestInvite(''), isNull);
      expect(parseGuestInvite('   '), isNull);
      expect(parseGuestInvite(' - '), isNull);
    });

    test('an invite link gives the server and the code', () {
      final invite = parseGuestInvite('https://grimoire.example/guest?code=abcde12345');
      expect(invite?.code, 'ABCDE12345');
      expect(invite?.server, Uri.parse('https://grimoire.example'));
    });

    test('a server under a sub-path keeps it', () {
      final invite = parseGuestInvite('https://example.org:8443/rpg/guest/?code=X1');
      expect(invite?.server, Uri.parse('https://example.org:8443/rpg'));
      expect(invite?.code, 'X1');
    });

    test('a link pasted without its scheme gets one', () {
      expect(
        parseGuestInvite('grimoire.example/guest?code=x1')?.server,
        Uri.parse('https://grimoire.example'),
      );
      expect(
        parseGuestInvite('localhost:9481/guest?code=x1')?.server,
        Uri.parse('http://localhost:9481'),
      );
    });

    test('a link with no code is not an invite', () {
      expect(parseGuestInvite('https://grimoire.example/guest'), isNull);
      expect(parseGuestInvite('https://grimoire.example/guest?code='), isNull);
      expect(parseGuestInvite('grimoire.example?x=1'), isNull);
    });

    test('a link that is not http(s) keeps the code but names no server', () {
      final invite = parseGuestInvite('ftp://grimoire.example/guest?code=x1');
      expect(invite?.code, 'X1');
      expect(invite?.server, isNull);
    });

    test('isGuestInviteLink tells a link from a code or an address', () {
      expect(isGuestInviteLink('https://g.example/guest?code=AB'), isTrue);
      expect(isGuestInviteLink('g.example/guest?code=AB'), isTrue);
      expect(isGuestInviteLink('ABCDE12345'), isFalse);
      expect(isGuestInviteLink('grimoire.example'), isFalse);
      expect(isGuestInviteLink('https://grimoire.example'), isFalse);
    });
  });

  test('guestName falls back to Guest, and the list sorts by name then code', () {
    final guests = [
      GuestOut.fromJson(_guest('1', nickname: 'zed')),
      GuestOut.fromJson(_guest('2', nickname: '  ', code: 'BBB')),
      GuestOut.fromJson(_guest('3', nickname: 'Ash')),
      GuestOut.fromJson(_guest('4', code: 'AAA')),
    ];
    expect(guestName(guests[1]), 'Guest');
    expect([for (final g in sortedGuests(guests)) g.id], ['3', '4', '2', '1']);
  });

  group('rights', () {
    CampaignRights rights({
      String owner = 'me',
      bool group = true,
      String role = 'gm',
      bool locked = false,
      bool? access,
    }) => CampaignRights(
      CampaignOut.fromJson({
        'id': 'c1',
        'name': 'Hoard',
        'owner_id': owner,
        'is_gm_campaign': group,
        'locked': locked,
        'members': <Object?>[],
      }),
      userId: 'me',
      role: role,
      campaignAccess: access,
    );

    test('the owner of a group campaign looks after its guests', () {
      expect(rights().canManageGuests, isTrue);
      expect(rights().canAddGuests, isTrue);
      expect(rights(role: 'admin').canAddGuests, isTrue);
    });

    test('an owner made a player keeps their guests but adds no more', () {
      final r = rights(role: 'player');
      expect(r.canManageGuests, isTrue);
      expect(r.canAddGuests, isFalse);
    });

    test('nobody else, and no personal, locked or self-disabled campaign', () {
      expect(rights(owner: 'other').canManageGuests, isFalse);
      expect(rights(group: false).canManageGuests, isFalse);
      expect(rights(locked: true).canManageGuests, isFalse);
      expect(rights(access: false).canManageGuests, isFalse);
      expect(rights(group: false).canAddGuests, isFalse);
    });
  });

  group('client', () {
    late List<http.Request> sent;
    late GrimoireClient client;
    final changes = <Credentials>[];

    setUp(() {
      sent = [];
      changes.clear();
      client = GrimoireClient(
        baseUrl: Uri.parse('https://grimoire.example'),
        credentials: const Credentials(accessToken: 't'),
        userAgent: 'test',
        onCredentialsChanged: changes.add,
        httpClient: MockClient((r) async {
          sent.add(r);
          final path = r.url.path;
          if (path == '/api/auth/guest-login') {
            return _json(
              {
                'token': 'guest-access',
                'user': {
                  'id': 'g1',
                  'username': 'guest_ab',
                  'role': 'guest',
                  'guest_scope': 'ttrpg',
                },
                'campaign_id': 'c1',
              },
              headers: {'set-cookie': 'grimoire_refresh=guest-refresh; Path=/api/auth; HttpOnly'},
            );
          }
          if (r.method == 'GET' && path.endsWith('/guests')) {
            return _json([_guest('m1', nickname: 'Robin')]);
          }
          if (path.endsWith('/share-template')) {
            return _json({
              'code': 'ABCDE12345',
              'link': 'https://grimoire.example/guest?code=ABCDE12345',
              'message': 'Hi Robin',
              'mailto_url': 'mailto:?subject=x',
              'discord_message': 'Hi Robin',
            });
          }
          if (r.method == 'DELETE') return http.Response('', 204);
          return _json(_guest('m1', nickname: 'Robin', code: 'NEWCODE123'), status: 201);
        }),
      );
    });

    test('guest sign-in keeps the token pair and says which campaign', () async {
      final login = await client.guestLogin('ABCDE12345');
      expect(sent.single.url.path, '/api/auth/guest-login');
      expect(jsonDecode(sent.single.body), {'code': 'ABCDE12345'});
      expect(sent.single.headers.containsKey('Authorization'), isFalse);
      expect(login.campaignId, 'c1');
      expect(login.user.role, 'guest');
      expect(
        client.credentials,
        const Credentials(accessToken: 'guest-access', refreshToken: 'guest-refresh'),
      );
      expect(changes, [client.credentials]);
    });

    test('managing guests', () async {
      final guests = await client.campaignGuests('c 1');
      final made = await client.createGuest('c1', 'Robin');
      await client.regenerateGuestCode('c1', 'm1');
      final share = await client.guestShareTemplate('c1', 'm1');
      await client.removeGuest('c1', 'm1');
      expect(guests.single.nickname, 'Robin');
      expect(made.guestCode, 'NEWCODE123');
      expect(share.link, endsWith('code=ABCDE12345'));
      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        [
          'GET /api/campaigns/c%201/guests',
          'POST /api/campaigns/c1/guests',
          'POST /api/campaigns/c1/guests/m1/regenerate',
          'GET /api/campaigns/c1/guests/m1/share-template',
          'DELETE /api/campaigns/c1/guests/m1',
        ],
      );
      expect(jsonDecode(sent[1].body), {'nickname': 'Robin'});
    });
  });
}

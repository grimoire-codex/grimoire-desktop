import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, Object?> _campaignJson(
  String id, {
  String owner = 'gm',
  bool group = true,
  bool archived = false,
  bool locked = false,
  bool ownerAccess = true,
  String? invitation,
  String? accessed,
  List<Map<String, Object?>> members = const [],
}) => {
  'id': id,
  'name': id,
  'owner_id': owner,
  'owner_display_name': owner,
  'is_gm_campaign': group,
  'system_display_name': '',
  'has_schedule': false,
  'has_banner': false,
  'resource_group_order': <String>[],
  'is_archived': archived,
  'locked': locked,
  'owner_has_campaign_access': ownerAccess,
  'members': members,
  'created_at': '2026-01-01',
  'updated_at': '2026-01-01',
  'last_accessed_at': ?accessed,
  'invitation_status': ?invitation,
};

CampaignOut _campaign(
  String id, {
  String owner = 'gm',
  bool group = true,
  bool archived = false,
  bool locked = false,
  bool ownerAccess = true,
  String? invitation,
  String? accessed,
  List<Map<String, Object?>> members = const [],
}) => CampaignOut.fromJson(
  _campaignJson(
    id,
    owner: owner,
    group: group,
    archived: archived,
    locked: locked,
    ownerAccess: ownerAccess,
    invitation: invitation,
    accessed: accessed,
    members: members,
  ),
);

Map<String, Object?> _member(
  String userId, {
  String status = 'accepted',
  bool owner = false,
  bool guest = false,
  String? id,
}) => {
  'user_id': userId,
  'username': userId,
  'status': status,
  'is_owner': owner,
  'is_guest': guest,
  'id': ?(owner ? null : (id ?? 'm-$userId')),
};

CharacterSummary _character(
  String id,
  String userId, {
  String status = 'active',
  String? campaign,
}) => CharacterSummary.fromJson({
  'id': id,
  'name': id,
  'user_id': userId,
  'owner_name': userId,
  'status': status,
  'owned': userId == 'me',
  'campaign_id': ?campaign,
});

void main() {
  group('groupCampaigns', () {
    test('splits invitations, running, joined, personal and archived', () {
      final groups = groupCampaigns([
        _campaign('invite', owner: 'gm', invitation: 'invited'),
        _campaign('run-old', owner: 'me', accessed: '2026-01-01'),
        _campaign('run-new', owner: 'me', accessed: '2026-03-01'),
        _campaign('solo', owner: 'me', group: false),
        _campaign('table', owner: 'gm'),
        _campaign('done', owner: 'me', archived: true),
      ], 'me');
      expect(groups.invitations.map((c) => c.id), ['invite']);
      expect(groups.running.map((c) => c.id), ['run-new', 'run-old'], reason: 'last opened first');
      expect(groups.joined.map((c) => c.id), ['table']);
      expect(groups.personal.map((c) => c.id), ['solo']);
      expect(groups.archived.map((c) => c.id), ['done']);
    });

    test('counts joined players, not the GM or open invitations', () {
      final c = _campaign(
        'c',
        members: [
          _member('gm', owner: true),
          _member('a'),
          _member('b', status: 'invited'),
        ],
      );
      expect(acceptedPlayers(c), 1);
    });
  });

  group('CampaignRights', () {
    final members = [
      _member('gm', owner: true),
      _member('p1'),
      _member('p2', status: 'invited'),
      _member('g1', guest: true),
    ];

    test('the owner manages, and invites only as a GM or admin', () {
      final c = _campaign('c', owner: 'gm', members: members);
      final gm = CampaignRights(c, userId: 'gm', role: 'gm');
      expect(gm.canManage, isTrue);
      expect(gm.canAddPeople, isTrue);
      expect(gm.canLeave, isFalse, reason: 'owners delete instead');
      expect(CampaignRights(c, userId: 'gm', role: 'player').canAddPeople, isFalse);
      expect(
        CampaignRights(
          _campaign('s', owner: 'gm', group: false),
          userId: 'gm',
          role: 'gm',
        ).canAddPeople,
        isFalse,
        reason: 'a personal campaign has no invitations',
      );
    });

    test('a joined player can leave and bring a character; an invitee cannot', () {
      final c = _campaign('c', members: members);
      final player = CampaignRights(c, userId: 'p1', role: 'player');
      expect(player.canManage, isFalse);
      expect(player.canLeave, isTrue);
      expect(player.canAddCharacter, isTrue);
      final invitee = CampaignRights(c, userId: 'p2', role: 'player');
      expect(invitee.canLeave, isFalse);
      expect(invitee.canAddCharacter, isFalse);
    });

    test('an admin looking in is not the owner', () {
      final admin = CampaignRights(
        _campaign('c', members: members),
        userId: 'admin',
        role: 'admin',
      );
      expect(admin.isOwner, isFalse);
      expect(admin.canManage, isFalse);
      expect(admin.canAddCharacter, isFalse);
    });

    test('archived: read-only, but the owner can still unarchive and a player still leave', () {
      // The server reports an archived campaign as locked.
      final c = _campaign('c', archived: true, locked: true, members: members);
      final gm = CampaignRights(c, userId: 'gm', role: 'gm');
      expect(gm.canManage, isFalse);
      expect(gm.canArchive, isTrue);
      expect(gm.canAddCharacter, isFalse);
      expect(gm.readOnlyNotice, contains('archived'));
      expect(CampaignRights(c, userId: 'p1').canLeave, isTrue);
    });

    test('locked by the owner losing access: nothing but leaving', () {
      final c = _campaign('c', locked: true, ownerAccess: false, members: members);
      final gm = CampaignRights(c, userId: 'gm', role: 'gm');
      expect(gm.canManage, isFalse);
      expect(gm.canArchive, isFalse);
      expect(gm.readOnlyNotice, contains("owner's campaign access"));
      final player = CampaignRights(c, userId: 'p1');
      expect(player.canLeave, isTrue);
      expect(player.canRename(c.members[1]), isFalse);
    });

    test('the owner whose own access is off is told so', () {
      final gm = CampaignRights(
        _campaign('c', members: members),
        userId: 'gm',
        role: 'gm',
        campaignAccess: false,
      );
      expect(gm.canManage, isFalse);
      expect(gm.readOnlyNotice, contains('Your campaign access'));
    });

    test('member rows: renaming, art and removal', () {
      final c = _campaign('c', members: members);
      final gm = CampaignRights(c, userId: 'gm', role: 'gm');
      final p1 = CampaignRights(c, userId: 'p1');
      final owner = c.members[0];
      final player = c.members[1];
      expect(gm.canRename(player), isTrue);
      expect(gm.canRename(owner), isFalse, reason: 'the GM row has no character');
      expect(p1.canRename(player), isTrue);
      expect(p1.canRename(c.members[2]), isFalse);
      expect(gm.canEditMedia(player), isTrue);
      expect(gm.canEditMedia(owner), isFalse);
      expect(p1.canEditMedia(player), isTrue);
      expect(gm.canRemove(player), isTrue);
      expect(gm.canRemove(owner), isFalse);
      expect(p1.canRemove(c.members[2]), isFalse);
    });

    test('the roster keeps the GM apart from players and guests', () {
      final roster = campaignRoster(_campaign('c', members: members));
      expect(roster.gm!.userId, 'gm');
      expect(roster.players.map((m) => m.userId), ['p1', 'p2']);
      expect(roster.guests.map((m) => m.userId), ['g1']);
    });
  });

  group('characters', () {
    test('grouped GM first, then the viewer, then by name; the fallen apart', () {
      final groups = groupCharactersByOwner(
        [
          _character('Zed', 'zoe'),
          _character('Bo', 'me'),
          _character('Ann', 'me'),
          _character('Old', 'me', status: 'dead'),
          _character('NPC', 'gm'),
          _character('Al', 'abe'),
        ],
        gmId: 'gm',
        viewerId: 'me',
      );
      expect(groups.map((g) => g.userId), ['gm', 'me', 'abe', 'zoe']);
      expect(groups[0].isGm, isTrue);
      expect(groups[1].active.map((c) => c.name), ['Ann', 'Bo']);
      expect(groups[1].inactive.map((c) => c.name), ['Old']);
    });

    test('attachable: only your own, not already here, playing ones first', () {
      final list = attachableCharacters([
        _character('Dead', 'me', status: 'dead'),
        _character('Here', 'me', campaign: 'c'),
        _character('Theirs', 'abe'),
        _character('Free', 'me'),
        _character('Elsewhere', 'me', campaign: 'other'),
      ], 'c');
      expect(list.map((c) => c.name), ['Free', 'Elsewhere', 'Dead']);
    });
  });

  group('systems', () {
    test('containers are not playable', () {
      final systems = [
        SystemSummary.fromJson({'id': 'dnd', 'name': 'D&D', 'container_kind': 'parent'}),
        SystemSummary.fromJson({'id': '5e', 'name': 'D&D 5e'}),
      ];
      expect(playableSystems(systems).map((s) => s.id), ['5e']);
    });

    test('a choice clears the field it does not use', () {
      expect(systemFields(const NoSystem()), (systemId: '', systemName: ''));
      expect(systemFields(const LibrarySystem('5e')), (systemId: '5e', systemName: ''));
      expect(systemFields(const TypedSystem(' Homebrew ')), (systemId: '', systemName: 'Homebrew'));
      expect(systemChoiceOf(null), isA<NoSystem>());
      final typed = systemChoiceOf(
        CampaignOut.fromJson({..._campaignJson('c'), 'system_name': 'Homebrew'}),
      );
      expect((typed as TypedSystem).name, 'Homebrew');
    });
  });

  group('client', () {
    late List<http.Request> sent;
    late GrimoireClient client;

    setUp(() {
      sent = [];
      client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          if (r.url.path.endsWith('/eligible-members')) {
            return _json([
              {'id': 'u1', 'username': 'sam', 'already_invited': false, 'campaign_access': true},
            ]);
          }
          if (r.url.path.contains('/members/')) {
            return _json({'user_id': 'u1', 'status': 'accepted'});
          }
          if (r.url.path.endsWith('/invite')) return _json({'user_id': 'u1', 'status': 'invited'});
          if (r.url.path.endsWith('/focus')) return _json({'banner_focus_y': 30});
          return _json(_campaignJson('c1'));
        }),
      );
    });

    test('create leaves unset fields out', () async {
      await client.createCampaign(const CampaignCreate(name: 'Hoard', isGmCampaign: true));
      expect(sent.single.url.path, '/api/campaigns');
      expect(jsonDecode(sent.single.body), {
        'name': 'Hoard',
        'description': '',
        'gm_title': 'Game Master',
        'is_gm_campaign': true,
      });
    });

    test('an edit sends only what it changes, with empty strings to clear', () async {
      await client.updateCampaign(
        'c1',
        const CampaignUpdate(name: 'New', systemId: '', systemName: ''),
      );
      expect(sent.single.method, 'PATCH');
      expect(jsonDecode(sent.single.body), {'name': 'New', 'system_id': '', 'system_name': ''});
    });

    test('lifecycle and members', () async {
      await client.archiveCampaign('c1', archived: true);
      await client.convertCampaignToGroup('c1');
      await client.inviteToCampaign('c1', 'u1');
      await client.updateCampaignMember('c1', 'u1', status: 'accepted');
      await client.updateCampaignMember('c1', 'u1', characterName: 'Ash');
      await client.removeCampaignMember('c1', 'u1');
      await client.deleteCampaign('c1');
      final eligible = await client.eligibleCampaignMembers('c1');
      final focus = await client.setCampaignBannerFocus('c1', 30);
      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        [
          'PUT /api/campaigns/c1/archive',
          'POST /api/campaigns/c1/convert-to-group',
          'POST /api/campaigns/c1/invite',
          'PATCH /api/campaigns/c1/members/u1',
          'PATCH /api/campaigns/c1/members/u1',
          'DELETE /api/campaigns/c1/members/u1',
          'DELETE /api/campaigns/c1',
          'GET /api/campaigns/c1/eligible-members',
          'PUT /api/campaigns/c1/banner/focus',
        ],
      );
      expect(jsonDecode(sent[0].body), {'archived': true});
      expect(jsonDecode(sent[2].body), {'user_id': 'u1'});
      expect(jsonDecode(sent[3].body), {'status': 'accepted'});
      expect(jsonDecode(sent[4].body), {'character_name': 'Ash'});
      expect(jsonDecode(sent[8].body), {'focus_y': 30});
      expect(eligible.single.username, 'sam');
      expect(focus.bannerFocusY, 30);
    });

    test('systems can include container children', () async {
      await client.systems(includeChildren: true);
      expect(sent.single.url.queryParameters['include_children'], 'true');
    });
  });
}

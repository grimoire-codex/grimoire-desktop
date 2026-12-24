import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/widgets/pick_image.dart';

import 'support/fakes.dart';

Map<String, Object?> character(
  String id,
  String name, {
  required String userId,
  String? campaignId,
  String status = 'active',
  String owner = 'gm',
}) => {
  'id': id,
  'name': name,
  'schema_ref': 'cairn',
  'schema_name': 'Cairn',
  'user_id': userId,
  'owner_name': owner,
  'owned': userId == 'u1',
  'status': status,
  'campaign_id': campaignId,
  'data': <String, Object?>{},
  'editable': true,
};

Future<void> openCampaigns(WidgetTester tester, FakeGrimoire s, {PickImage? pickImage}) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(
    testApp(store: store, servers: {'home.example': s}, pickImage: pickImage),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
}

Future<void> confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('confirm')));
  await tester.pumpAndSettle();
}

/// The last campaign write: its method and path, and its JSON body.
void expectWrite(FakeGrimoire s, String call, Map<String, Object?> body) {
  expect(s.campaignWrites.last.$1, call);
  expect(s.campaignWrites.last.$2, body);
}

const banner = Upload([1, 2, 3], filename: 'map.png', contentType: 'image/png');

void main() {
  testWidgets('the list groups invitations, your tables, joined and personal campaigns', (
    tester,
  ) async {
    final s = FakeGrimoire()
      ..campaigns.addAll([
        FakeGrimoire.campaign(
          'inv',
          name: 'Curse of Ash',
          owner: 'u9',
          ownerName: 'Rae',
          invitation: 'invited',
        ),
        FakeGrimoire.campaign(
          'run',
          name: 'Tomb of Dust',
          players: [
            FakeGrimoire.player('p1'),
            FakeGrimoire.player('p2', status: 'invited'),
          ],
        ),
        FakeGrimoire.campaign('join', name: 'Iron Coast', owner: 'u9', ownerName: 'Rae'),
        FakeGrimoire.campaign('solo', name: 'Solo notes', group: false),
        FakeGrimoire.campaign('old', name: 'Old war', archived: true),
      ]);
    await openCampaigns(tester, s);

    expect(find.text('Invitations'), findsOneWidget);
    expect(find.text('Campaigns you run'), findsOneWidget);
    expect(find.text('Campaigns you joined'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Personal campaigns'), 200);
    expect(find.text('Personal campaigns'), findsOneWidget);
    expect(find.text('1 player'), findsOneWidget, reason: 'the invitee is not counted');
    expect(find.text('GM: Rae'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Solo notes'), 200);
    expect(find.text('Old war'), findsNothing, reason: 'archived ones wait for the toggle');

    await tester.tap(find.byKey(const Key('show-archived')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Old war'), 200);
    expect(find.text('Old war'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Invitations'), -200);

    await tester.tap(find.byKey(const Key('accept-inv')));
    await tester.pumpAndSettle();
    expectWrite(s, 'PATCH /api/campaigns/inv/members/u1', {'status': 'accepted'});
    expect(find.text('Invitations'), findsNothing);
    expect(find.text('Curse of Ash'), findsOneWidget, reason: 'now among the joined');
  });

  testWidgets('declining an invitation drops it from the list', (tester) async {
    final s = FakeGrimoire()
      ..campaigns.add(
        FakeGrimoire.campaign('inv', name: 'Curse of Ash', owner: 'u9', invitation: 'invited'),
      );
    await openCampaigns(tester, s);
    await tester.tap(find.byKey(const Key('decline-inv')));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$2, {'status': 'declined'});
    expect(find.text('Curse of Ash'), findsNothing);
    expect(find.text('No campaigns yet'), findsOneWidget);
  });

  testWidgets('a new group campaign: system, banner, resources, then its page', (tester) async {
    final s = FakeGrimoire(
      systems: [
        {'id': 'dnd', 'name': 'D&D', 'container_kind': 'parent'},
        {'id': '5e', 'name': 'D&D 5e'},
        {'id': 'cairn', 'name': 'Cairn'},
      ],
    );
    s.library.addAll([
      {
        'resource_type': 'book',
        'resource_id': 'phb',
        'name': "Player's Handbook",
        // A core book by its category, whatever its folder is called.
        'subtitle': 'D&D 5e/Core Rules',
        'system_id': '5e',
        'core': true,
      },
      {
        'resource_type': 'book',
        'resource_id': 'tomb',
        'name': 'Tomb of Annihilation',
        'subtitle': 'D&D 5e/adventures',
        'system_id': '5e',
      },
      {
        'resource_type': 'book',
        'resource_id': 'cairn-core',
        'name': 'Cairn',
        'subtitle': 'Cairn/core',
        'system_id': 'cairn',
      },
      {'resource_type': 'map', 'resource_id': 'm1', 'name': 'crypt.png', 'subtitle': 'Dungeons'},
    ]);
    await openCampaigns(tester, s, pickImage: () async => banner);
    await tester.tap(find.byKey(const Key('new-campaign')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('campaign-next')));
    await tester.pumpAndSettle();
    expect(find.text('Give the campaign a name.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('campaign-name')), 'Tomb of Dust');
    await tester.enterText(find.byKey(const Key('campaign-description')), 'A **grim** crawl.');
    await tester.tap(find.byKey(const Key('campaign-system')));
    await tester.pumpAndSettle();
    expect(find.text('D&D').hitTestable(), findsNothing, reason: 'a container is not playable');
    await tester.tap(find.text('D&D 5e').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-banner')));
    await tester.pumpAndSettle();
    expect(find.text('map.png'), findsOneWidget);
    await tester.tap(find.byKey(const Key('campaign-group')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('campaign-gm-title')), findsOneWidget);
    await tester.tap(find.byKey(const Key('campaign-next')));
    await tester.pumpAndSettle();

    // The resources step: only the system's books, its core book ticked.
    expect(find.text('Picked (1)'), findsOneWidget);
    expect(find.text('Cairn (1)'), findsNothing, reason: 'books of other systems are left out');
    await tester.tap(find.byKey(const Key('folder-D&D 5e')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-D&D 5e/adventures')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-book-tomb')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('picker-type-map')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('picker-search')), 'crypt');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-map-m1')));
    await tester.pumpAndSettle();
    // A group campaign's picks say who sees them.
    await tester.tap(find.byKey(const Key('picked-vis-map:m1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GM only').last);
    await tester.pumpAndSettle();
    // Back keeps the details and the picks.
    await tester.tap(find.byKey(const Key('campaign-back')));
    await tester.pumpAndSettle();
    expect(find.text('Tomb of Dust'), findsOneWidget);
    await tester.tap(find.byKey(const Key('campaign-next')));
    await tester.pumpAndSettle();
    expect(find.text('Picked (3)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('campaign-save')));
    await tester.pumpAndSettle();

    final created = s.campaignWrites.first;
    expect(created.$1, 'POST /api/campaigns');
    expect(created.$2, {
      'name': 'Tomb of Dust',
      'description': 'A **grim** crawl.',
      'gm_title': 'Game Master',
      'is_gm_campaign': true,
      'system_id': '5e',
      'resources': [
        {'resource_id': 'phb', 'resource_type': 'book', 'visibility': 'public'},
        {'resource_id': 'tomb', 'resource_type': 'book', 'visibility': 'public'},
        {'resource_id': 'm1', 'resource_type': 'map', 'visibility': 'gm'},
      ],
    });
    expect(s.campaignWrites[1].$1, 'POST /api/campaigns/new1/banner');
    // Its page: the description drawn as markdown, and a group's roster.
    expect(find.text('Tomb of Dust'), findsOneWidget);
    expect(find.text('A grim crawl.', findRichText: true), findsOneWidget);
    expect(find.textContaining('Group campaign', findRichText: true), findsOneWidget);
    expect(find.byKey(const Key('campaign-banner-image')), findsOneWidget);
    expect(find.text('PLAYERS (0)'), findsOneWidget);
    // It starts with what was picked.
    expect(find.text("Player's Handbook"), findsOneWidget);
    expect(find.text('crypt.png'), findsOneWidget);
  });

  testWidgets('a player without GM rights makes only personal campaigns', (tester) async {
    final s = FakeGrimoire()
      ..me = {'id': 'u1', 'username': 'sam', 'role': 'player', 'campaign_access': true};
    await openCampaigns(tester, s);
    await tester.tap(find.byKey(const Key('new-campaign')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('campaign-group')), findsNothing);
  });

  testWidgets('campaign access turned off: no New campaign', (tester) async {
    final s = FakeGrimoire()..me = {'id': 'u1', 'username': 'sam', 'campaign_access': false};
    await openCampaigns(tester, s);
    expect(find.byKey(const Key('new-campaign')), findsNothing);
    expect(find.text('Campaign access is off'), findsOneWidget);
  });

  testWidgets('the GM edits, archives and unarchives their campaign', (tester) async {
    final s = FakeGrimoire()
      ..campaigns.add(
        FakeGrimoire.campaign('k1', name: 'Tomb of Dust')
          ..['system_id'] = '5e'
          ..['system_display_name'] = 'D&D 5e',
      );
    await openCampaigns(tester, s);
    await tester.tap(find.text('Tomb of Dust'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('campaign-system-link')), findsOneWidget);
    expect(find.byKey(const Key('campaign-leave')), findsNothing, reason: 'owners delete instead');

    await tester.tap(find.byKey(const Key('campaign-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campaign-name')), 'Tomb of Ash');
    await tester.tap(find.byKey(const Key('campaign-system')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-save')));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$1, 'PATCH /api/campaigns/k1');
    final edit = s.campaignWrites.last.$2! as Map;
    expect(edit['name'], 'Tomb of Ash');
    expect((edit['system_id'], edit['system_name']), ('', ''), reason: 'clears the system');
    expect(find.text('Tomb of Ash'), findsOneWidget);

    await tester.tap(find.byKey(const Key('campaign-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-archive')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expectWrite(s, 'PUT /api/campaigns/k1/archive', {'archived': true});
    expect(find.byKey(const Key('read-only-notice')), findsOneWidget);
    expect(find.byKey(const Key('campaign-edit')), findsNothing, reason: 'archived is read-only');

    await tester.tap(find.byKey(const Key('campaign-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unarchive'));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$2, {'archived': false});
    expect(find.byKey(const Key('read-only-notice')), findsNothing);
  });

  testWidgets('a personal campaign becomes a group one; deleting asks first', (tester) async {
    final s = FakeGrimoire()
      ..campaigns.add(FakeGrimoire.campaign('k1', name: 'Solo', group: false));
    await openCampaigns(tester, s);
    await tester.tap(find.text('Solo'));
    await tester.pumpAndSettle();
    expect(find.text('Personal campaign'), findsWidgets);
    expect(find.text('PLAYERS (0)'), findsNothing, reason: 'a personal campaign has no roster');

    await tester.tap(find.byKey(const Key('campaign-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-convert')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/k1/convert-to-group');
    expect(find.text('PLAYERS (0)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('campaign-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.campaigns, hasLength(1));

    await tester.tap(find.byKey(const Key('campaign-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-delete')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expect(s.campaignWrites.last.$1, 'DELETE /api/campaigns/k1');
    expect(find.text('No campaigns yet'), findsOneWidget);
  });

  testWidgets('the GM invites, names a character, adds art and removes a player', (tester) async {
    final s = FakeGrimoire()
      ..campaigns.add(
        FakeGrimoire.campaign('k1', name: 'Tomb of Dust', players: [FakeGrimoire.player('sam')]),
      )
      ..eligible.addAll([
        {'id': 'sam', 'username': 'sam', 'already_invited': true, 'campaign_access': true},
        {
          'id': 'ana',
          'username': 'ana',
          'role': 'player',
          'already_invited': false,
          'campaign_access': true,
        },
        {'id': 'bo', 'username': 'bo', 'already_invited': false, 'campaign_access': false},
      ]);
    await openCampaigns(tester, s, pickImage: () async => banner);
    await tester.tap(find.text('Tomb of Dust'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('remove-u1')), findsNothing, reason: 'not the GM themselves');

    await tester.tap(find.byKey(const Key('invite-players')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eligible-sam')), findsNothing, reason: 'already invited');
    final bo = tester.widget<OutlinedButton>(find.byKey(const Key('invite-bo')));
    expect(bo.onPressed, isNull, reason: 'campaign access is off');
    await tester.tap(find.byKey(const Key('invite-ana')));
    await tester.pumpAndSettle();
    expectWrite(s, 'POST /api/campaigns/k1/invite', {'user_id': 'ana'});
    expect(find.text('Everyone has been invited already.'), findsNothing);
    expect(find.byKey(const Key('eligible-ana')), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('PLAYERS (2)'), findsOneWidget);
    expect(find.text('Invited'), findsOneWidget);

    await tester.tap(find.byKey(const Key('rename-sam')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('character-name')), ' Ilse ');
    await tester.tap(find.byKey(const Key('character-name-save')));
    await tester.pumpAndSettle();
    expectWrite(s, 'PATCH /api/campaigns/k1/members/sam', {'character_name': 'Ilse'});
    expect(find.text('Ilse'), findsOneWidget);

    await tester.tap(find.byKey(const Key('art-sam')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add art…'));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/k1/members/m-sam/art');

    await tester.tap(find.byKey(const Key('remove-sam')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expect(s.campaignWrites.last.$1, 'DELETE /api/campaigns/k1/members/sam');
    expect(find.text('Ilse'), findsNothing);
  });

  testWidgets('a player sees the table, names their own character, and leaves', (tester) async {
    final s = FakeGrimoire()
      ..me = {'id': 'u1', 'username': 'me', 'role': 'player', 'campaign_access': true}
      ..campaigns.add(
        FakeGrimoire.campaign(
          'k1',
          name: 'Iron Coast',
          owner: 'u9',
          ownerName: 'Rae',
          players: [
            FakeGrimoire.player('u1'),
            FakeGrimoire.player('ana', character: 'Wren'),
          ],
        ),
      );
    await openCampaigns(tester, s);
    await tester.tap(find.text('Iron Coast'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('campaign-edit')), findsNothing);
    expect(find.byKey(const Key('invite-players')), findsNothing);
    expect(find.byKey(const Key('rename-u1')), findsOneWidget);
    expect(find.byKey(const Key('rename-ana')), findsNothing);
    expect(find.byKey(const Key('remove-ana')), findsNothing);
    expect(find.text('(you)'), findsWidgets);

    await tester.tap(find.byKey(const Key('campaign-leave')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expect(s.campaignWrites.last.$1, 'DELETE /api/campaigns/k1/members/u1');
    expect(find.text('Campaigns you joined'), findsNothing);
  });

  testWidgets('characters group under their players; bring one of yours to the table', (
    tester,
  ) async {
    final s = FakeGrimoire()
      ..sheets['cairn'] = jsonDecode(
        File('test/fixtures/sheets/cairn.json').readAsStringSync(),
      ) as Map<String, Object?>
      ..campaigns.addAll([
        FakeGrimoire.campaign('k1', name: 'Tomb of Dust', players: [FakeGrimoire.player('sam')]),
        FakeGrimoire.campaign('k2', name: 'Other'),
      ])
      ..characters.addAll({
        'a': character('a', 'Sam hero', userId: 'sam', owner: 'Sam', campaignId: 'k1'),
        'b': character(
          'b',
          'Fallen',
          userId: 'sam',
          owner: 'Sam',
          campaignId: 'k1',
          status: 'dead',
        ),
        'c': character('c', 'Goblin boss', userId: 'u1', campaignId: 'k1'),
        'd': character('d', 'Spare', userId: 'u1', campaignId: 'k2'),
      });
    await openCampaigns(tester, s);
    // Tall enough to show the characters below the members and schedule.
    tester.view.physicalSize = const Size(1400, 1600);
    await tester.tap(find.text('Tomb of Dust'));
    await tester.pumpAndSettle();

    final groups = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('character-group-'),
    );
    expect(
      [for (final e in groups.evaluate()) (e.widget.key! as ValueKey<String>).value],
      ['character-group-u1', 'character-group-sam'],
      reason: "the GM's sheets first",
    );
    expect(find.text('Fallen'), findsNothing);
    await tester.tap(find.byKey(const Key('past-sam')));
    await tester.pumpAndSettle();
    expect(find.text('Fallen'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-character')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attach-c')), findsNothing, reason: 'already here');
    expect(find.byKey(const Key('attach-a')), findsNothing, reason: "not the GM's");
    await tester.tap(find.byKey(const Key('attach-d')));
    await tester.pumpAndSettle();
    expect(s.characterPuts.last, {'campaign_id': 'k1'});
    expect(find.byKey(const Key('campaign-character-d')), findsOneWidget);

    await tester.tap(find.byKey(const Key('campaign-character-d')));
    await tester.pumpAndSettle();
    expect(find.text('Spare'), findsWidgets, reason: 'opens the sheet');
  });

  testWidgets('the GM sets a banner and its focus', (tester) async {
    final s = FakeGrimoire()..campaigns.add(FakeGrimoire.campaign('k1', name: 'Tomb of Dust'));
    await openCampaigns(tester, s, pickImage: () async => banner);
    await tester.tap(find.text('Tomb of Dust'));
    await tester.pumpAndSettle();
    expect(find.text('Add a banner'), findsOneWidget);

    await tester.tap(find.byKey(const Key('banner-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('banner-upload')));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/k1/banner');
    await tester.drag(find.byKey(const Key('banner-focus')), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expectWrite(s, 'PUT /api/campaigns/k1/banner/focus', {'focus_y': 0});
    await tester.tap(find.byKey(const Key('banner-remove')));
    await tester.pumpAndSettle();
    expect(s.campaignWrites.last.$1, 'DELETE /api/campaigns/k1/banner');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Add a banner'), findsOneWidget);
  });

  testWidgets('a player looking at an archived campaign sees why it is read-only', (tester) async {
    final s = FakeGrimoire()
      ..me = {'id': 'u1', 'username': 'me', 'role': 'player', 'campaign_access': true}
      ..campaigns.add(
        FakeGrimoire.campaign(
          'k1',
          name: 'Old war',
          owner: 'u9',
          archived: true,
          players: [FakeGrimoire.player('u1')],
        ),
      );
    await openCampaigns(tester, s);
    await tester.tap(find.byKey(const Key('show-archived')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Old war'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('read-only-notice')), findsOneWidget);
    expect(find.byKey(const Key('rename-u1')), findsNothing);
    expect(find.byKey(const Key('add-character')), findsNothing);
    expect(find.byKey(const Key('campaign-leave')), findsOneWidget, reason: 'leaving stays open');
  });
}

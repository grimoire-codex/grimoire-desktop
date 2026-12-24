import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> sheet(String id) =>
    jsonDecode(File('test/fixtures/sheets/$id.json').readAsStringSync()) as Map<String, Object?>;

Map<String, Object?> character({
  bool owned = true,
  bool editable = true,
  String? campaignId,
  String? campaignName,
  bool hasGm = false,
  String status = 'active',
  List<Map<String, Object?>> candidates = const [],
}) => {
  'id': 'c1',
  'name': 'Ilse',
  'schema_ref': 'cairn',
  'schema_name': 'Cairn',
  'data': <String, Object?>{},
  'editable': editable,
  'owned': owned,
  'owner_name': owned ? 'gm' : 'Sam',
  'status': status,
  'campaign_id': campaignId,
  'campaign_name': campaignName,
  'campaign_has_gm': hasGm,
  'transfer_candidates': candidates,
};

FakeGrimoire server(Map<String, Object?> c) => FakeGrimoire()
  ..sheets['cairn'] = sheet('cairn')
  ..characters['c1'] = c
  ..campaigns.addAll([
    {'id': 'k1', 'name': 'Tomb of Dust', 'has_gm': true},
    {'id': 'k2', 'name': 'My notes'},
    {'id': 'k3', 'name': 'Invited game', 'invitation_status': 'invited'},
  ]);

Future<void> openCharacter(WidgetTester tester, FakeGrimoire s) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Characters'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ilse'));
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String key, String option) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('move a character into a campaign, let its GM edit, and mark it dead', (
    tester,
  ) async {
    final s = server(character());
    await openCharacter(tester, s);
    expect(find.byKey(const Key('gm-can-edit')), findsNothing, reason: 'no campaign, no GM');

    await tester.tap(find.byKey(const Key('placement-campaign')));
    await tester.pumpAndSettle();
    expect(find.text('Invited game'), findsNothing, reason: 'not joined yet');
    await tester.tap(find.text('Tomb of Dust').last);
    await tester.pumpAndSettle();
    expect(s.characterPuts.last, {'campaign_id': 'k1'});
    expect(find.text('Let the GM edit'), findsOneWidget);

    await tester.tap(find.byKey(const Key('gm-can-edit')));
    await tester.pumpAndSettle();
    expect(s.characterPuts.last, {'gm_can_edit': true});
    expect(tester.widget<Checkbox>(find.byKey(const Key('gm-can-edit'))).value, isTrue);

    await choose(tester, 'placement-status', 'Dead');
    expect(s.characterPuts.last, {'status': 'dead'});

    // Moving on switches GM editing off again, and a campaign with no GM has none to let in.
    await choose(tester, 'placement-campaign', 'My notes');
    expect(s.characterPuts.last, {'campaign_id': 'k2'});
    expect(s.characters['c1']!['gm_can_edit'], isFalse);
    expect(find.byKey(const Key('gm-can-edit')), findsNothing);

    await choose(tester, 'placement-campaign', 'No campaign');
    expect(s.characterPuts.last, {'campaign_id': ''});
    expect(s.characters['c1']!['campaign_id'], isNull);
  });

  testWidgets('an edit waiting to save goes before the move', (tester) async {
    final s = server(character());
    await openCharacter(tester, s);
    await tester.enterText(find.byType(TextField).first, 'Ilse the Bold');
    // Quicker than the save's wait, so the edit is still waiting at the move.
    await tester.tap(find.byKey(const Key('placement-campaign')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.characterPuts, isEmpty);
    await tester.tap(find.text('Tomb of Dust').last);
    await tester.pumpAndSettle();
    expect(s.characterPuts, hasLength(2));
    expect(s.characterPuts.first['data'], isNotNull);
    expect(s.characterPuts.last, {'campaign_id': 'k1'});
  });

  testWidgets("an archived campaign the character is in still shows as its campaign", (
    tester,
  ) async {
    final s = server(character(campaignId: 'old', campaignName: 'Done and dusted'));
    await openCharacter(tester, s);
    expect(find.text('Done and dusted'), findsOneWidget);
  });

  testWidgets("someone else's character shows where it is played, without controls", (
    tester,
  ) async {
    final s = server(
      character(
        owned: false,
        editable: false,
        campaignId: 'k1',
        campaignName: 'Tomb of Dust',
        status: 'retired',
      ),
    );
    await openCharacter(tester, s);
    expect(find.byKey(const Key('placement-campaign')), findsNothing);
    expect(find.byKey(const Key('placement-status')), findsNothing);
    expect(find.text('Tomb of Dust'), findsWidgets);
    expect(find.text('Retired'), findsOneWidget);
    expect(find.text('played by Sam'), findsOneWidget);
    expect(find.text("A player's character - you can edit it as GM"), findsNothing);
  });

  testWidgets('a GM editing a player\'s character is told so', (tester) async {
    final s = server(character(owned: false, campaignId: 'k1', campaignName: 'Tomb of Dust'));
    await openCharacter(tester, s);
    expect(find.text("A player's character - you can edit it as GM"), findsOneWidget);
    expect(find.byKey(const Key('placement-campaign')), findsNothing);
  });

  testWidgets('give a character to a player at your table', (tester) async {
    final s = server(
      character(
        campaignId: 'k1',
        campaignName: 'Tomb of Dust',
        hasGm: false,
        candidates: [
          {'user_id': 'u2', 'name': 'Sam'},
          {'user_id': 'u3', 'name': 'Alex'},
        ],
      ),
    );
    await openCharacter(tester, s);
    await tester.tap(find.byKey(const Key('give-to-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('give-u2')));
    await tester.pumpAndSettle();
    expect(find.text('Give Ilse to Sam?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.requests.where((r) => r.url.path.endsWith('/transfer')), isEmpty);

    await tester.tap(find.byKey(const Key('give-to-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('give-u2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('give-confirm')));
    await tester.pumpAndSettle();
    final sent = s.requests.where((r) => r.url.path == '/api/characters/c1/transfer').single;
    expect(jsonDecode(sent.body), {'user_id': 'u2'});
    // Theirs now; the GM keeps editing it.
    expect(find.text('played by Sam'), findsOneWidget);
    expect(find.text("A player's character - you can edit it as GM"), findsOneWidget);
    expect(find.byKey(const Key('give-to-player')), findsNothing);
    expect(find.byKey(const Key('placement-campaign')), findsNothing);
  });

  testWidgets('a new character can start in a campaign', (tester) async {
    final s = server(character());
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Characters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New character'));
    await tester.pumpAndSettle();
    await choose(tester, 'new-character-sheet', 'Cairn');
    await choose(tester, 'new-character-campaign', 'Tomb of Dust');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    final created = s.requests.lastWhere(
      (r) => r.method == 'POST' && r.url.path == '/api/characters',
    );
    expect(jsonDecode(created.body), containsPair('campaign_id', 'k1'));
  });

  testWidgets('the list names the campaign and a status other than active', (tester) async {
    final s = server(character(campaignId: 'k1', campaignName: 'Tomb of Dust', status: 'dead'));
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Characters'));
    await tester.pumpAndSettle();
    expect(find.text('Cairn · Tomb of Dust · Dead'), findsOneWidget);
  });
}

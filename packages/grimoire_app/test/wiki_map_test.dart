import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/fakes.dart';

/// Campaign c1 run by u1 with player p1: a note, and a map page "Coast"
/// showing library map m1 with three pins.
FakeGrimoire table({bool group = true}) {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign(
        'c1',
        name: 'Fridays',
        group: group,
        players: [if (group) FakeGrimoire.player('p1')],
      ),
    )
    ..mapImages.add('m1');
  s.wiki.maps['m1'] = 'coast.png';
  s.wiki.add('c1', 'Keep', id: 'keep', body: 'A keep.', icon: 'castle');
  final coast = s.wiki.add(
    'c1',
    'Coast',
    id: 'coast',
    pageType: 'map',
    mapId: 'm1',
    body: 'Windy.',
    sortOrder: 1,
  );
  s.wiki
    ..pin(coast, x: 0.2, y: 0.3, label: 'Gate', target: 'keep')
    ..pin(coast, x: 0.8, y: 0.7, label: 'Ruins')
    ..pin(coast, x: 0.2, y: 0.8, label: 'Hoard', visibility: 'gm');
  s.resources['c1'] = [
    {
      'id': 'r1',
      'resource_type': 'map',
      'resource_id': 'm1',
      'name': 'coast.png',
      'visibility': 'public',
      'sort_order': 0,
    },
    {
      'id': 'r2',
      'resource_type': 'map',
      'resource_id': 'm2',
      'name': 'dungeon.pdf',
      'visibility': 'public',
      'sort_order': 1,
    },
    {
      'id': 'r3',
      'resource_type': 'file',
      'resource_id': 'f9',
      'name': 'harbor.png',
      'is_image': true,
      'visibility': 'public',
      'sort_order': 2,
    },
  ];
  s.files['f9'] = ('harbor.png', FakeGrimoire.png);
  s.wiki.images['f9'] = 'harbor.png';
  return s;
}

const picked = Upload([1, 2, 3], filename: 'cove.png', contentType: 'image/png');

Future<void> open(WidgetTester tester, FakeGrimoire s, {String? note}) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      noteDrafts: MemoryNoteDraftStore(),
      pickImage: () async => picked,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('campaign-c1')));
  await tester.pumpAndSettle();
  await tapKey(tester, 'campaign-notes');
  if (note != null) await openMap(tester, 'wiki-row-$note');
}

Finder get mapPicture =>
    find.descendant(of: find.byKey(const Key('map-canvas')), matching: find.byType(RawImage));

/// Taps [key], which opens a map, and waits for it to draw.
Future<void> openMap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await drawn(tester);
}

/// Waits for the map's picture to decode, which happens outside fake time.
/// Another map's may still be up, so it is over once nothing moves: a picture
/// on its way has a spinner.
Future<void> drawn(WidgetTester tester) async {
  var still = 0;
  for (var i = 0; i < 200 && still < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
    still = tester.binding.hasScheduledFrame ? 0 : still + 1;
  }
  expect(still, 3, reason: 'the map is still loading');
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

List<(String, Object?)> pinWrites(FakeGrimoire s) => [
  for (final w in s.campaignWrites)
    if (w.$1.contains('/pins')) w,
];

Map<String, Object?> body(Object? b) => (b! as Map).cast();

Map<String, Object?> pinNamed(FakeGrimoire s, String label) =>
    (s.wiki.page('coast')!['pins']! as List).cast<Map<String, Object?>>().firstWhere(
      (p) => p['label'] == label,
    );

/// The middle of the map's picture, and a point at fractions of it.
Offset onMap(WidgetTester tester, double x, double y) {
  final rect = tester.getRect(mapPicture);
  return Offset(rect.left + rect.width * x, rect.top + rect.height * y);
}

void main() {
  testWidgets('a map page shows its map and pins; a pin opens its note', (tester) async {
    final s = table();
    await open(tester, s, note: 'coast');

    expect(find.byKey(const Key('map-canvas')), findsOneWidget);
    final gate = pinNamed(s, 'Gate')['id'];
    final ruins = pinNamed(s, 'Ruins')['id'];
    final hoard = pinNamed(s, 'Hoard')['id'];
    for (final id in [gate, ruins, hoard]) {
      expect(find.byKey(Key('pin-$id')), findsOneWidget);
      expect(find.byKey(Key('pin-row-$id')), findsOneWidget);
    }
    // Pins sit on their spots of the picture.
    expect(
      (tester.getCenter(find.byKey(Key('pin-$gate'))) - onMap(tester, 0.2, 0.3)).distance,
      lessThan(1),
    );
    expect(
      find.descendant(of: find.byKey(Key('pin-row-$hoard')), matching: find.text('GM only')),
      findsOneWidget,
    );
    expect(find.textContaining('(not linked)'), findsNWidgets(2));
    expect(find.text('Windy.', skipOffstage: false), findsOneWidget);
    // Map pages carry a map in the tree, a note its own icon.
    expect(
      find.descendant(
        of: find.byKey(const Key('wiki-row-coast')),
        matching: find.byIcon(Icons.map_outlined),
      ),
      findsOneWidget,
    );

    // Zooming keeps pins on their spots and one size.
    await tapKey(tester, 'map-zoom-in');
    await tapKey(tester, 'map-zoom-in');
    final zoomed = tester.getRect(mapPicture);
    final at = tester.getCenter(find.byKey(Key('pin-$ruins')));
    expect(tester.getSize(find.byKey(Key('pin-$ruins'))), const Size(30, 30));
    // The picture's rect on screen includes the zoom.
    final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), closeTo(1.96, 0.01));
    expect(zoomed.width, greaterThan(1000));
    final expected = Offset(zoomed.left + zoomed.width * 0.8, zoomed.top + zoomed.height * 0.7);
    expect((at - expected).distance, lessThan(1));
    await tapKey(tester, 'map-zoom-reset');
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), 1);

    // Reading, a linked pin opens its note.
    await tester.tap(find.byKey(Key('pin-$gate')));
    await tester.pumpAndSettle();
    expect(find.text('A keep.'), findsOneWidget);
    expect(find.byKey(const Key('backlink-coast')), findsOneWidget);
    expect(find.text('Pinned on Coast'), findsOneWidget);

    // And from the list.
    await openMap(tester, 'wiki-row-coast');
    await tapKey(tester, 'pin-open-$gate');
    expect(find.text('A keep.'), findsOneWidget);
  });

  testWidgets('a player sees no GM-only pins and edits nothing they may not', (tester) async {
    final s = table();
    s.me = {'id': 'p1', 'username': 'p1', 'role': 'player', 'campaign_access': true};
    s.wiki.page('coast')!['can_edit'] = false;
    await open(tester, s, note: 'coast');
    expect(find.byKey(Key('pin-${pinNamed(s, 'Gate')['id']}')), findsOneWidget);
    expect(find.byKey(Key('pin-${pinNamed(s, 'Hoard')['id']}')), findsNothing);
    expect(find.text('GM only'), findsNothing);
    expect(find.byKey(const Key('map-edit-pins')), findsNothing);
    expect(find.byKey(const Key('map-replace')), findsNothing);
  });

  testWidgets('pins are added, linked, moved, nudged, edited and deleted', (tester) async {
    final s = table();
    await open(tester, s, note: 'coast');
    await tapKey(tester, 'map-edit-pins');
    expect(find.byKey(const Key('map-add-pin')), findsOneWidget);

    // A click on the map places a new pin there.
    await tester.tapAt(onMap(tester, 0.5, 0.25));
    await tester.pumpAndSettle();
    expect(find.text('New pin'), findsOneWidget);
    expect(find.byKey(const Key('pin-__new_pin__')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pin-label')), 'Tower');
    await tester.enterText(find.byKey(const Key('pin-target')), 'Wizard Tower');
    await tester.pumpAndSettle();
    expect(find.text('Saving makes a new note called “Wizard Tower”.'), findsOneWidget);
    await tapKey(tester, 'pin-gm');
    await tapKey(tester, 'pin-save');
    final made = pinWrites(s).last;
    expect(made.$1, 'POST /api/campaigns/c1/wiki/coast/pins');
    final sent = body(made.$2);
    expect(sent['x'] as double, closeTo(0.5, 0.01));
    expect(sent['y'] as double, closeTo(0.25, 0.01));
    expect(sent['label'], 'Tower');
    expect(sent['target_title'], 'Wizard Tower');
    expect(sent.containsKey('target_page_id'), isFalse);
    expect(sent['visibility'], 'gm');
    expect(find.text('Added Tower.'), findsOneWidget);
    expect(find.byKey(const Key('pin-editor')), findsNothing);
    // The pin made a GM-only note, which the tree lists.
    final tower = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'Wizard Tower');
    expect(tower['visibility'], 'gm');
    expect(find.byKey(Key('wiki-row-${tower['id']}')), findsOneWidget);

    // A title typed in any case links the note that has it.
    final ruins = pinNamed(s, 'Ruins')['id']! as String;
    await tapKey(tester, 'pin-$ruins');
    expect(find.text('Edit pin'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pin-target')), 'kee');
    await tester.pumpAndSettle();
    await tapKey(tester, 'pin-target-keep');
    expect(find.text('Opens this note.'), findsOneWidget);
    await tapKey(tester, 'pin-icon');
    await tester.enterText(find.byKey(const Key('icon-search')), 'skull');
    await tester.pumpAndSettle();
    await tapKey(tester, 'icon-skull');
    await tapKey(tester, 'pin-save');
    final edit = body(pinWrites(s).last.$2);
    expect(pinWrites(s).last.$1, 'PATCH /api/campaigns/c1/wiki/coast/pins/$ruins');
    expect(edit['target_page_id'], 'keep');
    expect(edit['icon'], 'skull');
    expect(edit['visibility'], 'page');
    expect(edit.containsKey('target_title'), isFalse);

    // Dragging a pin moves it.
    final gate = pinNamed(s, 'Gate')['id']! as String;
    await tester.drag(
      find.byKey(Key('pin-$gate')),
      const Offset(60, 30),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    final moved = body(pinWrites(s).last.$2);
    expect(pinWrites(s).last.$1, 'PATCH /api/campaigns/c1/wiki/coast/pins/$gate');
    final rect = tester.getRect(mapPicture);
    expect(moved['x'] as double, closeTo(0.2 + 60 / rect.width, 0.01));
    expect(moved['y'] as double, closeTo(0.3 + 30 / rect.height, 0.01));
    expect(moved.keys, unorderedEquals(['x', 'y']));
    expect(find.text('Moved Gate.'), findsOneWidget);

    // From the keyboard: arrows nudge it, and it's saved once focus leaves.
    final writes = pinWrites(s).length;
    Focus.of(
      tester.element(
        find.descendant(of: find.byKey(Key('pin-$gate')), matching: find.byType(Center)).first,
      ),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(pinWrites(s).length, writes);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    final nudged = body(pinWrites(s).last.$2);
    expect(nudged['x'] as double, closeTo((moved['x'] as double) - 0.02, 0.001));
    expect(nudged['y'] as double, closeTo((moved['y'] as double) - 0.05, 0.001));

    // Clearing its note unlinks a pin.
    await tapKey(tester, 'pin-edit-$gate');
    await tester.enterText(find.byKey(const Key('pin-target')), '');
    await tester.pumpAndSettle();
    expect(find.text('Leave empty for a pin that opens nothing.'), findsOneWidget);
    await tapKey(tester, 'pin-save');
    expect(body(pinWrites(s).last.$2)['target_page_id'], '');
    expect(
      find.descendant(
        of: find.byKey(Key('pin-row-$gate')),
        matching: find.textContaining('not linked'),
      ),
      findsOneWidget,
    );

    // Deleting.
    await tapKey(tester, 'pin-edit-$gate');
    await tapKey(tester, 'pin-delete');
    expect(pinWrites(s).last.$1, 'DELETE /api/campaigns/c1/wiki/coast/pins/$gate');
    expect(find.byKey(Key('pin-$gate')), findsNothing);
    expect(find.text('Deleted Gate.'), findsOneWidget);

    // Cancel leaves a new pin unplaced.
    final count = pinWrites(s).length;
    await tapKey(tester, 'map-add-pin');
    expect(find.byKey(const Key('pin-__new_pin__')), findsOneWidget);
    await tapKey(tester, 'pin-cancel');
    expect(find.byKey(const Key('pin-__new_pin__')), findsNothing);
    expect(pinWrites(s).length, count);
  });

  testWidgets('a refused pin keeps its form open with the reason', (tester) async {
    final s = table();
    await open(tester, s, note: 'coast');
    await tapKey(tester, 'map-edit-pins');
    // Edited elsewhere meanwhile: the page no longer allows it.
    s.wiki.page('coast')!['can_edit'] = false;
    await tapKey(tester, 'map-add-pin');
    await tapKey(tester, 'pin-save');
    expect(find.byKey(const Key('pin-editor')), findsOneWidget);
    expect(find.byKey(const Key('pin-error')), findsOneWidget);
  });

  testWidgets('a new map page picks its map, and saves it with the page', (tester) async {
    final s = table();
    s.library.add({
      'resource_type': 'map',
      'resource_id': 'm7',
      'name': 'crypt.png',
      'subtitle': 'Dungeons',
    });
    s.library.add({
      'resource_type': 'map',
      'resource_id': 'm8',
      'name': 'crypt.pdf',
      'subtitle': 'Dungeons',
    });
    s.wiki.maps['m7'] = 'crypt.png';
    s.mapImages.add('m7');
    await open(tester, s);
    await tapKey(tester, 'wiki-new-map');
    expect(find.text('No map chosen yet'), findsOneWidget);
    expect(find.byKey(const Key('map-preview')), findsNothing);

    // The campaign's image maps and pictures; not its PDF map.
    await tapKey(tester, 'editor-map');
    expect(find.byKey(const Key('map-choice-r1')), findsOneWidget);
    expect(find.byKey(const Key('map-choice-r2')), findsNothing);
    expect(find.byKey(const Key('map-choice-r3')), findsOneWidget);
    // The GM can search the library for image maps.
    await tester.enterText(find.byKey(const Key('map-search')), 'crypt');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-hit-m7')), findsOneWidget);
    expect(find.byKey(const Key('map-hit-m8')), findsNothing);
    await tapKey(tester, 'map-hit-m7');
    // Linked first, GM-only like the page (a new page is the author's).
    final link = s.campaignWrites.lastWhere((w) => w.$1.contains('resources/bulk'));
    expect(((body(link.$2)['resources']! as List).single as Map)['visibility'], 'gm');
    expect(find.text('crypt.png'), findsOneWidget);
    expect(find.byKey(const Key('map-preview')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('editor-title')), 'Crypt');
    await tester.pump();
    await tester.enterText(
      find
          .descendant(of: find.byKey(const Key('note-editor')), matching: find.byType(TextField))
          .at(1),
      'Damp.',
    );
    await tester.pump();
    // Nobody else sees it yet, so it saves itself, picture and all.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final auto = s.campaignWrites.lastWhere((w) => w.$1 == 'POST /api/campaigns/c1/wiki');
    expect(body(auto.$2)['autosave'], isTrue);
    expect(body(auto.$2)['page_type'], 'map');
    expect(body(auto.$2)['map_id'], 'm7');

    await openMap(tester, 'editor-save');
    final save = s.campaignWrites.last;
    expect(save.$1, startsWith('PATCH /api/campaigns/c1/wiki/'));
    expect(body(save.$2)['map_id'], isNull);
    await drawn(tester);
    expect(find.byKey(const Key('map-canvas')), findsOneWidget);
    expect(find.text('This page is empty.'), findsNothing);
  });

  testWidgets('an uploaded picture can be a map', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new-map');
    await tapKey(tester, 'editor-map');
    await tapKey(tester, 'map-upload');
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/c1/files');
    expect(find.text('cove.png'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('editor-title')), 'Cove');
    await openMap(tester, 'editor-save');
    final made = s.campaignWrites.lastWhere((w) => w.$1 == 'POST /api/campaigns/c1/wiki');
    expect(body(made.$2)['map_file_id'], isNotNull);
    expect(body(made.$2)['map_id'], isNull);
  });

  testWidgets('a map gone from the library keeps its pins until it is replaced', (tester) async {
    final s = table();
    s.wiki.page('coast')!['map_id'] = 'gone';
    await open(tester, s, note: 'coast');
    expect(find.byKey(const Key('map-canvas')), findsNothing);
    expect(find.text("This page's map is no longer in the library."), findsOneWidget);
    expect(find.text('Its 3 pins are kept, and go back on the map you choose.'), findsOneWidget);
    expect(find.byKey(Key('pin-row-${pinNamed(s, 'Gate')['id']}')), findsOneWidget);
    await tapKey(tester, 'map-choose');
    await openMap(tester, 'map-choice-r3');
    expect(s.campaignWrites.last.$1, 'PATCH /api/campaigns/c1/wiki/coast');
    expect(body(s.campaignWrites.last.$2)['map_file_id'], 'f9');
    expect(body(s.campaignWrites.last.$2)['map_id'], isNull);
    expect(find.byKey(const Key('map-canvas')), findsOneWidget);
    expect(find.byKey(Key('pin-${pinNamed(s, 'Gate')['id']}')), findsOneWidget);

    // And replaced again from the page.
    await tapKey(tester, 'map-replace');
    await openMap(tester, 'map-choice-r1');
    expect(body(s.campaignWrites.last.$2)['map_id'], 'm1');
  });

  testWidgets('pins added elsewhere show once the page reloads', (tester) async {
    final s = table();
    await open(tester, s, note: 'coast');
    final added = s.wiki.pin(s.wiki.page('coast')!, x: 0.6, y: 0.6, label: 'Well');
    expect(find.byKey(Key('pin-${added['id']}')), findsNothing);
    // Any change to the page reloads it: a new icon, say.
    await tapKey(tester, 'page-icon');
    await tester.enterText(find.byKey(const Key('icon-search')), 'skull');
    await tester.pumpAndSettle();
    await tapKey(tester, 'icon-skull');
    expect(find.byKey(Key('pin-${added['id']}')), findsOneWidget);
  });

  testWidgets('deleting a pinned note from the tree updates the open map', (tester) async {
    final s = table();
    await open(tester, s, note: 'coast');
    final gate = pinNamed(s, 'Gate')['id'];
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(find.byKey(const Key('wiki-row-keep')));
    await tester.tap(find.byKey(const Key('wiki-row-coast')));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(find.text('1 note selected'), findsOneWidget);
    await tapKey(tester, 'wiki-bulk');
    await tapKey(tester, 'confirm');
    expect(
      find.descendant(
        of: find.byKey(Key('pin-row-$gate')),
        matching: find.textContaining('not linked'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(Key('pin-open-$gate')), findsNothing);
  });

  testWidgets('a map not chosen yet, or not to be seen', (tester) async {
    final s = table();
    s.wiki.add('c1', 'Blank', id: 'blank', pageType: 'map', sortOrder: 2);
    s.wiki.add('c1', 'Vault', id: 'vault', pageType: 'map', mapId: 'm1', sortOrder: 3);
    s.wiki.hiddenMaps.add('m1');
    await open(tester, s, note: 'blank');
    expect(find.text('This page has no map yet.'), findsOneWidget);
    expect(find.text('Choose map'), findsOneWidget);
    expect(find.text('This page is empty.'), findsNothing);
    await tapKey(tester, 'wiki-row-vault');
    expect(find.text("You can't see this page's map."), findsOneWidget);
    expect(find.byKey(const Key('map-choose')), findsNothing);
  });

  testWidgets('in a personal campaign a pin has no GM-only choice', (tester) async {
    final s = table(group: false);
    await open(tester, s, note: 'coast');
    await tapKey(tester, 'map-edit-pins');
    await tapKey(tester, 'map-add-pin');
    expect(find.byKey(const Key('pin-gm')), findsNothing);
    await tapKey(tester, 'pin-save');
    final sent = body(pinWrites(s).last.$2);
    expect(sent['visibility'], 'page');
    expect(sent['x'], 0.5);
  });
}

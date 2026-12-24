import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/reader/reader_view.dart';

import 'support/fakes.dart';

/// Opens campaign [id] in a tall window.
Future<void> openCampaign(
  WidgetTester tester,
  FakeGrimoire s,
  String id, {
  List<(String, Uint8List)>? saved,
  List<(String, Uint8List)>? opened,
  Upload? upload,
  bool archived = false,
}) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'home.example': s},
      saveBytes: (name, bytes) async {
        saved?.add((name, bytes));
        return '/saved/$name';
      },
      openFile: (name, bytes) async {
        opened?.add((name, bytes));
        return true;
      },
      pickUploadFile: () async => upload,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  if (archived) {
    await tester.tap(find.byKey(const Key('show-archived')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('campaign-$id')));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Opens resource [id]'s menu and picks [item].
Future<void> menu(WidgetTester tester, String id, String item) async {
  await tapKey(tester, 'resource-menu-$id');
  await tapKey(tester, item);
}

void expectWrite(FakeGrimoire s, String call, [Object? body]) {
  expect(s.campaignWrites.last.$1, call);
  if (body != null) expect(s.campaignWrites.last.$2, body);
}

Finder inResources(Finder f) =>
    find.descendant(of: find.byKey(const Key('campaign-resources')), matching: f);

Map<String, Object?> hit(String type, String id, String name, String subtitle, [String? system]) =>
    {
      'resource_type': type,
      'resource_id': id,
      'name': name,
      'subtitle': subtitle,
      'system_id': ?system,
    };

/// A group campaign c1 run by the test user (u1), with players p1 (Vex) and p2.
FakeGrimoire table({bool group = true, bool archived = false}) => FakeGrimoire()
  ..campaigns.add(
    FakeGrimoire.campaign(
      'c1',
      name: 'Fridays',
      group: group,
      archived: archived,
      players: [
        FakeGrimoire.player('p1', character: 'Vex'),
        FakeGrimoire.player('p2'),
      ],
    ),
  )
  ..library.addAll([
    hit('book', 'core', 'Core Rules', 'Mothership/core', 's1'),
    hit('book', 'adv', 'Gradient Descent', 'Mothership/adventures', 's1'),
    hit('book', 'alien', 'Alien', 'Alien/core', 's2'),
    hit('map', 'm1', 'crypt.png', 'Dungeons/Crypts'),
    hit('map', 'm2', 'tower.png', 'Dungeons/Crypts'),
    hit('token', 't1', 'orc.png', 'Monsters'),
    hit('audio', 'a1', 'Theme', 'Music'),
  ]);

void main() {
  testWidgets('the GM links books, a whole folder and a tag, each shared as chosen', (
    tester,
  ) async {
    final s = table()
      ..tags.add({
        'internal': 'undead',
        'display': 'Undead',
        'count': 3,
        'category': '',
        'is_favorite': false,
      })
      ..tagged['undead'] = [
        {'item_type': 'token', 'item_id': 't1', 'filename': 'orc.png'},
        {'item_type': 'book', 'item_id': 'core', 'title': 'Core Rules'},
        {'item_type': 'system', 'item_id': 's1', 'title': 'Mothership'},
      ];
    s.link('c1', {'resource_type': 'book', 'resource_id': 'core', 'visibility': 'public'});
    await openCampaign(tester, s, 'c1');
    expect(inResources(find.text('BOOKS (1)')), findsOneWidget);
    expect(inResources(find.text('Core Rules')), findsOneWidget);

    await tapKey(tester, 'resources-link');
    // Linked already: left out of the picker.
    expect(find.text('Mothership (1)'), findsOneWidget);
    await tapKey(tester, 'folder-Mothership');
    await tapKey(tester, 'folder-Mothership/adventures');
    expect(find.byKey(const Key('pick-book-core')), findsNothing);
    await tapKey(tester, 'pick-book-adv');

    // A folder's box ticks everything inside it, subfolders too.
    await tapKey(tester, 'picker-type-map');
    await tapKey(tester, 'folder-check-Dungeons');
    expect(find.text('Picked (3)'), findsOneWidget);
    await tapKey(tester, 'picked-vis-map:m2');
    await tester.tap(find.text('Chosen players').last);
    await tester.pumpAndSettle();

    // A tag adds what the picker offers that isn't linked or picked yet.
    await tapKey(tester, 'picker-tag');
    await tester.tap(find.text('Undead (3)').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'picker-tag-add');
    expect(find.text('Picked (4)'), findsOneWidget);

    await tapKey(tester, 'link-save');
    expectWrite(s, 'POST /api/campaigns/c1/resources/bulk', {
      'resources': [
        {'resource_id': 'adv', 'resource_type': 'book', 'visibility': 'public'},
        {'resource_id': 'm1', 'resource_type': 'map', 'visibility': 'public'},
        {'resource_id': 'm2', 'resource_type': 'map', 'visibility': 'private'},
        {'resource_id': 't1', 'resource_type': 'token', 'visibility': 'public'},
      ],
    });
    expect(inResources(find.text('BOOKS (2)')), findsOneWidget);
    expect(inResources(find.text('MAPS (2)')), findsOneWidget);
    expect(inResources(find.text('TOKENS (1)')), findsOneWidget);
    expect(find.text('Shared with no one yet: pick who sees it.'), findsOneWidget);
  });

  testWidgets('the GM orders, files, shares and unlinks', (tester) async {
    final s = table()
      ..categories['c1'] = [
        {'id': 'cat1', 'name': 'Handouts', 'kind': 'resource', 'sort_order': 0},
      ];
    for (final (id, name, vis) in [
      ('a', 'Alpha', 'public'),
      ('b', 'Beta', 'public'),
      ('c', 'Gamma', 'gm'),
    ]) {
      s.library.add(hit('book', id, name, 'Mothership/core', 's1'));
      s.link('c1', {'resource_type': 'book', 'resource_id': id, 'visibility': vis});
    }
    await openCampaign(tester, s, 'c1');
    expect(inResources(find.text('HANDOUTS (0)')), findsOneWidget, reason: 'categories show empty');
    String nameAt(int i) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('reorder-type:book')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .where((t) => const {'Alpha', 'Beta', 'Gamma'}.contains(t))
        .elementAt(i)!;

    // Down past a neighbour shared the same way; never past a different one.
    await menu(tester, 'res1-c1', 'resource-down');
    expectWrite(s, 'PUT /api/campaigns/c1/resources/reorder', {
      'ordered_ids': ['res2-c1', 'res1-c1', 'res3-c1'],
    });
    expect([nameAt(0), nameAt(1), nameAt(2)], ['Beta', 'Alpha', 'Gamma']);
    await tapKey(tester, 'resource-menu-res3-c1');
    expect(find.byKey(const Key('resource-up')), findsNothing, reason: 'GM-only lists apart');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // Filed under a category, then back in its own group.
    await menu(tester, 'res1-c1', 'category-cat1');
    expectWrite(s, 'PATCH /api/campaigns/c1/resources/res1-c1', {'category_id': 'cat1'});
    expect(inResources(find.text('HANDOUTS (1)')), findsOneWidget);
    await menu(tester, 'res1-c1', 'category-none');
    expectWrite(s, 'PATCH /api/campaigns/c1/resources/res1-c1', {'category_id': ''});
    expect(inResources(find.text('HANDOUTS (0)')), findsOneWidget);

    // Shared with chosen players: the chips pick them.
    await tapKey(tester, 'visibility-res2-c1');
    await tapKey(tester, 'vis-private');
    expectWrite(s, 'PATCH /api/campaigns/c1/resources/res2-c1', {'visibility': 'private'});
    expect(find.text('Vex'), findsWidgets, reason: 'a character name stands for the player');
    await tapKey(tester, 'share-res2-c1-p1');
    expectWrite(s, 'PATCH /api/campaigns/c1/resources/res2-c1', {
      'shared_user_ids': ['p1'],
    });
    final chip = tester.widget<FilterChip>(find.byKey(const Key('share-res2-c1-p1')));
    expect(chip.selected, isTrue);

    // A library item is unlinked without asking.
    await menu(tester, 'res3-c1', 'resource-remove');
    expectWrite(s, 'DELETE /api/campaigns/c1/resources/res3-c1');
    expect(inResources(find.text('Gamma')), findsNothing);
  });

  testWidgets('an upload goes in GM-only, and deleting it asks first', (tester) async {
    final s = table();
    await openCampaign(
      tester,
      s,
      'c1',
      upload: Upload(
        Uint8List.fromList([1, 2]),
        filename: 'handout.pdf',
        contentType: 'application/pdf',
      ),
    );
    expect(
      find.text(
        'Nothing linked yet. Link books, maps, tokens and audio from the library, '
        'or upload a file.',
      ),
      findsOneWidget,
    );
    await tapKey(tester, 'resources-upload');
    expectWrite(s, 'POST /api/campaigns/c1/files', {'filename': 'handout.pdf'});
    expect(inResources(find.text('FILES (1)')), findsOneWidget);
    expect(find.text('Uploaded handout.pdf. Only you see it until you share it.'), findsOneWidget);

    await menu(tester, 'res1-c1', 'resource-remove');
    expect(find.text('Delete "handout.pdf"?'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expectWrite(s, 'DELETE /api/campaigns/c1/resources/res1-c1');
    expect(s.files, isEmpty);
  });

  testWidgets('uploads turned off: a GM has no upload button', (tester) async {
    final s = table()..uiSettings['campaign_uploads_disabled'] = true;
    s.me = {...s.me, 'role': 'gm'};
    await openCampaign(tester, s, 'c1');
    expect(find.byKey(const Key('resources-link')), findsOneWidget);
    expect(find.byKey(const Key('resources-upload')), findsNothing);
  });

  testWidgets('uploads turned off: an admin still has the button', (tester) async {
    final s = table()..uiSettings['campaign_uploads_disabled'] = true;
    await openCampaign(tester, s, 'c1');
    expect(find.byKey(const Key('resources-upload')), findsOneWidget);
  });

  testWidgets('categories: add, rename, order with the built-in groups, delete', (tester) async {
    final s = table();
    s.link('c1', {'resource_type': 'book', 'resource_id': 'core', 'visibility': 'public'});
    await openCampaign(tester, s, 'c1');
    await tapKey(tester, 'resources-categories');
    await tester.enterText(find.byKey(const Key('category-new')), 'Handouts');
    await tapKey(tester, 'category-add');
    expectWrite(s, 'POST /api/campaigns/c1/categories', {'name': 'Handouts', 'kind': 'resource'});

    await tapKey(tester, 'category-rename-cat1');
    await tester.enterText(find.byKey(const Key('category-name-cat1')), 'Clues');
    await tapKey(tester, 'category-rename-save');
    expectWrite(s, 'PATCH /api/campaigns/c1/categories/cat1', {'name': 'Clues'});
    expect(find.text('Clues'), findsWidgets);

    await tapKey(tester, 'group-down-cat:cat1');
    final order = s.campaignWrites[s.campaignWrites.length - 2];
    expect(order.$1, 'PUT /api/campaigns/c1/resource-group-order');
    expect(order.$2, {
      'ordered_keys': [
        'type:book',
        'cat:cat1',
        'type:map',
        'type:token',
        'type:audio',
        'type:file',
      ],
    });
    expectWrite(s, 'PUT /api/campaigns/c1/categories/reorder', {
      'ordered_ids': ['cat1'],
    });
    expect(find.byKey(const Key('group-up-type:book')), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('group-up-type:book'))).onPressed,
      isNull,
      reason: 'Books is first now',
    );

    await tapKey(tester, 'category-delete-cat1');
    await tapKey(tester, 'delete-keep');
    expectWrite(s, 'DELETE /api/campaigns/c1/categories/cat1');
    final delete = s.requests.lastWhere((r) => r.method == 'DELETE');
    expect(delete.url.queryParameters['mode'], 'uncategorize');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    // The page follows the stored order: Books first, then the rest.
    expect(inResources(find.text('BOOKS (1)')), findsOneWidget);
    expect(inResources(find.text('CLUES (0)')), findsNothing);
  });

  testWidgets('a player sees what is shared with them, and opens each kind', (tester) async {
    final s = FakeGrimoire()
      ..me = {'id': 'p1', 'username': 'sam', 'role': 'player', 'campaign_access': true}
      ..campaigns.add(
        FakeGrimoire.campaign(
          'c1',
          name: 'Fridays',
          owner: 'u9',
          players: [FakeGrimoire.player('p1'), FakeGrimoire.player('p2')],
        ),
      );
    s.files['f1'] = ('notes.pdf', [1, 2, 3]);
    s.files['f2'] = ('setup.sh', [4]);
    s.mapLibrary.add('Crypts/crypt.png', id: 'm1');
    s.audioLibrary.add(
      'Music/theme.mp3',
      id: 'theme.mp3',
      extra: {'title': 'Theme', 'artist': '', 'album': '', 'duration': 60, 'has_artwork': false},
    );
    for (final item in <Map<String, Object?>>[
      {'resource_type': 'book', 'resource_id': 'b1', 'name': 'Rules', 'visibility': 'public'},
      {'resource_type': 'map', 'resource_id': 'm1', 'name': 'crypt.png', 'visibility': 'public'},
      {'resource_type': 'file', 'resource_id': 'f1', 'name': 'notes.pdf', 'visibility': 'public'},
      {'resource_type': 'file', 'resource_id': 'f2', 'name': 'setup.sh', 'visibility': 'public'},
      {
        'resource_type': 'audio',
        'resource_id': 'theme.mp3',
        'name': 'Theme',
        'visibility': 'public',
      },
      {
        'resource_type': 'book',
        'resource_id': 'b2',
        'name': 'For Vex',
        'visibility': 'private',
        'shared_user_ids': ['p1'],
      },
      {
        'resource_type': 'book',
        'resource_id': 'b3',
        'name': 'For p2',
        'visibility': 'private',
        'shared_user_ids': ['p2'],
      },
      {'resource_type': 'book', 'resource_id': 'b4', 'name': 'GM notes', 'visibility': 'gm'},
    ]) {
      s.link('c1', item);
    }
    final saved = <(String, Uint8List)>[];
    final opened = <(String, Uint8List)>[];
    await openCampaign(tester, s, 'c1', saved: saved, opened: opened);
    expect(inResources(find.text('For Vex')), findsOneWidget);
    expect(inResources(find.text('For p2')), findsNothing);
    expect(inResources(find.text('GM notes')), findsNothing);
    expect(find.byKey(const Key('resources-link')), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(inResources(find.text('Everyone')), findsWidgets);
    expect(inResources(find.text('Chosen players')), findsOneWidget);

    // Documents open in the computer's own apps.
    await tapKey(tester, 'resource-name-res3-c1');
    expect(opened.single.$1, 'notes.pdf');
    expect(opened.single.$2, [1, 2, 3]);
    // Sound opens on its page, to play in the app.
    await tapKey(tester, 'resource-name-res5-c1');
    expect(find.byKey(const Key('audio-title')), findsOneWidget);
    await tapKey(tester, 'audio-back');
    // Something that could run is saved instead.
    await tapKey(tester, 'resource-name-res4-c1');
    expect(opened, hasLength(1));
    expect(saved.single.$1, 'setup.sh');
    expect(find.text('Saved to /saved/setup.sh'), findsOneWidget);

    // Maps open on their own page; back returns to the campaign.
    await tester.tap(find.byKey(const Key('resource-name-res2-c1')));
    await tester.pump();
    await settleIo(tester, () => find.byKey(const Key('map-title')).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.text('crypt.png'), findsWidgets);
    await tapKey(tester, 'map-back');
    expect(find.byKey(const Key('map-title')), findsNothing);

    // A file's menu saves it too.
    await menu(tester, 'res3-c1', 'resource-save');
    expect(saved.last.$1, 'notes.pdf');

    // Books open in the reader.
    await tapKey(tester, 'resource-name-res1-c1');
    expect(find.byType(ReaderView), findsOneWidget);
  });

  testWidgets('the banner can be a picture from Grimoire', (tester) async {
    final s = table();
    s.library.add({...hit('map', 'm9', 'vista.png', 'Art'), 'has_thumbnail': true});
    s.files['f1'] = ('cover.png', [1]);
    s.link('c1', {
      'resource_type': 'file',
      'resource_id': 'f1',
      'name': 'cover.png',
      'is_image': true,
      'visibility': 'gm',
    });
    await openCampaign(tester, s, 'c1');
    await tapKey(tester, 'banner-edit');
    await tapKey(tester, 'banner-from-library');
    // The campaign's own pictures come first.
    expect(find.byKey(const Key('banner-pick-campaign_file-f1')), findsOneWidget);
    await tapKey(tester, 'banner-source-map');
    expect(find.byKey(const Key('banner-pick-map-m1')), findsNothing, reason: 'no picture to take');
    await tapKey(tester, 'banner-pick-map-m9');
    expectWrite(s, 'POST /api/campaigns/c1/banner/from-source', {
      'source_type': 'map',
      'source_id': 'm9',
    });
  });

  testWidgets('a personal campaign has resources but no sharing', (tester) async {
    final s = table(group: false);
    s.link('c1', {'resource_type': 'map', 'resource_id': 'm1', 'visibility': 'public'});
    await openCampaign(tester, s, 'c1');
    expect(inResources(find.text('crypt.png')), findsOneWidget);
    expect(find.byKey(const Key('resources-link')), findsOneWidget);
    expect(find.byKey(const Key('visibility-res1-c1')), findsNothing);
    expect(inResources(find.text('Everyone')), findsNothing);

    await tapKey(tester, 'resources-link');
    await tapKey(tester, 'picker-type-token');
    await tapKey(tester, 'folder-check-Monsters');
    expect(find.byKey(const Key('picked-vis-token:t1')), findsNothing);
  });

  testWidgets('an archived campaign lists its resources read-only', (tester) async {
    final s = table(archived: true);
    s.link('c1', {'resource_type': 'map', 'resource_id': 'm1', 'visibility': 'public'});
    await openCampaign(tester, s, 'c1', archived: true);
    expect(inResources(find.text('crypt.png')), findsOneWidget);
    expect(find.byKey(const Key('resources-link')), findsNothing);
    expect(find.byKey(const Key('resources-categories')), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    await tapKey(tester, 'resource-menu-res1-c1');
    expect(find.byKey(const Key('resource-open')), findsOneWidget);
    expect(find.byKey(const Key('resource-remove')), findsNothing);
  });

  testWidgets('a long list starts folded, and a group opens on a click', (tester) async {
    final s = table();
    for (var i = 0; i < 26; i++) {
      s.link('c1', {'resource_type': 'book', 'resource_id': 'b$i', 'name': 'Book $i'});
    }
    s.link('c1', {'resource_type': 'map', 'resource_id': 'm1'});
    await openCampaign(tester, s, 'c1');
    expect(inResources(find.text('BOOKS (26)')), findsOneWidget);
    expect(inResources(find.text('Book 0')), findsNothing);
    await tapKey(tester, 'group-type:book');
    expect(inResources(find.text('Book 0')), findsOneWidget);
    expect(inResources(find.text('m1')), findsNothing, reason: 'the maps stay folded');
  });
}

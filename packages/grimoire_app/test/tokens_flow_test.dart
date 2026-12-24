import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// A library of tokens in folders, and campaign c1 run by u1.
FakeGrimoire library() {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign('c1', name: 'Fridays', players: [FakeGrimoire.player('p1')]),
    );
  s.tokenLibrary
    ..add('Monsters/goblin.png', id: 'goblin', tags: ['Small'], width: 280, height: 280)
    ..add('Monsters/orc.png', id: 'orc', explicit: true)
    ..add('Monsters/wisp.webm', id: 'wisp', video: true, thumbnail: false)
    ..add('Heroes/knight.png', id: 'knight')
    ..add('Heroes/pack.zip', id: 'pack', thumbnail: false)
    ..add('Frames/gold ring.png', id: 'ring')
    ..frameFolders.add('Frames')
    ..folderTags['Monsters'] = ['Foes'];
  return s;
}

class Saves {
  final files = <(String, List<int>)>[];
  final opened = <String>[];
}

Future<Saves> open(WidgetTester tester, FakeGrimoire s) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final saves = Saves();
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      saveStream: (name, open) async {
        final d = await open();
        saves.files.add((name, await d.bytes.expand((b) => b).toList()));
        return '/saved/$name';
      },
      openFile: (name, bytes) async {
        saves.opened.add(name);
        return true;
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Tokens'));
  await tester.pumpAndSettle();
  return saves;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

String subtitle(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('gallery-subtitle'))).data!;

/// Waits for the picture on the page, which decodes outside fake time.
Future<void> drawn(WidgetTester tester) async {
  await settleIo(
    tester,
    () =>
        find.byKey(const Key('zoom-image')).evaluate().isNotEmpty &&
        find.byKey(const Key('zoom-waiting')).evaluate().isEmpty,
  );
  await tester.pumpAndSettle();
}

Future<void> openToken(WidgetTester tester, String id) async {
  await tester.ensureVisible(find.byKey(Key('gallery-item-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('gallery-item-$id')));
  await tester.pump();
  await drawn(tester);
}

void main() {
  testWidgets('the gallery labels explicit, animated and frame tokens', (tester) async {
    final s = library();
    await open(tester, s);
    expect(subtitle(tester), '6 tokens in your collection');
    expect(find.text('Frames'), findsNWidgets(2), reason: 'the folder, and its label');
    await tapKey(tester, 'folder-Monsters');
    expect(find.text('18+'), findsOneWidget);
    expect(find.text('Foes'), findsOneWidget);
    // A token is shown whole, not cropped to its card.
    final picture = find.descendant(
      of: find.byKey(const Key('gallery-item-goblin')),
      matching: find.byType(Image),
    );
    expect(tester.widget<Image>(picture).fit, BoxFit.contain);
    final wisp = find.byKey(const Key('gallery-item-wisp'));
    expect(find.descendant(of: wisp, matching: find.byIcon(Icons.movie_outlined)), findsOneWidget);
    await tapKey(tester, 'folder-Heroes');
    expect(find.text('Archive'), findsOneWidget);
  });

  testWidgets('someone who doesn\'t see explicit content isn\'t shown it', (tester) async {
    final s = library();
    s.tokenLibrary.hideExplicit = true;
    await open(tester, s);
    expect(subtitle(tester), '5 tokens in your collection');
    await tapKey(tester, 'folder-Monsters');
    expect(find.byKey(const Key('gallery-item-orc')), findsNothing);
    expect(find.text('18+'), findsNothing);
  });

  testWidgets('a token\'s page: details, explicit marking, tags, previous and next', (
    tester,
  ) async {
    final s = library();
    final saves = await open(tester, s);
    await tapKey(tester, 'folder-Monsters');
    await openToken(tester, 'goblin');
    expect(find.byKey(const Key('token-title')), findsOneWidget);
    expect(find.text('280 × 280 px'), findsOneWidget);
    expect(find.text('Monsters'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(s.requests.any((r) => r.url.path == '/api/tokens/goblin/file'), isTrue);

    await tapKey(tester, 'token-explicit');
    expect(s.tokenLibrary.maps['goblin']!['is_explicit'], isTrue);
    expect(tester.widget<CheckboxListTile>(find.byKey(const Key('token-explicit'))).value, isTrue);

    await tapKey(tester, 'token-tags-edit');
    await tester.enterText(find.byKey(const Key('token-tags-input')), 'Sneaky');
    await tapKey(tester, 'token-tags-save');
    expect(s.tokenLibrary.maps['goblin']!['tags'], ['Small', 'Sneaky']);
    await tapKey(tester, 'folder-tags-edit');
    await tester.enterText(find.byKey(const Key('folder-tags-input')), 'Goblinoids');
    await tapKey(tester, 'folder-tags-save');
    expect(s.tokenLibrary.folderTags['Monsters'], ['Foes', 'Goblinoids']);

    await tapKey(tester, 'token-download');
    await tapKey(tester, 'download-file');
    expect(saves.files.single.$1, 'goblin.png');
    expect(saves.files.single.$2, FakeGrimoire.png, reason: 'the token file itself');
    expect(find.byKey(const Key('download-uvtt')), findsNothing);

    // The next token is the orc; the arrows go back.
    await tester.tap(find.byKey(const Key('token-next')));
    await tester.pump();
    await drawn(tester);
    expect(tester.widget<Text>(find.byKey(const Key('token-title'))).data, 'orc.png');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Animated tokens play in your video app.'), findsOneWidget);
    await tapKey(tester, 'token-play');
    expect(saves.opened.single, 'wisp.webm');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await drawn(tester);
    expect(tester.widget<Text>(find.byKey(const Key('token-title'))).data, 'orc.png');

    await tapKey(tester, 'token-back');
    expect(find.byKey(const Key('gallery-item-goblin')), findsOneWidget);
  });

  testWidgets('an archive offers its download; a token goes to a campaign', (tester) async {
    final s = library();
    final saves = await open(tester, s);
    await tapKey(tester, 'folder-Heroes');
    await tapKey(tester, 'gallery-item-pack');
    expect(find.textContaining('This is an archive file'), findsOneWidget);
    await tapKey(tester, 'token-archive-download');
    expect(saves.files.single.$1, 'pack.zip');

    await tapKey(tester, 'token-back');
    await openToken(tester, 'knight');
    await tapKey(tester, 'token-add-campaign');
    await tapKey(tester, 'add-campaign-c1');
    await tapKey(tester, 'add-campaign-confirm');
    expect(find.text('Added to Fridays.'), findsOneWidget);
    expect(s.resources['c1']!.single['resource_type'], 'token');
    expect(s.resources['c1']!.single['resource_id'], 'knight');

    await tapKey(tester, 'token-back');
    await tapKey(tester, 'folder-download-Heroes');
    expect(s.tokenLibrary.archives.single, ('token_folder', 'Heroes', 'zip'));
    expect(utf8.decode(saves.files.last.$2), 'archive Heroes');
  });

  testWidgets('a player marks nothing and tags nothing', (tester) async {
    final s = library()..me = {'id': 'p1', 'username': 'p1', 'role': 'player'};
    await open(tester, s);
    expect(find.byKey(const Key('folder-tags-edit-Monsters')), findsNothing);
    await tapKey(tester, 'folder-Monsters');
    await openToken(tester, 'orc');
    expect(find.byKey(const Key('token-explicit')), findsNothing);
    expect(find.text('Explicit'), findsOneWidget);
    expect(find.byKey(const Key('token-tags-edit')), findsNothing);
  });

  testWidgets('a campaign\'s token opens on its page; a server can hide tokens', (tester) async {
    final s = library();
    s.resources['c1'] = [
      {
        'id': 'r1',
        'resource_type': 'token',
        'resource_id': 'knight',
        'name': 'knight.png',
        'visibility': 'public',
        'sort_order': 0,
      },
    ];
    await open(tester, s);
    await tester.tap(find.text('Campaigns'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('knight.png'));
    await tester.pump();
    await drawn(tester);
    expect(tester.widget<Text>(find.byKey(const Key('token-title'))).data, 'knight.png');
    await tapKey(tester, 'token-back');
    expect(find.byKey(const Key('token-title')), findsNothing);
    expect(find.text('knight.png'), findsOneWidget, reason: 'back on the campaign');
  });

  testWidgets('hidden by the server, there is no Tokens', (tester) async {
    final s = library()..uiSettings['hide_tokens'] = true;
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
    await tester.pumpAndSettle();
    expect(find.text('Tokens'), findsNothing);
    expect(find.text('Maps'), findsOneWidget);
  });
}

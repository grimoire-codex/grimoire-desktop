import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/sources/source.dart';

import 'support/fakes.dart';

/// A library of maps in folders, and campaign c1 run by u1.
FakeGrimoire library() {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign('c1', name: 'Fridays', players: [FakeGrimoire.player('p1')]),
    )
    ..campaigns.add(FakeGrimoire.campaign('c2', name: 'Solo', group: false))
    ..campaigns.add(FakeGrimoire.campaign('c3', name: 'Theirs', owner: 'p9'));
  final maps = s.mapLibrary;
  maps
    ..add('Tom Cartos/Caverns/cave.png', id: 'cave', tags: ['Dungeon'], size: 2000)
    ..add('Tom Cartos/Caverns/deep.png', id: 'deep', size: 9000)
    ..add(
      'Tom Cartos/keep.png',
      id: 'keep',
      sourceSystemId: 'sys1',
      addedAt: '2099-01-01T00:00:00Z',
    )
    ..add('Tom Cartos/Forest/glade.png', id: 'glade')
    ..add('loose.png', id: 'loose')
    ..add('Packs/pack.zip', id: 'pack', thumbnail: false)
    ..add('Atlas/world.pdf', id: 'world', pages: 3)
    ..add('Atlas/storm.webm', id: 'storm', mediaKind: 'video')
    ..add('Atlas/crypt.uvtt', id: 'crypt', mediaKind: 'vtt');
  maps.folderTags['Tom Cartos'] = ['Painted'];
  return s;
}

class Saves {
  final files = <(String, List<int>)>[];
  final opened = <(String, List<int>)>[];
}

Future<Saves> open(WidgetTester tester, FakeGrimoire s, {Source? source}) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final saves = Saves();
  final store = MemorySourceStore([source ?? remoteSource('a', 'grimoire.example')], 'a');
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
        saves.opened.add((name, bytes));
        return true;
      },
    ),
  );
  await tester.pumpAndSettle();
  return saves;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Finder inSidebar(String label) =>
    find.descendant(of: find.byType(NavigationDrawer).hitTestable(), matching: find.text(label));

Future<void> openMaps(WidgetTester tester) async {
  await tester.tap(find.text('Maps'));
  await tester.pumpAndSettle();
}

String subtitle(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('gallery-subtitle'))).data!;

/// The list requests the gallery made, by folder.
List<String> folderLists(FakeGrimoire s) => [
  for (final r in s.mapLibrary.requests)
    if (r.startsWith('maps?') && r.contains('folder'))
      Uri.splitQueryString(r.substring(5))['folder']!,
];

/// Waits for the map's picture, which decodes outside fake time.
Future<void> drawn(WidgetTester tester) async {
  await settleIo(
    tester,
    () =>
        find.byKey(const Key('zoom-image')).evaluate().isNotEmpty &&
        find.byKey(const Key('zoom-waiting')).evaluate().isEmpty,
  );
  await tester.pumpAndSettle();
}

Future<void> openMap(WidgetTester tester, String id) async {
  await tester.ensureVisible(find.byKey(Key('gallery-item-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('gallery-item-$id')));
  await tester.pump();
  await drawn(tester);
}

void main() {
  group('the gallery', () {
    testWidgets('folders load only when opened, and nest their subfolders', (tester) async {
      final s = library();
      await open(tester, s);
      await openMaps(tester);
      expect(subtitle(tester), '9 maps in your collection');
      expect(find.byKey(const Key('folder-own')), findsOneWidget);
      for (final f in ['Atlas', 'Packs', 'Tom Cartos']) {
        expect(find.byKey(Key('folder-$f')), findsOneWidget);
      }
      expect(find.text('4 maps'), findsOneWidget);
      expect(folderLists(s), isEmpty, reason: 'nothing loads until a folder is opened');

      // A folder holding one group shows its maps at once.
      await tapKey(tester, 'folder-Packs');
      expect(find.byKey(const Key('gallery-item-pack')), findsOneWidget);
      expect(find.text('Archive'), findsOneWidget);
      // One with subfolders lists them, each opened on its own.
      await tapKey(tester, 'folder-Tom Cartos');
      expect(find.byKey(const Key('sub-Tom Cartos')), findsOneWidget);
      expect(find.text('Directly in Tom Cartos'), findsOneWidget);
      expect(find.byKey(const Key('sub-Tom Cartos/Caverns')), findsOneWidget);
      expect(find.byKey(const Key('gallery-item-cave')), findsNothing);
      await tapKey(tester, 'sub-Tom Cartos/Caverns');
      expect(find.byKey(const Key('gallery-item-cave')), findsOneWidget);
      expect(find.byKey(const Key('gallery-item-deep')), findsOneWidget);
      expect(folderLists(s), ['Packs', 'Tom Cartos/Caverns']);
      // The root's own maps fold like a folder.
      await tapKey(tester, 'folder-own');
      expect(find.byKey(const Key('gallery-item-loose')), findsOneWidget);
      expect(folderLists(s).last, '');

      await tapKey(tester, 'gallery-collapse');
      expect(find.byKey(const Key('gallery-item-cave')), findsNothing);
    });

    testWidgets('search, sort, tags and recently added narrow the gallery', (tester) async {
      final s = library();
      await open(tester, s);
      await openMaps(tester);
      await tester.enterText(find.byKey(const Key('gallery-search')), 'glade');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(subtitle(tester), 'Displaying 1 of 9 maps in your collection');
      expect(find.byKey(const Key('folder-Atlas')), findsNothing);
      expect(find.text('1 map'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('gallery-search')), 'nothing like it');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('No maps match your filter.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('gallery-search')), '');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // A folder's tags count for every map beneath it.
      await tapKey(tester, 'gallery-filter');
      expect(find.byKey(const Key('filter-tag-Dungeon')), findsOneWidget);
      await tapKey(tester, 'filter-tag-Painted');
      await tapKey(tester, 'filter-done');
      expect(subtitle(tester), 'Displaying 4 of 9 maps in your collection');
      expect(find.byKey(const Key('folder-Tom Cartos')), findsOneWidget);
      expect(find.byKey(const Key('folder-Atlas')), findsNothing);
      await tapKey(tester, 'gallery-filter');
      await tapKey(tester, 'filter-recent');
      await tapKey(tester, 'filter-done');
      expect(subtitle(tester), 'Displaying 1 of 9 maps in your collection');
      expect(s.mapLibrary.requests.last, contains('added_since'));
      await tapKey(tester, 'gallery-filter');
      await tapKey(tester, 'filter-clear');
      await tapKey(tester, 'filter-done');
      expect(subtitle(tester), '9 maps in your collection');

      // Ungrouped, the whole collection pages in, in the order chosen.
      await tapKey(tester, 'gallery-group');
      await tapKey(tester, 'gallery-sort');
      await tester.tap(find.text('Sort: Size').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'gallery-order');
      final shown = [
        for (final e in find.byKey(const Key('gallery-scroll')).evaluate())
          ...find
              .descendant(of: find.byWidget(e.widget), matching: find.byType(Card))
              .evaluate()
              .map((c) => (c.widget.key! as ValueKey<String>).value),
      ];
      expect(shown.take(2), ['gallery-item-deep', 'gallery-item-cave']);
      expect(s.mapLibrary.requests.last, allOf(contains('sort=size'), contains('order=desc')));

      // Date added means newest first.
      await tapKey(tester, 'gallery-sort');
      await tester.tap(find.text('Sort: Date added').last);
      await tester.pumpAndSettle();
      expect(s.mapLibrary.requests.last, allOf(contains('sort=added_at'), contains('order=desc')));
      expect(find.byTooltip('Descending'), findsOneWidget);
      await tapKey(tester, 'gallery-sort');
      await tester.tap(find.text('Sort: Name').last);
      await tester.pumpAndSettle();
      expect(s.mapLibrary.requests.last, allOf(contains('sort=name'), contains('order=asc')));
    });

    testWidgets('a long list pages in; layouts change how items are drawn', (tester) async {
      final s = library();
      for (var i = 0; i < 70; i++) {
        s.mapLibrary.add('Big/m${i.toString().padLeft(2, '0')}.png', id: 'big$i');
      }
      await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'gallery-group');
      expect(subtitle(tester), '79 maps in your collection');
      List<String> pages() => [
        for (final r in s.mapLibrary.requests)
          if (r.startsWith('maps?') && !r.contains('limit=1&'))
            Uri.splitQueryString(r.substring(5))['offset']!,
      ];
      expect(pages(), ['0'], reason: 'only what is in view');
      // Scrolling to the end fetches the rest.
      await tester.scrollUntilVisible(
        find.byKey(const Key('gallery-item-big69')),
        400,
        scrollable: find.descendant(
          of: find.byKey(const Key('gallery-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(pages(), ['0', '60']);
      expect(find.byKey(const Key('more-')), findsNothing);

      await tester.tap(find.byTooltip('List'));
      await tester.pumpAndSettle();
      expect(find.byType(Card), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is InkWell && '${w.key}'.contains('gallery-item-')),
        findsWidgets,
      );
    });

    testWidgets('a folder opens on its own, with a trail back', (tester) async {
      final s = library();
      await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'folder-open-Tom Cartos');
      expect(find.byKey(const Key('gallery-trail')), findsOneWidget);
      expect(find.text('Directly in Tom Cartos'), findsOneWidget);
      expect(find.byKey(const Key('gallery-item-keep')), findsOneWidget);
      expect(find.byKey(const Key('folder-Tom Cartos/Caverns')), findsOneWidget);
      expect(subtitle(tester), '4 maps');
      await tapKey(tester, 'folder-open-Tom Cartos/Caverns');
      expect(find.byKey(const Key('gallery-item-cave')), findsOneWidget);
      await tapKey(tester, 'trail-Tom Cartos');
      expect(find.byKey(const Key('gallery-item-keep')), findsOneWidget);
      await tapKey(tester, 'trail-root');
      expect(find.byKey(const Key('gallery-trail')), findsNothing);
    });

    testWidgets('a GM tags folders and downloads them; a player only downloads', (tester) async {
      final s = library();
      final saves = await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'folder-tags-edit-Atlas');
      await tester.enterText(find.byKey(const Key('folder-tags-input')), 'World, Old');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tapKey(tester, 'folder-tags-save');
      expect(s.mapLibrary.folderTags['Atlas'], ['World', 'Old']);
      expect(find.byKey(const Key('folder-tags-input')), findsNothing);
      expect(find.text('World'), findsOneWidget);

      await tapKey(tester, 'folder-download-Tom Cartos');
      expect(s.mapLibrary.archives.single, ('map_folder', 'Tom Cartos', 'zip'));
      expect(saves.files.single.$1, 'Tom Cartos.zip');
      expect(utf8.decode(saves.files.single.$2), 'archive Tom Cartos');
      expect(find.text('Saved to /saved/Tom Cartos.zip'), findsOneWidget);
    });

    testWidgets('a player sees no tag editing; hidden or local, there are no maps', (tester) async {
      final s = library()..me = {'id': 'p1', 'username': 'p1', 'role': 'player'};
      await open(tester, s);
      await openMaps(tester);
      expect(find.byKey(const Key('folder-tags-edit-Atlas')), findsNothing);
      expect(find.text('Painted'), findsOneWidget, reason: 'tags are still shown');
      await tapKey(tester, 'folder-Tom Cartos');
      await tapKey(tester, 'sub-Tom Cartos');
      await openMap(tester, 'keep');
      expect(find.byKey(const Key('map-tags-edit')), findsNothing);
      expect(find.byKey(const Key('folder-tags-edit')), findsNothing);
      expect(find.byKey(const Key('grid-edit')), findsNothing);
    });

    testWidgets('a server that hides maps has no Maps', (tester) async {
      final s = library()..uiSettings['hide_maps'] = true;
      await open(tester, s);
      expect(find.text('Maps'), findsNothing);
      expect(find.text('Armory'), findsOneWidget);
    });
  });

  group('a map', () {
    Future<void> openKeep(WidgetTester tester, FakeGrimoire s) async {
      await openMaps(tester);
      await tapKey(tester, 'folder-Tom Cartos');
      await tapKey(tester, 'sub-Tom Cartos');
      await openMap(tester, 'keep');
    }

    testWidgets('shows its details; the grid is fixed, with a warning when cells aren\'t square', (
      tester,
    ) async {
      final s = library();
      await open(tester, s);
      await openKeep(tester, s);
      expect(find.text('keep.png'), findsOneWidget);
      expect(find.text('Tom Cartos'), findsWidgets);
      expect(find.text('1000 B'), findsOneWidget);
      expect(find.text('1400 × 1000 px'), findsOneWidget);
      expect(find.text('Painted'), findsOneWidget, reason: 'the folder\'s tags');
      expect(find.byKey(const Key('grid-none')), findsOneWidget);

      await tapKey(tester, 'grid-edit');
      await tester.enterText(find.byKey(const Key('grid-width')), '20');
      await tester.enterText(find.byKey(const Key('grid-height')), 'abc');
      await tapKey(tester, 'grid-save');
      expect(find.byKey(const Key('grid-error')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('grid-height')), '14');
      await tester.enterText(find.byKey(const Key('grid-cell')), '70');
      await tapKey(tester, 'grid-save');
      // Saved, but the cells aren't square: it says so and lets it stand.
      final m = s.mapLibrary.maps['keep']!;
      expect([m['grid_width'], m['grid_height'], m['grid_px']], [20, 14, 70]);
      expect(find.textContaining('These dimensions imply cells of 70 × 71.43 px'), findsOneWidget);
      await tapKey(tester, 'grid-keep');
      expect(find.text('20 × 14 cells'), findsOneWidget);
      expect(find.text('Set manually'), findsOneWidget);

      await tapKey(tester, 'grid-edit');
      await tapKey(tester, 'grid-reset');
      expect(m['grid'], isNull);
      expect(find.byKey(const Key('grid-none')), findsOneWidget);

      await tapKey(tester, 'map-tags-edit');
      await tester.enterText(find.byKey(const Key('map-tags-input')), 'Night');
      await tapKey(tester, 'map-tags-save');
      expect(m['tags'], ['Night']);
      expect(find.text('Night'), findsOneWidget);

      await tapKey(tester, 'item-shelf');
      expect(find.byKey(const Key('map-title')), findsNothing);
    });

    testWidgets('previous and next walk its folder by name; back finds the gallery as left', (
      tester,
    ) async {
      final s = library();
      await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'folder-Tom Cartos');
      await tapKey(tester, 'sub-Tom Cartos/Caverns');
      await openMap(tester, 'cave');
      expect(find.text('1 of 2'), findsOneWidget);
      expect(tester.widget<IconButton>(find.byKey(const Key('map-prev'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('map-next')));
      await tester.pump();
      await drawn(tester);
      expect(find.text('deep.png'), findsOneWidget);
      expect(find.text('2 of 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await drawn(tester);
      expect(find.text('cave.png'), findsOneWidget);

      await tapKey(tester, 'map-back');
      expect(find.byKey(const Key('gallery-item-cave')), findsOneWidget, reason: 'still open');
    });

    testWidgets('it zooms, and says so when its picture can\'t load', (tester) async {
      final s = library();
      s.mapLibrary.broken.add('glade');
      await open(tester, s);
      await openKeep(tester, s);
      final viewer = find.byKey(const Key('zoom-viewer'));
      double scale() => tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      await tapKey(tester, 'zoom-in');
      expect(scale(), closeTo(1.5, 0.01));
      await tapKey(tester, 'zoom-out');
      expect(scale(), closeTo(1, 0.01));
      await tapKey(tester, 'zoom-in');
      await tapKey(tester, 'zoom-reset');
      expect(scale(), 1);

      await tapKey(tester, 'map-back');
      await tapKey(tester, 'sub-Tom Cartos/Forest');
      await tester.ensureVisible(find.byKey(const Key('gallery-item-glade')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('gallery-item-glade')));
      await tester.pump();
      await settleIo(tester, () => find.byKey(const Key('zoom-error')).evaluate().isNotEmpty);
      expect(find.text('This map could not be loaded.'), findsOneWidget);
    });

    testWidgets('downloads: the file, a version, and a Universal VTT', (tester) async {
      final s = library();
      s.mapLibrary.add(
        'Tom Cartos/Caverns/ford.png',
        id: 'ford',
        variants: [
          {
            'id': 'ford',
            'kind': '',
            'label': '',
            'filename': 'ford.png',
            'relative_path': '',
            'file_size': 1,
            'is_missing': false,
          },
          {
            'id': 'ford-n',
            'kind': 'gridless',
            'label': 'night',
            'filename': 'ford-night.png',
            'relative_path': '',
            'file_size': 1,
            'is_missing': false,
          },
        ],
      );
      s.mapLibrary.add('Tom Cartos/Caverns/ford-night.png', id: 'ford-n');
      final saves = await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'folder-Tom Cartos');
      await tapKey(tester, 'sub-Tom Cartos/Caverns');
      expect(find.text('1000 B · 2 versions'), findsOneWidget);
      await openMap(tester, 'ford');

      await tapKey(tester, 'map-download');
      expect(find.text('Main version'), findsOneWidget);
      expect(find.text('Gridless · night'), findsOneWidget);
      await tapKey(tester, 'download-ford-n');
      expect(saves.files.last.$1, 'ford-night.png');
      expect(utf8.decode(saves.files.last.$2), 'maps ford-n');
      await tapKey(tester, 'map-download');
      await tapKey(tester, 'download-uvtt');
      expect(saves.files.last.$1, 'ford.uvtt');
      expect(utf8.decode(saves.files.last.$2), 'uvtt ford');
      expect(find.text('Saved to /saved/ford.uvtt'), findsOneWidget);

      await tapKey(tester, 'map-versions');
      await tester.tap(find.byKey(const Key('version-ford-n')));
      await tester.pump();
      await drawn(tester);
      expect(find.byKey(const Key('map-title')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('map-title'))).data, 'ford-night.png');
    });

    testWidgets('PDF pages, archives, animated and Universal VTT maps', (tester) async {
      final s = library();
      final saves = await open(tester, s);
      await openMaps(tester);
      await tapKey(tester, 'folder-Atlas');
      await openMap(tester, 'world');
      expect(find.text('Page 1 of 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pdf-next')));
      await tester.pump();
      await drawn(tester);
      expect(find.text('Page 2 of 3'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await drawn(tester);
      expect(find.text('Page 3 of 3'), findsOneWidget);
      expect(s.requests.any((r) => r.url.path == '/api/maps/world/page/3'), isTrue);
      expect(find.byKey(const Key('download-uvtt')), findsNothing);

      // Atlas runs crypt, storm, world by name: back to the animated map,
      // which plays in the computer's own app.
      await tapKey(tester, 'map-prev');
      expect(find.text('Animated maps play in your video app.'), findsOneWidget);
      await tapKey(tester, 'map-play');
      expect(saves.opened.single.$1, 'storm');

      // A Universal VTT shows its picture and what it holds.
      await tester.tap(find.byKey(const Key('map-prev')));
      await tester.pump();
      await drawn(tester);
      expect(find.text('Universal VTT'), findsOneWidget);
      expect(find.text('34'), findsOneWidget, reason: 'walls and object walls');
      expect(find.text('20 × 14 cells'), findsOneWidget);

      await tapKey(tester, 'map-back');
      await tapKey(tester, 'folder-Packs');
      await tester.tap(find.byKey(const Key('gallery-item-pack')));
      await tester.pumpAndSettle();
      expect(find.textContaining('This is an archive file'), findsOneWidget);
      await tapKey(tester, 'map-archive-download');
      expect(saves.files.single.$1, 'pack.zip');
    });

    testWidgets('it is added to a campaign the user runs', (tester) async {
      final s = library();
      await open(tester, s);
      await openKeep(tester, s);
      await tapKey(tester, 'map-add-campaign');
      expect(find.byKey(const Key('add-campaign-c1')), findsOneWidget);
      expect(find.byKey(const Key('add-campaign-c2')), findsOneWidget);
      expect(find.byKey(const Key('add-campaign-c3')), findsNothing, reason: 'not theirs');
      await tapKey(tester, 'add-campaign-c1');
      await tapKey(tester, 'add-campaign-visibility');
      await tester.tap(find.text('GM only').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'add-campaign-confirm');
      expect(find.text('Added to Fridays.'), findsOneWidget);
      final linked = s.resources['c1']!.single;
      expect(linked['resource_type'], 'map');
      expect(linked['resource_id'], 'keep');
      expect(linked['visibility'], 'gm');
    });
  });

  testWidgets('a guest opens a shared map from their campaign, with no gallery', (tester) async {
    final s = library()..me = {'id': 'g1', 'username': 'g1', 'role': 'guest'};
    s.resources['c1'] = [
      {
        'id': 'r1',
        'resource_type': 'map',
        'resource_id': 'keep',
        'name': 'keep.png',
        'visibility': 'public',
        'sort_order': 0,
      },
    ];
    await open(
      tester,
      s,
      source: Source(
        id: 'a',
        name: 'grimoire.example',
        kind: SourceKind.remote,
        baseUrl: Uri.parse('https://grimoire.example'),
        credentials: const Credentials(accessToken: 'token-1', refreshToken: 'r'),
        username: 'g1',
        guest: true,
      ),
    );
    expect(find.text('Maps'), findsNothing);
    await tester.tap(find.byKey(const Key('campaign-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('keep.png'));
    await tester.pump();
    await drawn(tester);
    expect(find.byKey(const Key('map-title')), findsOneWidget);
    expect(find.byKey(const Key('map-position')), findsNothing);
    expect(find.byKey(const Key('map-add-campaign')), findsNothing);
    await tapKey(tester, 'map-back');
    expect(find.byKey(const Key('map-title')), findsNothing);
  });
}

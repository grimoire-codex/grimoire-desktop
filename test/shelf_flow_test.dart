import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_desktop/library/library_prefs.dart';

import 'support/fakes.dart';
import 'support/settings_helpers.dart' show writes;

Map<String, Object?> book(
  String id,
  String title, {
  String category = 'core',
  String folder = '',
  int pages = 10,
  int? year,
  List<String> genres = const [],
  List<String> tags = const [],
  String? productCode,
  String? addedAt,
  bool explicit = false,
  bool missing = false,
}) => {
  'id': id,
  'title': title,
  'category': category,
  'folder': folder,
  'page_count': pages,
  'year': year,
  'genres': genres,
  'tags': tags,
  'product_code': ?productCode,
  'added_at': ?addedAt,
  'is_explicit': explicit,
  'is_missing': missing,
  'indexed': true,
  'game_system_id': 'mo',
};

final _system = {
  'id': 'mo',
  'name': 'Mothership',
  'book_count': 6,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
  'category_depth': 2,
  'scope_path': 'books/Mothership',
  'urls': [
    {'label': 'Publisher', 'url': 'https://tuesdayknight.games'},
  ],
  'character_builder_urls': [
    {'label': '', 'url': 'https://builder.example'},
  ],
  'genres': ['Horror'],
  'tags': ['sci-fi'],
  'system_family': 'Mothership',
  'year': 2018,
};

final _books = [
  book(
    'pg',
    'Player Survival Guide',
    pages: 40,
    year: 2018,
    productCode: 'TKG001',
    genres: ['Horror'],
  ),
  book('wd', 'Warden Operations Manual', pages: 90, year: 2023, productCode: 'TKG002'),
  book(
    'dp',
    'Dead Planet',
    category: 'adventure',
    folder: 'Modules',
    pages: 60,
    year: 2019,
    tags: ['space'],
  ),
  book(
    'ah',
    'A Pound of Flesh',
    category: 'adventure',
    folder: 'Modules/Big',
    pages: 120,
    year: 2020,
  ),
  book(
    'gr',
    'Gradient Descent',
    category: 'adventure',
    pages: 50,
    year: 2018,
    tags: ['space', 'ai'],
  ),
  book(
    'zz',
    'Zine #1',
    category: 'magazine',
    pages: 8,
    addedAt: '2099-01-01T00:00:00',
    explicit: true,
  ),
];

Future<FakeGrimoire> open(
  WidgetTester tester, {
  String role = 'admin',
  List<Map<String, Object?>>? books,
  MemoryLibraryPrefsStore? prefs,
  List<Uri>? opened,
  List<String>? saved,
  void Function(FakeGrimoire)? setUp,
  bool tall = true,
}) async {
  useDesktopWindow(tester);
  // Tall enough that the whole shelf is built: it is drawn lazily.
  if (tall) tester.view.physicalSize = const Size(1400, 2600);
  final s = FakeGrimoire(systems: [_system], books: books ?? _books);
  s.me = {...s.me, 'role': role};
  setUp?.call(s);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      libraryPrefs: prefs,
      openUrl: (u) async {
        opened?.add(u);
        return true;
      },
      saveStream: (name, open) async {
        await open();
        saved?.add(name);
        return '/tmp/$name';
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mothership'));
  await tester.pumpAndSettle();
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> pick(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

/// The book titles on the shelf, top to bottom, left to right.
List<String> shelf(WidgetTester tester) {
  final tiles = find.byWidgetPredicate((w) => '${w.runtimeType}' == 'BookTile');
  final found =
      [
        for (final e in tiles.evaluate())
          (
            pos: tester.getTopLeft(find.byWidget(e.widget)),
            title: (e.widget as dynamic).book.title as String,
          ),
      ]..sort(
        (a, b) =>
            a.pos.dy != b.pos.dy ? a.pos.dy.compareTo(b.pos.dy) : a.pos.dx.compareTo(b.pos.dx),
      );
  return [for (final f in found) f.title];
}

void main() {
  testWidgets('by category, folders nested, each opened and closed', (tester) async {
    await open(tester);
    expect(find.text('Core Rulebooks'), findsOneWidget);
    expect(find.text('Adventures & Modules'), findsOneWidget);
    expect(find.text('Magazines & Zines'), findsOneWidget);
    // Categories in shelf order, each with its folders before its own books.
    expect(shelf(tester), [
      'Player Survival Guide',
      'Warden Operations Manual',
      'A Pound of Flesh',
      'Dead Planet',
      'Gradient Descent',
      'Zine #1',
    ]);
    expect(find.byKey(const Key('folder-adventure/Modules')), findsOneWidget);
    expect(find.byKey(const Key('folder-adventure/Modules/Big')), findsOneWidget);

    await tapKey(tester, 'folder-adventure/Modules');
    expect(shelf(tester), contains('Gradient Descent'));
    expect(shelf(tester), isNot(contains('Dead Planet')));
    expect(find.byKey(const Key('folder-adventure/Modules/Big')), findsNothing);
    await tapKey(tester, 'cat-core');
    expect(shelf(tester), isNot(contains('Player Survival Guide')));
    await tapKey(tester, 'cat-core');
    expect(shelf(tester).first, 'Player Survival Guide');
  });

  testWidgets('a long shelf opens with its categories closed, a small core kept', (tester) async {
    await open(
      tester,
      books: [
        book('c1', 'Core', pages: 1),
        for (var i = 0; i < 30; i++) book('a$i', 'Adventure $i', category: 'adventure'),
      ],
    );
    expect(shelf(tester), ['Core']);
    await tapKey(tester, 'cat-adventure');
    expect(shelf(tester), hasLength(greaterThan(5)));
  });

  testWidgets('sorted, as one list, and drawn as a list with badges', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    final s = await open(tester, prefs: prefs);
    await tapKey(tester, 'book-grouped');
    expect(prefs.saved.values.single['booksGrouped'], isFalse);
    expect(shelf(tester), [
      'A Pound of Flesh',
      'Dead Planet',
      'Gradient Descent',
      'Player Survival Guide',
      'Warden Operations Manual',
      'Zine #1',
    ]);
    // Date added reads newest first.
    await pick(tester, 'book-sort', 'Sort: Date added');
    expect(shelf(tester).first, 'Zine #1');
    expect(s.requests.last.url.queryParameters['order'], 'desc');
    await pick(tester, 'book-sort', 'Sort: Pages');
    expect(shelf(tester).first, 'Zine #1');
    await tapKey(tester, 'book-order');
    expect(shelf(tester).first, 'A Pound of Flesh');
    expect(s.requests.last.url.queryParameters['order'], 'desc');

    await tester.tap(find.byTooltip('List'));
    await tester.pumpAndSettle();
    expect(prefs.saved.values.single['bookView'], 'list');
    expect(find.text('TKG002'), findsOneWidget);
    expect(find.text('Indexed'), findsWidgets);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('18+'), findsOneWidget);
  });

  testWidgets('filters reach the server, as chips to take away', (tester) async {
    final s = await open(tester);
    await tapKey(tester, 'book-filters');
    await pick(tester, 'book-filter-genres', 'Horror');
    await tapKey(tester, 'book-filter-done');
    expect(shelf(tester), ['Player Survival Guide']);
    expect(find.text('Genre: Horror'), findsOneWidget);
    expect(
      s.requests.lastWhere((r) => r.url.path.endsWith('/book-groups')).url.queryParameters['genre'],
      'Horror',
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('active-genres')),
        matching: find.byTooltip('Remove filter'),
      ),
    );
    await tester.pumpAndSettle();
    expect(shelf(tester), hasLength(6));

    await tapKey(tester, 'book-filters');
    await pick(tester, 'book-filter-productCode', 'TKG…');
    expect(shelf(tester), ['Player Survival Guide', 'Warden Operations Manual']);
    await pick(tester, 'book-filter-productCode', 'All product codes');
    await tapKey(tester, 'book-filter-recent');
    expect(shelf(tester), ['Zine #1']);
    await tapKey(tester, 'book-filter-recent');
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('tag-group-add')), matching: find.byType(TextField)),
      'space',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(shelf(tester), ['Dead Planet', 'Gradient Descent']);
    await tapKey(tester, 'book-filter-done');
    expect(find.text('Filters (1)'), findsOneWidget);

    // Nothing left: said so, with a way back.
    await tapKey(tester, 'book-filters');
    await pick(tester, 'book-filter-genres', 'Horror');
    await tapKey(tester, 'book-filter-done');
    expect(find.text('No books match these filters.'), findsOneWidget);
    await tapKey(tester, 'shelf-clear');
    expect(shelf(tester), hasLength(6));
  });

  testWidgets('a saved book filter is where every shelf opens', (tester) async {
    await open(
      tester,
      setUp: (s) => s.browse.addFilter('books', 'Long reads', {
        'sort': 'page_count',
        'order': 'desc',
        'filters': {},
      }, isDefault: true),
    );
    await tapKey(tester, 'book-grouped');
    expect(shelf(tester).first, 'A Pound of Flesh');
    expect(find.text('Long reads'), findsOneWidget);
  });

  testWidgets('searching inside the system: titles and the pages', (tester) async {
    final s = await open(tester);
    await tester.enterText(find.byKey(const Key('system-search')), 'dead');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Matching books'), findsOneWidget);
    expect(shelf(tester), ['Dead Planet']);
    expect(find.byKey(const Key('hit-b1-2')), findsOneWidget);
    final search = s.requests.lastWhere((r) => r.url.path == '/api/search');
    expect(search.url.queryParameters['system_id'], 'mo');
    expect(find.byKey(const Key('book-sort')), findsNothing, reason: 'the shelf tools step aside');
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Matching books'), findsNothing);
    expect(shelf(tester), hasLength(6));
  });

  testWidgets('the header: favorite, pin, links, download, rescan', (tester) async {
    final opened = <Uri>[];
    final saved = <String>[];
    final s = await open(tester, opened: opened, saved: saved);
    expect(find.text('Mothership · 2018'), findsOneWidget);
    expect(find.text('Horror'), findsWidgets);
    await tapKey(tester, 'fav-system-mo');
    expect(s.browse.favorites, {'system:mo'});
    await tapKey(tester, 'system-pin');
    expect(s.browse.pins.single['target'], 'mo');
    await tapKey(tester, 'system-pin');
    expect(s.browse.pins, isEmpty);

    await tapKey(tester, 'system-links');
    await tester.tap(find.text('Character builder'));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'builder.example');

    await tapKey(tester, 'system-download');
    expect(saved, ['Mothership.zip']);
    expect(s.shelf.archives.single, {'type': 'system', 'id': 'mo', 'fmt': 'zip'});
    await tester.tap(find.byTooltip('Download Adventures & Modules'));
    await tester.pumpAndSettle();
    expect(s.shelf.archives.last, {
      'type': 'system_category',
      'id': 'mo',
      'category': 'adventure',
      'fmt': 'zip',
    });
    await tester.tap(find.byTooltip('Download Big'));
    await tester.pumpAndSettle();
    expect(s.shelf.archives.last['folder'], 'Modules/Big');

    await tapKey(tester, 'system-rescan');
    await tapKey(tester, 'rescan-start');
    expect(s.tools.rescans, ['new']);
    expect(writes(s).lastWhere((w) => w.$1 == 'POST /api/rescan').$2, {
      'scope': 'books/Mothership',
      'metadata_mode': 'new',
    });
    await tester.tap(find.byTooltip('Rescan Modules'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'rescan-start');
    expect(writes(s).lastWhere((w) => w.$1 == 'POST /api/rescan').$2, {
      'scope': 'books/Mothership/Adventures/Modules',
      'metadata_mode': 'new',
    }, reason: 'a folder rescans just its folder');
  });

  testWidgets('a GM tags folders but cannot rescan; a player only looks', (tester) async {
    final s = await open(tester, role: 'gm');
    expect(find.byKey(const Key('system-rescan')), findsNothing);
    expect(find.byTooltip('Rescan Modules'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('folder-adventure/Modules')),
        matching: find.byTooltip('Edit folder tags'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'starter');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(s.shelf.folderTags, {
      'mo/adventure/Modules': ['starter'],
    });
    expect(find.text('starter'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final p = await open(
      tester,
      role: 'player',
      setUp: (s) => s.shelf.folderTags['mo/adventure/Modules'] = ['starter'],
    );
    expect(find.text('starter'), findsOneWidget);
    expect(find.byTooltip('Edit folder tags'), findsNothing);
    expect(p.shelf.archives, isEmpty);
  });

  testWidgets('a long category pages in as it scrolls', (tester) async {
    final s = await open(
      tester,
      tall: false,
      books: [for (var i = 0; i < 130; i++) book('b$i', 'Book ${i.toString().padLeft(3, '0')}')],
    );
    bool asked(int offset) => s.requests.any(
      (r) => r.url.path.endsWith('/books') && r.url.queryParameters['offset'] == '$offset',
    );
    expect(asked(0), isTrue);
    expect(asked(60), isFalse);
    await tester.scrollUntilVisible(
      find.text('Book 125'),
      600,
      scrollable: find
          .descendant(of: find.byKey(const Key('system-scroll')), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    expect(asked(60), isTrue);
    expect(asked(120), isTrue);
    expect(find.text('Book 125'), findsOneWidget);
  });
}

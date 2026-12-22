import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_desktop/library/library_prefs.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(
  String id,
  String name, {
  int books = 2,
  int? year,
  List<String> genres = const [],
  List<String> tags = const [],
  String family = '',
  bool explicit = false,
  String container = '',
  int children = 0,
  String? parent,
  bool agnostic = false,
  bool onePage = false,
}) => {
  'id': id,
  'name': name,
  'book_count': books,
  'child_count': children,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': container,
  'game_type': 'ttrpg',
  'year': year,
  'genres': genres,
  'tags': tags,
  'system_family': family,
  'is_explicit': explicit,
  'parent_id': parent,
  'is_system_agnostic': agnostic,
  'is_one_page': onePage,
};

final _library = [
  sys('mo', 'Mothership', year: 2018, genres: ['Horror'], tags: ['sci-fi', 'classic']),
  sys('al', 'Alien', books: 9, year: 2019, genres: ['Horror'], explicit: true, tags: ['sci-fi']),
  sys('bl', 'Blades in the Dark', books: 4, year: 2017, family: 'Forged', tags: ['heist']),
  sys('du', 'Dune', books: 1, genres: ['Sci-fi'], family: 'Modiphius'),
];

Future<FakeGrimoire> open(
  WidgetTester tester, {
  List<Map<String, Object?>>? systems,
  MemoryLibraryPrefsStore? prefs,
  void Function(FakeGrimoire s)? setUp,
}) async {
  useDesktopWindow(tester);
  final s = FakeGrimoire(systems: systems ?? _library);
  setUp?.call(s);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      libraryPrefs: prefs,
    ),
  );
  await tester.pumpAndSettle();
  return s;
}

/// The system names in the grid, top left to bottom right.
List<String> grid(WidgetTester tester) {
  final cards = find.byWidgetPredicate((w) => '${w.runtimeType}' == 'SystemCard');
  final shown =
      [
        for (final e in cards.evaluate())
          (
            pos: tester.getTopLeft(find.byWidget(e.widget)),
            name: (e.widget as dynamic).system.name as String,
          ),
      ]..sort(
        (a, b) =>
            a.pos.dy != b.pos.dy ? a.pos.dy.compareTo(b.pos.dy) : a.pos.dx.compareTo(b.pos.dx),
      );
  return [for (final c in shown) c.name];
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

void main() {
  testWidgets('sorted, turned round and searched, the count following', (tester) async {
    await open(tester);
    expect(grid(tester), ['Alien', 'Blades in the Dark', 'Dune', 'Mothership']);
    expect(find.text('4 systems'), findsOneWidget);

    await pick(tester, 'sort', 'Sort: Books');
    expect(grid(tester), ['Dune', 'Mothership', 'Blades in the Dark', 'Alien']);
    await tapKey(tester, 'order');
    expect(grid(tester).first, 'Alien');
    await pick(tester, 'sort', 'Sort: Year');
    // Descending still, and a system with no year comes last.
    expect(grid(tester), ['Alien', 'Mothership', 'Blades in the Dark', 'Dune']);

    await tester.enterText(find.byKey(const Key('system-filter')), 'the');
    await tester.pumpAndSettle();
    expect(grid(tester), ['Mothership', 'Blades in the Dark']);
    expect(find.text('Displaying 2 of 4 systems'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('system-filter')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No systems match these filters.'), findsOneWidget);
    await tapKey(tester, 'no-match-clear');
    expect(grid(tester), hasLength(4));
    expect(find.text('4 systems'), findsOneWidget);
  });

  testWidgets('filters: a genre, tags as an expression, explicit, then cleared', (tester) async {
    await open(tester);
    await tapKey(tester, 'filters');
    await pick(tester, 'filter-genre', 'Horror');
    await pick(tester, 'filter-explicit', 'Hide explicit');
    await tapKey(tester, 'filter-done');
    expect(grid(tester), ['Mothership']);
    expect(find.text('Filters (2)'), findsOneWidget);
    expect(find.text('Genre: Horror'), findsOneWidget);
    expect(find.text('Explicit hidden'), findsOneWidget);
    // A chip takes its filter away.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('active-explicit')),
        matching: find.byTooltip('Remove filter'),
      ),
    );
    await tester.pumpAndSettle();
    expect(grid(tester), ['Alien', 'Mothership']);

    await tapKey(tester, 'filters');
    await pick(tester, 'filter-genre', 'None');
    expect(grid(tester), ['Blades in the Dark']);
    await pick(tester, 'filter-genre', 'All genres');
    // Tags: sci-fi, but not classic.
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('tag-group-add')), matching: find.byType(TextField)),
      'sci-fi',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(grid(tester), ['Alien', 'Mothership']);
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('tag-group-add')), matching: find.byType(TextField)),
      'classic',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await pick(tester, 'tag-group-mode-1', 'None of');
    expect(find.text('sci-fi AND NOT (classic)'), findsOneWidget);
    expect(grid(tester), ['Alien']);
    // Either tag will do inside one group.
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('tag-group-0-add')),
        matching: find.byType(TextField),
      ),
      'heist',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(grid(tester), ['Alien', 'Blades in the Dark']);
    await tapKey(tester, 'filter-clear');
    await tapKey(tester, 'filter-done');
    expect(grid(tester), hasLength(4));
    expect(find.text('Filters'), findsOneWidget);
  });

  testWidgets('saved filters: saved as the web saves them, applied, defaulted, deleted', (
    tester,
  ) async {
    final s = await open(
      tester,
      setUp: (s) => s.browse.addFilter('systems', 'Big ones', {
        'sort': 'book_count',
        'order': 'desc',
        'filters': {},
      }),
    );
    await tapKey(tester, 'filters');
    await pick(tester, 'filter-genre', 'Horror');
    await tester.enterText(find.byKey(const Key('filter-save-name')), 'Scary');
    await tester.pump();
    await tapKey(tester, 'filter-save');
    final saved = s.browse.filters.last;
    expect(saved['name'], 'Scary');
    expect(saved['state'], {
      'sort': 'name',
      'order': 'asc',
      'filters': {'genre': 'Horror'},
    });
    await tapKey(tester, 'filter-done');

    await tapKey(tester, 'saved-filters');
    await tapKey(tester, 'saved-Big ones');
    expect(grid(tester), ['Alien', 'Blades in the Dark', 'Mothership', 'Dune']);
    expect(find.text('Big ones'), findsOneWidget, reason: 'the menu names the filter in play');

    await tapKey(tester, 'saved-filters');
    await tapKey(tester, 'saved-default-Scary');
    expect(s.browse.filters.last['is_default'], isTrue);
    await tapKey(tester, 'saved-delete-Big ones');
    expect([for (final f in s.browse.filters) f['name']], ['Scary']);
  });

  testWidgets('the default saved filter is where the library opens', (tester) async {
    await open(
      tester,
      setUp: (s) => s.browse.addFilter('systems', 'Forged', {
        'sort': 'name',
        'order': 'asc',
        'filters': {'family': 'forged'},
      }, isDefault: true),
    );
    expect(grid(tester), ['Blades in the Dark']);
    expect(find.text('Family: forged'), findsOneWidget);
  });

  testWidgets('favorites: a heart on each card, and favorites only', (tester) async {
    final s = await open(tester, setUp: (s) => s.browse.favorites.add('system:du'));
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(const Key('fav-system-du')),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.favorite,
    );
    await tapKey(tester, 'fav-system-al');
    expect(s.browse.favorites, {'system:du', 'system:al'});
    await tapKey(tester, 'filters');
    await tapKey(tester, 'filter-favorites');
    await tapKey(tester, 'filter-done');
    expect(grid(tester), ['Alien', 'Dune']);
    await tapKey(tester, 'fav-system-du');
    expect(grid(tester), ['Alien']);

    // A refused favorite goes back as it was.
    s.browse.refuse.add('POST /api/favorites');
    await tapKey(tester, 'filters');
    await tapKey(tester, 'filter-favorites');
    await tapKey(tester, 'filter-done');
    await tapKey(tester, 'fav-system-mo');
    expect(find.text('Not now'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(const Key('fav-system-mo')),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.favorite_border,
    );
  });

  testWidgets('pins: a strip of pinned systems, unpinned from it', (tester) async {
    final s = await open(
      tester,
      setUp: (s) => s.browse.pins.addAll([
        {'id': 'p1', 'collection': 'systems', 'target': 'bl'},
        {'id': 'p2', 'collection': 'systems', 'target': 'gone'},
      ]),
    );
    expect(find.byKey(const Key('pin-bl')), findsOneWidget);
    expect(find.byKey(const Key('pin-gone')), findsNothing, reason: 'a system no longer here');
    expect(
      find.byWidgetPredicate((w) => w is InputChip && '${w.key}'.contains("'pin-")),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: find.byKey(const Key('pin-bl')), matching: find.byTooltip('Unpin')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-bl')), findsNothing);
    expect([for (final p in s.browse.pins) p['id']], ['p2']);
  });

  testWidgets('collections: special ones as chips, containers grouped or not', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    await open(
      tester,
      prefs: prefs,
      systems: [
        sys('dnd', 'D&D', books: 0, container: 'parent', children: 2),
        sys('5e', 'D&D 5e', parent: 'dnd'),
        sys('4e', 'D&D 4e', parent: 'dnd'),
        sys('mo', 'Mothership'),
        sys('ag', 'System Agnostic', agnostic: true),
      ],
    );
    expect(find.byKey(const Key('special-ag')), findsOneWidget);
    expect(grid(tester), ['D&D', 'Mothership']);
    expect(find.text('System collection'), findsOneWidget);
    await tapKey(tester, 'grouped');
    expect(grid(tester), ['D&D 4e', 'D&D 5e', 'Mothership']);
    expect(prefs.saved.values.single['systemsGrouped'], isFalse);
  });

  testWidgets('cards, compact or a list, remembered', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    await open(tester, prefs: prefs);
    await tester.tap(find.byTooltip('List'));
    await tester.pumpAndSettle();
    expect(prefs.saved.values.single['systemView'], 'list');
    // A list row says what the system is.
    expect(find.textContaining('9 books'), findsOneWidget);
    expect(grid(tester), ['Alien', 'Blades in the Dark', 'Dune', 'Mothership']);
    await tester.tap(find.byTooltip('Compact'));
    await tester.pumpAndSettle();
    expect(prefs.saved.values.single['systemView'], 'compact');

    // A new visit reads it back.
    await tester.pumpWidget(const SizedBox());
    await open(tester, prefs: prefs);
    final tile = tester.getSize(find.byKey(const ValueKey('al')));
    expect(tile.width, lessThan(130));
  });

  testWidgets('a long library has a letter rail that jumps', (tester) async {
    final names = [
      for (final l in 'ABCDEFGHKMPSTW'.split(''))
        for (var i = 0; i < 3; i++) '$l${'abc'[i]} Game',
    ];
    await open(
      tester,
      systems: [for (final (i, n) in names.indexed) sys('s$i', n, year: 1970 + i)],
    );
    expect(find.byKey(const Key('letter-rail')), findsOneWidget);
    expect(find.byKey(const Key('rail-W')), findsOneWidget);
    expect(find.text('Wa Game'), findsNothing, reason: 'far below the fold');
    await tester.tap(find.byKey(const Key('rail-W')));
    await tester.pumpAndSettle();
    expect(find.text('Wa Game'), findsOneWidget);
    expect(find.text('Aa Game'), findsNothing);

    // Sorted by year it runs by decade; by books it has none.
    await pick(tester, 'sort', 'Sort: Year');
    expect(find.byKey(const Key('rail-1970s')), findsOneWidget);
    expect(find.byKey(const Key('rail-2010s')), findsOneWidget);
    await pick(tester, 'sort', 'Sort: Books');
    expect(find.byKey(const Key('letter-rail')), findsNothing);
  });

  testWidgets('a short library has no rail', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('letter-rail')), findsNothing);
  });
}

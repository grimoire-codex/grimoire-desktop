import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_desktop/library/library_prefs.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(String id, String name) => {
  'id': id,
  'name': name,
  'book_count': 1,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
};

Map<String, Object?> book(String id, String title) => {
  'id': id,
  'title': title,
  'filename': '$title.pdf',
  'category': 'core',
  'page_count': 12,
  'game_system_id': 'mo',
};

Map<String, Object?> tag(
  String internal,
  String display,
  int count, {
  String category = 'shared',
}) => {
  'internal': internal,
  'display': display,
  'count': count,
  'category': category,
  'is_favorite': false,
};

Future<FakeGrimoire> open(
  WidgetTester tester, {
  String role = 'gm',
  MemoryLibraryPrefsStore? prefs,
  List<String>? saved,
  void Function(FakeGrimoire)? setUp,
}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1300);
  final s = FakeGrimoire(
    systems: [sys('mo', 'Mothership'), sys('al', 'Alien')],
    books: [book('pg', 'Player Survival Guide'), book('dp', 'Dead Planet')],
  );
  s.me = {...s.me, 'role': role};
  setUp?.call(s);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      libraryPrefs: prefs,
      saveStream: (name, open) async {
        await open();
        saved?.add(name);
        return '/tmp/$name';
      },
    ),
  );
  await tester.pumpAndSettle();
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> go(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_NavItem'),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('favorites: tags, then each kind; folded, and a heart that lets go', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    final s = await open(
      tester,
      prefs: prefs,
      setUp: (s) =>
          s.browse.favorites.addAll({'system:mo', 'book:pg', 'book:dp', 'map:m1', 'tag:sci-fi'}),
    );
    await go(tester, 'Favorites');
    expect(find.byKey(const Key('fav-tag-sci-fi')), findsOneWidget);
    expect(find.byKey(const Key('fav-section-system')), findsOneWidget);
    expect(find.byKey(const Key('fav-section-book')), findsOneWidget);
    expect(find.byKey(const Key('fav-section-map')), findsOneWidget);
    expect(find.byKey(const Key('fav-section-token')), findsNothing);
    expect(find.byKey(const Key('item-book-pg')), findsOneWidget);

    await tapKey(tester, 'fav-section-book');
    expect(find.byKey(const Key('item-book-pg')), findsNothing);
    expect(prefs.saved.values.single['favoritesFolded'], ['book']);
    await tapKey(tester, 'fav-section-book');

    await tapKey(tester, 'fav-book-dp');
    expect(s.browse.favorites.contains('book:dp'), isFalse);
    expect(find.byKey(const Key('item-book-dp')), findsNothing);

    // A book opens in the reader, a system its page, a tag its page.
    await tapKey(tester, 'item-book-pg');
    expect(find.byKey(const Key('page-field')), findsOneWidget);
    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mothership').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('system-scroll')), findsOneWidget);
    await go(tester, 'Favorites');
    await tapKey(tester, 'fav-tag-sci-fi');
    expect(find.byKey(const Key('tag-detail')), findsOneWidget);
  });

  testWidgets('no favorites yet says how to have some', (tester) async {
    await open(tester);
    await go(tester, 'Favorites');
    expect(find.textContaining('Nothing yet.'), findsOneWidget);
  });

  testWidgets('tags: grouped, found, sorted, favorites only', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    await open(
      tester,
      prefs: prefs,
      setUp: (s) {
        s.tags.addAll([
          tag('sci-fi', 'Sci-fi', 30),
          tag('horror', 'Horror', 9),
          tag('starter', 'Starter', 1, category: 'book'),
          tag('battle', 'Battle map', 2, category: 'map'),
        ]);
        s.browse.favorites.add('tag:starter');
      },
    );
    await go(tester, 'Tags');
    expect(find.byKey(const Key('tag-group-shared')), findsOneWidget);
    expect(find.byKey(const Key('tag-group-book')), findsOneWidget);
    double y(String k) => tester.getTopLeft(find.byKey(Key('tag-$k'))).dy;
    expect(y('horror'), lessThan(y('sci-fi')), reason: 'A to Z');
    await tester.tap(find.byKey(const Key('tags-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Most used').last);
    await tester.pumpAndSettle();
    expect(y('sci-fi'), lessThan(y('horror')), reason: 'most used first');
    expect(prefs.saved.values.single['tagsSort'], 'count');

    await tester.enterText(find.byKey(const Key('tags-filter')), 'sta');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tag-horror')), findsNothing);
    expect(find.byKey(const Key('tag-starter')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('tags-filter')), '');
    await tapKey(tester, 'tags-favorites');
    expect(find.byKey(const Key('tag-sci-fi')), findsNothing);
    expect(find.byKey(const Key('tag-starter')), findsOneWidget);
    await tapKey(tester, 'tags-favorites');
    await tapKey(tester, 'tag-group-shared');
    expect(find.byKey(const Key('tag-horror')), findsNothing, reason: 'folded');
  });

  testWidgets("a tag's page: what carries it, its folders, downloads, rename, delete", (
    tester,
  ) async {
    final saved = <String>[];
    final s = await open(
      tester,
      saved: saved,
      setUp: (s) {
        s.tags.add(tag('sci-fi', 'Sci-fi', 3));
        s.tagged['sci-fi'] = [
          {'item_type': 'system', 'item_id': 'mo', 'name': 'Mothership'},
          {'item_type': 'book', 'item_id': 'pg', 'title': 'Player Survival Guide'},
          for (var i = 0; i < 65; i++)
            {'item_type': 'map', 'item_id': 'm$i', 'filename': 'Map $i.png'},
        ];
        s.taggedFolders['sci-fi'] = [
          {'key': 'k1', 'path': 'maps/Space', 'count': 2, 'resource_type': 'map'},
        ];
        s.folderItems['maps/Space'] = [
          {'item_type': 'map', 'item_id': 'fs1', 'filename': 'Station.png'},
        ];
      },
    );
    await go(tester, 'Tags');
    await tapKey(tester, 'tag-sci-fi');
    expect(find.byKey(const Key('item-system-mo')), findsOneWidget);
    expect(find.byKey(const Key('item-book-pg')), findsOneWidget);
    expect(find.byKey(const Key('tag-download-system')), findsNothing, reason: 'nothing to pack');
    expect(find.byKey(const Key('tag-download-book')), findsOneWidget);
    await tapKey(tester, 'tag-download');
    expect(saved, ['Sci-fi.zip']);
    await tapKey(tester, 'tag-download-map');
    expect(saved.last, 'Sci-fi - Maps.zip');

    // Maps come a page at a time.
    expect(find.text('Show more (5 left)'), findsOneWidget);
    await tapKey(tester, 'tag-folder-maps/Space');
    expect(find.byKey(const Key('item-map-fs1')), findsOneWidget);
    await tapKey(tester, 'tag-more');
    expect(find.byKey(const Key('tag-more')), findsNothing);

    await tester.drag(find.byKey(const Key('tag-detail')), const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tapKey(tester, 'tag-rename');
    await tester.enterText(find.byKey(const Key('tag-rename-name')), 'Science Fiction');
    await tapKey(tester, 'tag-rename-save');
    expect(s.tagChanges, ['rename sci-fi Science Fiction']);
    expect(find.text('Renamed to Science Fiction.'), findsOneWidget);
    expect(find.byKey(const Key('tag-science-fiction')), findsOneWidget);

    // Changing one's mind keeps it.
    await tapKey(tester, 'tag-delete');
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(s.tagChanges, hasLength(1));
    await tapKey(tester, 'tag-delete');
    await tester.tap(find.text('Delete tag').last);
    await tester.pumpAndSettle();
    expect(s.tagChanges.last, 'delete science-fiction');
    expect(find.text('Pick a tag to see what carries it.'), findsOneWidget);
  });

  testWidgets('a player sees a tag but cannot rename or delete it', (tester) async {
    await open(
      tester,
      role: 'player',
      setUp: (s) {
        s.tags.add(tag('sci-fi', 'Sci-fi', 1));
        s.tagged['sci-fi'] = [
          {'item_type': 'book', 'item_id': 'pg', 'title': 'Player Survival Guide'},
        ];
      },
    );
    await go(tester, 'Tags');
    await tapKey(tester, 'tag-sci-fi');
    expect(find.byKey(const Key('item-book-pg')), findsOneWidget);
    expect(find.byKey(const Key('tag-rename')), findsNothing);
    expect(find.byKey(const Key('tag-delete')), findsNothing);
  });
}

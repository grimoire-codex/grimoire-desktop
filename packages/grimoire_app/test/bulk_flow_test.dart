import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(
  String id,
  String name, {
  int books = 2,
  String container = '',
  String family = '',
}) => {
  'id': id,
  'name': name,
  'book_count': books,
  'child_count': container.isEmpty ? 0 : 2,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': container,
  'game_type': 'ttrpg',
  'system_family': family,
  'tags': <String>[],
  'genres': <String>[],
  'description': '',
};

Map<String, Object?> book(String id, String title, {String publisher = ''}) => {
  'id': id,
  'title': title,
  'filename': '$title.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': 10,
  'indexed': true,
  'game_system_id': 'mo',
  'game_type': 'ttrpg',
  'publisher': publisher,
  'tags': <String>[],
  'genres': <String>[],
  'authors': <String>[],
};

final _systems = [
  sys('mo', 'Mothership'),
  sys('al', 'Alien'),
  sys('bl', 'Blades in the Dark'),
  sys('dnd', 'Dungeons & Dragons', books: 0, container: 'parent'),
];

final _books = [
  book('a', 'Alpha'),
  book('b', 'Bravo', publisher: 'Old Press'),
  book('c', 'Charlie'),
];

Future<FakeGrimoire> open(WidgetTester tester, {String role = 'gm', String? into}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1400);
  final s = FakeGrimoire(
    systems: _systems.map((x) => {...x}).toList(),
    books: _books.map((x) => {...x}).toList(),
  );
  s.me = {...s.me, 'role': role};
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
    ),
  );
  await tester.pumpAndSettle();
  if (into != null) {
    await tester.tap(find.text(into).first);
    await tester.pumpAndSettle();
  }
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

String count(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('bulk-count'))).data!;

void main() {
  testWidgets('picking systems: a click each, a Shift range, all, never a collection', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const Key('bulk-bar')), findsNothing);
    await tapKey(tester, 'select-systems');
    expect(count(tester), '0 selected');
    await tester.tap(find.text('Alien'));
    await tester.pumpAndSettle();
    expect(count(tester), '1 selected');
    // Shift-click: everything from Alien to Mothership.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(find.text('Mothership'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(count(tester), '3 selected');
    await tester.tap(find.text('Blades in the Dark'));
    await tester.pumpAndSettle();
    expect(count(tester), '2 selected');
    await tapKey(tester, 'bulk-all');
    expect(count(tester), '3 selected', reason: 'the collection is never picked');
    // A collection still opens while picking.
    await tester.tap(find.text('Dungeons & Dragons'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('system-scroll')), findsOneWidget);
  });

  testWidgets('tags added to every system picked', (tester) async {
    final s = await open(tester);
    await tapKey(tester, 'select-systems');
    await tapKey(tester, 'bulk-all');
    await tester.enterText(find.byKey(const Key('bulk-tags')), 'bad/tag');
    await tapKey(tester, 'bulk-add-tags');
    expect(s.shelf.bulk, isEmpty);
    expect(find.text('A tag cannot contain / or \\.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bulk-tags')), 'sci-fi, favourite');
    await tapKey(tester, 'bulk-add-tags');
    expect(s.shelf.bulk.single.$1, '/api/systems/bulk/tags');
    expect(s.shelf.bulk.single.$2, {
      'ids': ['al', 'bl', 'mo'],
      'tags': ['sci-fi', 'favourite'],
    });
    expect(find.text('Tagged 3.'), findsOneWidget);
    await tapKey(tester, 'select-systems');
    expect(find.byKey(const Key('bulk-bar')), findsNothing, reason: 'done picking');
  });

  testWidgets('bulk edit: one after another, applied to all, saved together', (tester) async {
    final s = await open(tester, into: 'Mothership');
    await tapKey(tester, 'select-books');
    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Bravo'));
    await tester.tap(find.text('Charlie'));
    await tester.pumpAndSettle();
    expect(count(tester), '3 selected');
    // Each pick shows its tick at once.
    expect(find.byIcon(Icons.check_box), findsNWidgets(3));
    await tapKey(tester, 'bulk-edit');
    expect(find.byKey(const Key('bulk-editor')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('bulk-position'))).data, '1 of 3');

    // Alpha: a publisher and a year, given to all.
    await tester.enterText(find.byKey(const Key('field-Publisher')), 'Tuesday Knight Games');
    await tester.enterText(find.byKey(const Key('field-Year')), '2018');
    await tester.pumpAndSettle();
    await tapKey(tester, 'bulk-apply-all');
    await tapKey(tester, 'apply-publisher');
    await tapKey(tester, 'apply-year');
    await tapKey(tester, 'apply-all-go');
    // Bravo has them now; its title is its own.
    await tapKey(tester, 'bulk-next');
    expect(tester.widget<Text>(find.byKey(const Key('bulk-position'))).data, '2 of 3');
    expect(
      tester.widget<TextField>(find.byKey(const Key('field-Publisher'))).controller!.text,
      'Tuesday Knight Games',
    );
    await tester.enterText(find.byKey(const Key('field-Title')), 'Bravo 2e');
    await tester.pumpAndSettle();
    expect(find.text('Save all (3 changed)'), findsOneWidget);
    await tapKey(tester, 'bulk-save');
    expect(s.shelf.bulk.single.$1, '/api/books/bulk');
    expect(s.shelf.bulk.single.$2, {
      'items': [
        {'id': 'a', 'publisher': 'Tuesday Knight Games', 'year': 2018},
        {'id': 'b', 'title': 'Bravo 2e', 'publisher': 'Tuesday Knight Games', 'year': 2018},
        {'id': 'c', 'publisher': 'Tuesday Knight Games', 'year': 2018},
      ],
    });
    expect(find.byKey(const Key('bulk-editor')), findsNothing);
    expect(find.text('Saved 3.'), findsOneWidget);
    expect(find.text('Bravo 2e'), findsOneWidget, reason: 'the shelf reloads');
  });

  testWidgets('bulk edit: a bad date found first, refusals named, unsaved asked about', (
    tester,
  ) async {
    final s = await open(tester, into: 'Mothership');
    s.shelf.bulkRefuse['c'] = 'The file is read-only.';
    await tapKey(tester, 'select-books');
    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Bravo'));
    await tester.tap(find.text('Charlie'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'bulk-edit');
    await tester.enterText(find.byKey(const Key('field-ISBN')), '978');
    // Bravo is left as it is.
    await tapKey(tester, 'bulk-next');
    await tapKey(tester, 'bulk-next');
    await tester.enterText(find.byKey(const Key('field-Month')), '14');
    await tester.enterText(find.byKey(const Key('field-Year')), '2020');
    await tapKey(tester, 'bulk-prev');
    await tapKey(tester, 'bulk-save');
    expect(find.text('Charlie: The month should be 1 to 12.'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('bulk-position'))).data, '3 of 3');
    await tester.enterText(find.byKey(const Key('field-Month')), '4');
    await tapKey(tester, 'bulk-save');
    expect(
      [for (final i in s.shelf.bulk.single.$2['items']! as List) (i as Map)['id']],
      ['a', 'c'],
      reason: 'only the ones changed',
    );
    expect(find.textContaining('Charlie: The file is read-only.'), findsOneWidget);
    expect(find.byKey(const Key('bulk-editor')), findsOneWidget, reason: 'kept open to see why');

    // Leaving with edits asks first.
    await tapKey(tester, 'bulk-cancel');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bulk-editor')), findsOneWidget);
  });

  testWidgets('books picked go to a campaign together', (tester) async {
    final s = await open(tester, into: 'Mothership');
    s.campaigns.add({
      'id': 'c1',
      'name': 'Thursday Game',
      'owner_id': 'u1',
      'is_gm_campaign': true,
      'status': 'active',
    });
    await tapKey(tester, 'select-books');
    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Charlie'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'bulk-campaign');
    expect(find.text('Thursday Game'), findsWidgets);
  });

  testWidgets('a player picks nothing', (tester) async {
    await open(tester, role: 'player', into: 'Mothership');
    expect(find.byKey(const Key('select-books')), findsNothing);
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('select-systems')), findsNothing);
  });
}

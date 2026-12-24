import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(String id, String name, {int books = 1, String? parent}) => {
  'id': id,
  'name': name,
  'book_count': books,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
  'parent_id': parent,
  'system_family': '',
  'publishers': [
    {'name': 'Tuesday Knight Games', 'url': ''},
  ],
};

Map<String, Object?> book(String id, String title, {String system = 'mo'}) => {
  'id': id,
  'title': title,
  'filename': '$title.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': 10,
  'indexed': true,
  'game_system_id': system,
  'game_type': 'ttrpg',
  'genres': <String>[],
  'tags': ['sci-fi'],
  'authors': ['Sean McCoy'],
  'year': 2018,
  'access_level': null,
  'effective_access_level': '',
};

Future<FakeGrimoire> open(
  WidgetTester tester, {
  String role = 'gm',
  List<Map<String, Object?>>? systems,
  List<Map<String, Object?>>? books,
  String system = 'Mothership',
}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1600);
  final s = FakeGrimoire(
    systems: systems ?? [sys('mo', 'Mothership')],
    books: books ?? [book('pg', 'Player Survival Guide')],
  );
  s.me = {...s.me, 'role': role};
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      pickImage: () async =>
          const Upload([1, 2, 3], filename: 'cover.png', contentType: 'image/png'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(system).first);
  await tester.pumpAndSettle();
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> addChip(WidgetTester tester, String label, String value) async {
  await type(tester, '$label-input', value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

Future<void> editBook(WidgetTester tester, String id) async {
  await tapKey(tester, 'book-menu-$id');
  await tapKey(tester, 'book-action-edit');
}

void main() {
  testWidgets('a GM edits a book: only what changed is saved', (tester) async {
    final s = await open(tester);
    await editBook(tester, 'pg');
    expect(find.byKey(const Key('book-editor')), findsOneWidget);
    expect(find.byKey(const Key('field-access')), findsNothing, reason: "an admin's");

    await type(tester, 'field-Title', 'Player Survival Guide 2e');
    await tapKey(tester, 'field-category');
    await tester.tap(find.text('Adventures & Modules').last);
    await tester.pumpAndSettle();
    await addChip(tester, 'Genres', 'Horror');
    await addChip(tester, 'Tags', 'bad/tag');
    expect(find.text('A tag cannot contain / or \\.'), findsOneWidget);
    await addChip(tester, 'Tags', 'classic, starter');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('Tags-chip-sci-fi')),
        matching: find.byTooltip('Remove'),
      ),
    );
    await tester.pumpAndSettle();
    await type(tester, 'field-Authors', 'Sean McCoy, Luke Gearing ,');
    await type(tester, 'field-Month', '13');
    await tapKey(tester, 'editor-save');
    expect(find.text('The month should be 1 to 12.'), findsOneWidget);
    expect(s.shelf.edits, isEmpty);
    await type(tester, 'field-Month', '7');
    await type(tester, 'Links-name-0', 'Publisher');
    await type(tester, 'Links-url-0', 'https://tkg.example');
    await tapKey(tester, 'field-explicit');
    await tapKey(tester, 'editor-save');

    expect(s.shelf.edits.single.$1, 'PATCH /api/books/pg');
    expect(s.shelf.edits.single.$2, {
      'title': 'Player Survival Guide 2e',
      'category': 'adventure',
      'genres': ['Horror'],
      'tags': ['classic', 'starter'],
      'urls': [
        {'label': 'Publisher', 'url': 'https://tkg.example'},
      ],
      'authors': ['Sean McCoy', 'Luke Gearing'],
      'month': 7,
      'is_explicit': true,
    });
    expect(find.byKey(const Key('book-editor')), findsNothing);
    expect(find.text('Player Survival Guide 2e'), findsOneWidget, reason: 'the shelf reloads');
  });

  testWidgets('a category of its own is saved as a slug', (tester) async {
    final s = await open(tester);
    await editBook(tester, 'pg');
    await tapKey(tester, 'field-category');
    await tester.tap(find.text('Another…').last);
    await tester.pumpAndSettle();
    await type(tester, 'field-Category', 'GM Tools & Tables');
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits.single.$2, {'category': 'gm-tools-tables'});
  });

  testWidgets('saving nothing changed saves nothing', (tester) async {
    final s = await open(tester);
    await editBook(tester, 'pg');
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits, isEmpty);
    expect(find.byKey(const Key('book-editor')), findsNothing);
  });

  testWidgets('an admin decides who sees a book, inherit sent as such', (tester) async {
    final s = await open(tester, role: 'admin');
    await editBook(tester, 'pg');
    expect(find.text('Now: Everyone'), findsOneWidget);
    await tapKey(tester, 'field-access');
    await tester.tap(find.text('Admins only').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits.last.$2, {'access_level': 'admin'});

    await editBook(tester, 'pg');
    await tapKey(tester, 'field-access');
    await tester.tap(find.text('As its category and system say').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits.last.$2, {'access_level': 'inherit'});
  });

  testWidgets("a book's cover: uploaded, then the first page again", (tester) async {
    final s = await open(tester);
    await editBook(tester, 'pg');
    expect(find.byKey(const Key('cover-remove')), findsNothing);
    await tapKey(tester, 'cover-upload');
    expect(s.shelf.covers, ['upload book pg']);
    expect(find.byKey(const Key('cover-remove')), findsOneWidget);
    await tapKey(tester, 'cover-remove');
    expect(s.shelf.covers.last, 'remove book pg');
  });

  testWidgets('a GM edits a system: renamed, with a family, publishers and a cover book', (
    tester,
  ) async {
    final s = await open(tester);
    await tapKey(tester, 'system-edit');
    expect(find.byKey(const Key('system-editor')), findsOneWidget);
    expect(find.byKey(const Key('system-delete')), findsNothing, reason: 'it holds a book');
    await type(tester, 'field-Name', 'Mothership 1e');
    await type(tester, 'field-System family', 'Powered');
    await tester.tap(find.text('Powered by the Apocalypse').last);
    await tester.pumpAndSettle();
    await type(tester, 'Publishers-url-0', 'https://tkg.example');
    // A publisher with no name is no publisher.
    await tapKey(tester, 'Publishers-add');
    await type(tester, 'Publishers-url-1', 'https://nameless.example');
    await type(tester, 'field-Year', '2018');
    await addChip(tester, 'Dice and materials', 'd20');
    await tapKey(tester, 'field-cover-book');
    await tester.tap(find.text('Player Survival Guide').last);
    await tester.pumpAndSettle();
    await type(tester, 'field-Name', '');
    await tapKey(tester, 'editor-save');
    expect(find.text('A system needs a name.'), findsOneWidget);
    await type(tester, 'field-Name', 'Mothership 1e');
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits.single.$2, {
      'name': 'Mothership 1e',
      'publishers': [
        {'name': 'Tuesday Knight Games', 'url': 'https://tkg.example'},
      ],
      'dice_materials': ['d20'],
      'system_family': 'Powered by the Apocalypse',
      'year': 2018,
      'cover_book_id': 'pg',
    });
    expect(find.text('Mothership 1e'), findsWidgets, reason: 'the page shows the new name');
  });

  testWidgets('an empty system is deleted; one a campaign uses says why not', (tester) async {
    final empty = {
      ...sys('es', 'Empty Shelf', books: 0, parent: 'dnd'),
      'parent_name': 'Dungeons & Dragons',
    };
    final used = {
      ...sys('used', 'Used Shelf', books: 0, parent: 'dnd'),
      'parent_name': 'Dungeons & Dragons',
    };
    final s = await open(
      tester,
      role: 'admin',
      system: 'Dungeons & Dragons',
      systems: [
        {
          ...sys('dnd', 'Dungeons & Dragons', books: 0),
          'container_kind': 'parent',
          'child_count': 2,
          'children': [empty, used],
        },
        empty,
        used,
      ],
    );
    s.shelf.usedSystems.add('used');
    await tester.tap(find.text('Used Shelf'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'system-edit');
    await tapKey(tester, 'system-delete');
    await tester.tap(find.text('Delete system').last);
    await tester.pumpAndSettle();
    expect(find.text('A campaign uses this system.'), findsOneWidget);
    expect(s.systems.any((x) => x['id'] == 'used'), isTrue);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dungeons & Dragons').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empty Shelf'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'system-edit');
    // Changing one's mind keeps it.
    await tapKey(tester, 'system-delete');
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(s.systems.any((x) => x['id'] == 'es'), isTrue);
    expect(find.byKey(const Key('system-editor')), findsOneWidget);
    await tapKey(tester, 'system-delete');
    await tester.tap(find.text('Delete system').last);
    await tester.pumpAndSettle();
    expect(s.systems.any((x) => x['id'] == 'es'), isFalse);
    expect(find.text('Deleted Empty Shelf.'), findsOneWidget);
    // Back to the collection it was in.
    expect(find.byKey(const Key('children-count')), findsOneWidget);
  });

  testWidgets('a player has no editors', (tester) async {
    await open(tester, role: 'player');
    expect(find.byKey(const Key('system-edit')), findsNothing);
    await tapKey(tester, 'book-menu-pg');
    expect(find.byKey(const Key('book-action-edit')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  });
}

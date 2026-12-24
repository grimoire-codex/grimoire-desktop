import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/library/library_prefs.dart';

import 'support/fakes.dart';

Map<String, Object?> book(
  String id,
  String title, {
  int pages = 10,
  bool reocr = false,
  bool indexed = true,
  int variants = 0,
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'title': title,
  'filename': '$title.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': pages,
  'indexed': indexed,
  'can_reocr': reocr,
  'variant_count': variants,
  'game_system_id': 'mo',
  ...extra,
};

final _system = {
  'id': 'mo',
  'name': 'Mothership',
  'book_count': 3,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
};

final _books = [
  book(
    'pg',
    'Player Survival Guide',
    variants: 1,
    extra: {
      'authors': ['Sean McCoy'],
      'publisher': 'Tuesday Knight Games',
      'year': 2018,
      'month': 7,
      'isbn': '978-1',
      'file_size': 2 * 1024 * 1024,
      'relative_path': 'books/Mothership/Core/Player Survival Guide.pdf',
      'linked_systems': [
        {'id': 'x', 'name': 'Another System', 'game_type': 'ttrpg'},
      ],
      'variants': [
        {
          'id': 'pg-pf',
          'kind': 'printer-friendly',
          'label': '',
          'filename': 'Player Survival Guide (Printer).pdf',
          'file_size': 1,
          'relative_path': 'x',
        },
      ],
    },
  ),
  book('sc', 'Scanned Module', reocr: true),
  book('new', 'Not Yet Read', indexed: false),
];

Future<FakeGrimoire> open(
  WidgetTester tester, {
  String role = 'admin',
  MemoryLibraryPrefsStore? prefs,
  List<String>? saved,
}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1600);
  final s = FakeGrimoire(systems: [_system], books: _books, pageCount: 10);
  s.me = {...s.me, 'role': role};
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

Future<void> menu(WidgetTester tester, String bookId, String action) async {
  await tapKey(tester, 'book-menu-$bookId');
  await tapKey(tester, 'book-action-$action');
}

Future<void> goTo(WidgetTester tester, int page) async {
  await tester.enterText(find.byKey(const Key('page-field')), '$page');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

String pageShown(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(const Key('page-field'))).controller!.text;

void main() {
  testWidgets('reading progress: kept, shown, resumed, and reset', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    await open(tester, prefs: prefs);
    expect(find.byKey(const Key('reading-progress')), findsNothing);
    await tester.tap(find.text('Player Survival Guide'));
    await tester.pumpAndSettle();
    expect(pageShown(tester), '1');
    await goTo(tester, 4);
    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();

    // On the shelf: a bar on its cover, and the page in a list row.
    expect(find.byKey(const Key('reading-progress')), findsOneWidget);
    await tester.tap(find.byTooltip('List'));
    await tester.pumpAndSettle();
    expect(find.textContaining('p. 4 / 10'), findsOneWidget);
    final kept = prefs.saved.entries.firstWhere((e) => e.key.startsWith('reading:')).value;
    expect(kept['pages'], {'pg': 4});

    // It opens where it was left.
    await tester.tap(find.text('Player Survival Guide'));
    await tester.pumpAndSettle();
    expect(pageShown(tester), '4');
    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();

    await menu(tester, 'pg', 'reset');
    expect(find.textContaining('opens at its first page'), findsOneWidget);
    expect(find.byKey(const Key('reading-progress')), findsNothing);
    await tester.tap(find.text('Player Survival Guide'));
    await tester.pumpAndSettle();
    expect(pageShown(tester), '1');
  });

  testWidgets('recently opened: on the library, opened where left, taken off', (tester) async {
    await open(tester);
    for (final (title, page) in [('Scanned Module', 3), ('Player Survival Guide', 7)]) {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      await goTo(tester, page);
      await tester.tap(find.byTooltip('Back (Esc)'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    expect(find.text('RECENTLY OPENED'), findsOneWidget);
    // The last opened first.
    final first = tester.getTopLeft(find.byKey(const Key('recent-pg'))).dx;
    expect(first, lessThan(tester.getTopLeft(find.byKey(const Key('recent-sc'))).dx));
    expect(find.text('p. 7 / 10'), findsOneWidget);

    await tester.tap(find.text('Scanned Module'));
    await tester.pumpAndSettle();
    expect(pageShown(tester), '3');
    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'recent-remove-sc');
    expect(find.byKey(const Key('recent-sc')), findsNothing);
    await tapKey(tester, 'recent-toggle');
    expect(find.byKey(const Key('recent-pg')), findsNothing);
    expect(find.text('RECENTLY OPENED'), findsOneWidget, reason: 'folded, not gone');
  });

  testWidgets('the menu: details, favorite, download, versions', (tester) async {
    final saved = <String>[];
    final s = await open(tester, saved: saved);
    await menu(tester, 'pg', 'details');
    expect(find.byKey(const Key('book-details')), findsOneWidget);
    String detail(String label) =>
        tester.widget<SelectableText>(find.byKey(Key('detail-$label'))).data!;
    expect(detail('Authors'), 'Sean McCoy');
    expect(detail('Published'), '2018-07');
    expect(detail('Size'), '2.0 MB');
    expect(detail('Also on'), 'Another System');
    expect(detail('Format'), 'PDF');
    expect(detail('Category'), 'Core Rulebooks');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await menu(tester, 'pg', 'favorite');
    expect(s.browse.favorites, {'book:pg'});

    await menu(tester, 'pg', 'download');
    expect(saved, ['Player Survival Guide.pdf']);
    expect(s.shelf.downloads, ['pg']);

    await menu(tester, 'pg', 'versions');
    expect(find.text('Main version'), findsOneWidget);
    expect(find.text('Printer friendly'), findsOneWidget);
    await tapKey(tester, 'version-download-pg-pf');
    expect(saved.last, 'Player Survival Guide (Printer).pdf');
    expect(s.shelf.downloads.last, 'pg-pf');
  });

  testWidgets('right-click opens the same menu', (tester) async {
    await open(tester);
    await tester.tap(find.text('Scanned Module'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book-action-details')), findsOneWidget);
    expect(find.byKey(const Key('book-action-reset')), findsNothing, reason: 'never opened');
  });

  testWidgets('a GM reads a book again; a player is not offered it', (tester) async {
    final s = await open(tester, role: 'gm');
    await menu(tester, 'sc', 'reocr');
    await tester.enterText(find.byKey(const Key('reocr-dpi')), '9000');
    await tapKey(tester, 'reocr-run');
    expect(find.text('Use a resolution from 72 to 600, or leave it blank.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('reocr-dpi')), '300');
    await tapKey(tester, 'reocr-run');
    expect(s.shelf.bookJobs, ['reindex sc 300']);
    expect(find.textContaining('Re-OCR queued'), findsOneWidget);

    // A text PDF is re-scanned instead; one never read has nothing to redo.
    await menu(tester, 'pg', 'rescan');
    expect(s.shelf.bookJobs.last, 'rescan pg');
    await tapKey(tester, 'book-menu-new');
    expect(find.byKey(const Key('book-action-rescan')), findsNothing);
    expect(find.byKey(const Key('book-action-reocr')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await open(tester, role: 'player');
    await tapKey(tester, 'book-menu-sc');
    expect(find.byKey(const Key('book-action-reocr')), findsNothing);
    expect(find.byKey(const Key('book-action-download')), findsOneWidget);
  });
}

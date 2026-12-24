import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(String id, String name, {String? codexId}) => {
  'id': id,
  'name': name,
  'book_count': 1,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
  'codex_id': codexId,
  'description': '',
};

Map<String, Object?> book({String? codexId}) => {
  'id': 'pg',
  'title': 'Player Survival Guide',
  'filename': 'Guide.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': 10,
  'indexed': true,
  'game_system_id': 'mo',
  'game_type': 'ttrpg',
  'publisher': 'Old Press',
  'isbn': '',
  'authors': <String>[],
  'codex_id': codexId,
};

Future<FakeGrimoire> open(
  WidgetTester tester, {
  String? bookCodex,
  String? systemCodex,
  void Function(FakeGrimoire)? setUp,
}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 2000);
  final s = FakeGrimoire(
    systems: [sys('mo', 'Mothership', codexId: systemCodex)],
    books: [book(codexId: bookCodex)],
  );
  s.me = {...s.me, 'role': 'gm'};
  setUp?.call(s);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      openUrl: (u) async => true,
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

Future<void> editBook(WidgetTester tester) async {
  await tapKey(tester, 'book-menu-pg');
  await tapKey(tester, 'book-action-edit');
}

void sources(FakeGrimoire s) => s.metadata
  ..sources['books'] = [
    {'id': 'dtrpg', 'name': 'DriveThruRPG', 'supports_paste': true, 'description': 'Store pages'},
    {'id': 'codex', 'name': 'Grimoire Codex DB', 'supports_paste': false},
  ]
  ..found['dtrpg'] = [
    {
      'identity': 'p1',
      'label': 'Mothership Player Survival Guide',
      'url': 'https://dtrpg/p1',
      'score': 0.9,
    },
  ]
  ..details['p1'] = {
    'isbn': '978-1-7',
    'publisher': 'Tuesday Knight Games',
    'authors': ['Sean McCoy'],
    'title': 'Player Survival Guide',
  }
  ..details['https://dtrpg/p2'] = {'year': 2018};

void main() {
  testWidgets('no source, no Fetch button; the Codex off, no panel', (tester) async {
    await open(tester, setUp: (s) => s.catalogue.codexEnabled = false);
    await editBook(tester);
    expect(find.byKey(const Key('fetch-metadata')), findsNothing);
    expect(find.byKey(const Key('codex-panel')), findsNothing);
  });

  testWidgets('fetch: search, pick, review (filled ones unticked), apply into the form', (
    tester,
  ) async {
    final s = await open(tester, setUp: sources);
    await editBook(tester);
    await tapKey(tester, 'fetch-metadata');
    expect(find.text('Store pages'), findsOneWidget);
    // The search starts from the title.
    expect(
      tester.widget<TextField>(find.byKey(const Key('fetch-query'))).controller!.text,
      'Player Survival Guide',
    );
    await tapKey(tester, 'fetch-search');
    await tapKey(tester, 'match-p1');
    CheckboxListTile row(String f) => tester.widget(find.byKey(Key('fetch-field-$f')));
    expect(row('isbn').value, isTrue, reason: 'new to the book');
    expect(row('authors').value, isTrue);
    expect(row('publisher').value, isFalse, reason: 'it differs from what the book has');
    expect(row('title').onChanged, isNull, reason: 'already the same');
    expect(find.text('Now: Old Press'), findsOneWidget);
    await tapKey(tester, 'fetch-field-authors');
    await tapKey(tester, 'fetch-field-publisher');
    expect(find.text('Apply 2 fields'), findsOneWidget);
    await tapKey(tester, 'fetch-apply');
    expect(s.shelf.edits.single.$2, {'isbn': '978-1-7', 'publisher': 'Tuesday Knight Games'});

    // The editor shows them, and saving now sends nothing more for them.
    expect(find.byKey(const Key('fetch-dialog')), findsNothing);
    expect(
      tester.widget<TextField>(find.byKey(const Key('field-ISBN'))).controller!.text,
      '978-1-7',
    );
    await tapKey(tester, 'editor-save');
    expect(s.shelf.edits, hasLength(1));
  });

  testWidgets("fetch: a pasted link, and a match that isn't there", (tester) async {
    final s = await open(tester, setUp: sources);
    await editBook(tester);
    await tapKey(tester, 'fetch-metadata');
    await tester.enterText(find.byKey(const Key('fetch-paste')), 'https://dtrpg/nowhere');
    await tapKey(tester, 'fetch-paste-go');
    expect(find.text('Nothing found for that.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('fetch-paste')), 'https://dtrpg/p2');
    await tapKey(tester, 'fetch-paste-go');
    await tapKey(tester, 'fetch-apply');
    expect(s.shelf.edits.single.$2, {'year': 2018});
    // Grimoire Codex DB takes no pasting.
    await tapKey(tester, 'fetch-metadata');
    await tapKey(tester, 'fetch-source');
    await tester.tap(find.text('Grimoire Codex DB').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fetch-paste')), findsNothing);
  });

  testWidgets('the Codex: a linked book sends corrections, credited, and unlinks', (tester) async {
    final opened = <Uri>[];
    final s = await open(
      tester,
      bookCodex: 'cx-book',
      setUp: (s) => s.metadata.compare['books/pg'] = {
        'linked': true,
        'codex_id': 'cx-book',
        'revision': 4,
        'fields': [
          {'field': 'description', 'local': 'Ours', 'remote': 'Theirs', 'status': 'differs'},
          {'field': 'isbn', 'local': '978', 'remote': null, 'status': 'only_local'},
          {'field': 'title', 'local': 'T', 'remote': 'T', 'status': 'same'},
          {'field': 'year', 'local': null, 'remote': 2018, 'status': 'only_remote'},
        ],
        'cover': {'local': true, 'status': 'differs', 'remote_url': null},
        'attribution_sources': [
          {'id': 'dtrpg', 'name': 'DriveThruRPG', 'url': 'https://dtrpg/p1'},
        ],
        'attributions': [],
      },
    );
    await tester.pumpWidget(const SizedBox());
    // Reopen with a link opener that records.
    useDesktopWindow(tester);
    tester.view.physicalSize = const Size(1400, 2000);
    await tester.pumpWidget(
      testApp(
        store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
        servers: {'home.example': s},
        openUrl: (u) async {
          opened.add(u);
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mothership'));
    await tester.pumpAndSettle();
    await editBook(tester);
    expect(find.byKey(const Key('codex-panel')), findsOneWidget);
    await tapKey(tester, 'codex-record');
    expect(opened.single.path, endsWith('/books/cx-book'));

    await tapKey(tester, 'codex-send');
    CheckboxListTile tick(String k) => tester.widget(find.byKey(Key(k)));
    expect(tick('codex-field-description').value, isTrue);
    expect(tick('codex-field-isbn').value, isTrue);
    expect(find.byKey(const Key('codex-field-title')), findsNothing);
    expect(find.text('Already the same (1)'), findsOneWidget);
    expect(tick('codex-cover').value, isFalse, reason: 'theirs differs: left to choose');
    await tapKey(tester, 'codex-field-isbn');
    await tester.enterText(find.byKey(const Key('codex-note')), 'From the store page');
    await tapKey(tester, 'codex-send-go');
    expect(s.metadata.sent.single.$1, 'books/pg');
    expect(s.metadata.sent.single.$2, {
      'fields': ['description'],
      'note': 'From the store page',
      'cover': false,
      'sources': ['https://dtrpg/p1'],
      'attribution': {
        'source': 'DriveThruRPG',
        'url': 'https://dtrpg/p1',
        'fields': ['description'],
      },
      'base_revision': 4,
    });
    expect(find.text('Sent. It waits for review on Grimoire Codex DB.'), findsOneWidget);

    await tapKey(tester, 'codex-unlink');
    expect(s.metadata.unlinked, ['books/pg']);
    expect(find.textContaining('Not linked.'), findsOneWidget);
  });

  testWidgets("the Codex: a new book picks its system, or sends its own", (tester) async {
    final s = await open(
      tester,
      setUp: (s) => s.metadata.compare['books/pg'] = {
        'linked': false,
        'fields': [
          {'field': 'title', 'local': 'T', 'remote': null, 'status': 'only_local'},
        ],
        'cover': {'local': true, 'status': 'only_local'},
        'attribution_sources': [],
        'attributions': [],
        'system': {
          'id': 'mo',
          'name': 'Mothership',
          'codex_id': null,
          'candidates': [
            {'codex_id': 'c1', 'name': 'Mothership 1e', 'label': 'Mothership 1e (2018)', 'url': ''},
          ],
        },
      },
    );
    await editBook(tester);
    await tapKey(tester, 'codex-send');
    expect(find.text('Add to Grimoire Codex DB'), findsWidgets);
    final send = find.byKey(const Key('codex-send-go'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull, reason: 'a system first');
    await tapKey(tester, 'codex-system-c1');
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    await tapKey(tester, 'codex-system-create');
    await tapKey(tester, 'codex-send-go');
    expect(s.metadata.sent.single.$2, {
      'fields': ['title'],
      'note': '',
      'cover': true,
      'sources': [],
      'system': {'create': true},
    });
  });
}

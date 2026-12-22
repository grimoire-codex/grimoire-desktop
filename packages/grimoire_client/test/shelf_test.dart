import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

ShelfFolderGroup g(String category, String path, int count, {String dir = '', Object? first}) =>
    ShelfFolderGroup(category: category, path: path, count: count, dir: dir, first: first);

BookOut book(Map<String, Object?> json) =>
    BookOut.fromJson({'id': 'b', 'title': 'T', 'filename': 'T.pdf', ...json});

void main() {
  test('a query from the book filter bar, as the web sends it', () {
    final now = DateTime.utc(2026, 12, 22, 12);
    final q = ShelfQuery.from(
      SortFilterState(
        sort: 'added_at',
        order: 'desc',
        filters: {
          'search': ' moth ',
          'genres': ['Horror'],
          'productCode': 'PZO',
          'tags': [
            {
              'mode': 'include',
              'tags': ['a', 'b'],
            },
          ],
          'favorites': true,
          'recent': true,
          'explicit': false,
        },
      ),
      now: now,
    );
    expect(q.toParams(), {
      'sort': 'added_at',
      'order': 'desc',
      'q': 'moth',
      'tags': '[{"mode":"include","tags":["a","b"]}]',
      'favorites': 'true',
      'added_since': '2026-12-15T12:00:00.000Z',
      'explicit': 'false',
      'genre': 'Horror',
      'product_code': 'PZO',
    });
    final plain = ShelfQuery.from(const SortFilterState(sort: 'nonsense'));
    expect(plain.toParams(), {
      'sort': 'title',
      'order': 'asc',
      'q': null,
      'tags': null,
      'added_since': null,
      'explicit': null,
      'genre': null,
      'product_code': null,
    });
    expect(plain, const ShelfQuery());
    expect(q == ShelfQuery.from(const SortFilterState()), isFalse);
  });

  test('categories in shelf order, and their names', () {
    expect(orderCategories(['zines', 'adventure', 'core', 'art'], 'ttrpg'), [
      'core',
      'adventure',
      'art',
      'zines',
    ]);
    expect(orderCategories(['lore', 'army-book', 'core'], 'wargame'), [
      'core',
      'army-book',
      'lore',
    ]);
    expect(shelfCategoryLabel('core'), 'Core Rulebooks');
    expect(shelfCategoryLabel('army-book'), 'Army Books');
    expect(shelfCategoryLabel('gm-tools', folderName: 'GM Tools'), 'GM Tools');
    expect(shelfCategoryLabel('gm-tools'), 'Gm Tools');
  });

  test('a long shelf starts closed, but a small core stays open', () {
    expect(defaultClosedCategories({'core': 3, 'adventure': 20}), isEmpty);
    expect(defaultClosedCategories({'core': 30}), isEmpty);
    expect(defaultClosedCategories({'core': 3, 'adventure': 40}), {'adventure'});
    expect(defaultClosedCategories({'core': 9, 'adventure': 40}), {'core', 'adventure'});
  });

  test('the tree: nested folders, counts, scopes and folder names', () {
    final roots = buildShelf([
      g('core', '', 2, dir: 'books/Mothership/Core'),
      g('adventure', 'Deep/Dark', 3, dir: 'books/Mothership/Modules/Deep/Dark'),
      g('adventure', 'Deep', 1, dir: 'books/Mothership/Modules/Deep'),
      g('adventure', 'Ashore', 4, dir: 'books/Mothership/Modules/Ashore'),
      g('', '', 1),
    ]);
    expect(roots.keys, ['core', 'adventure']);
    final adv = roots['adventure']!;
    expect(adv.count, 8);
    expect(adv.direct, 0);
    expect(adv.folders['Deep']!.count, 4);
    expect(adv.folders['Deep']!.direct, 1);
    expect(adv.folders['Deep']!.folders['Dark']!.path, 'Deep/Dark');
    expect(adv.folders['Deep']!.key, nodeKey('adventure', 'Deep'));
    expect(roots['core']!.direct, 3, reason: 'an empty category files under core');
    expect([for (final f in orderedFolders(adv)) f.name], ['Ashore', 'Deep']);
    expect([for (final f in orderedFolders(adv, order: 'desc')) f.name], ['Deep', 'Ashore']);
    expect(nodeScope(adv, fallback: 'books/Mothership'), 'books/Mothership/Modules');
    expect(nodeScope(adv.folders['Deep']!), 'books/Mothership/Modules/Deep');
    expect(nodeScope(ShelfNode('x', '', ''), fallback: 'f'), 'f');
    expect(
      nodeScope(
        buildShelf([g('a', '', 1, dir: 'books/A/X'), g('a', 'y', 1, dir: 'books/B/Y')])['a']!,
        fallback: 'fb',
      ),
      'fb',
      reason: 'books in two systems share only books/',
    );
    expect(categoryFolderName(adv), 'Modules');
  });

  test('folders by the first book beneath them when sorted by a value', () {
    final roots = buildShelf(sort: 'year', [
      g('core', 'Old', 1, first: 1975),
      g('core', 'New', 1, first: 2020),
      g('core', 'Undated', 1),
      g('core', 'Mid', 1, first: 1999),
      g('core', 'Mid/Older', 1, first: 1990),
      g('core', 'Old', 1, first: 1979),
    ]);
    expect(
      [for (final f in orderedFolders(roots['core']!, sort: 'year')) f.name],
      ['Old', 'Mid', 'New', 'Undated'],
    );
    expect(roots['core']!.folders['Old']!.first, 1975, reason: 'the earliest of its groups');
    expect(
      [for (final f in orderedFolders(roots['core']!, sort: 'year', order: 'desc')) f.name],
      ['New', 'Mid', 'Old', 'Undated'],
    );
  });

  test("a book's badges", () {
    final now = DateTime.utc(2026, 12, 22);
    List<String> badges(Map<String, Object?> j) => [
      for (final b in bookBadges(book(j), now)) b.text,
    ];
    expect(badges({'indexed': true, 'added_at': '2026-12-20T10:00:00'}), ['New', 'Indexed']);
    expect(badges({'indexed': true, 'added_at': '2026-12-01T10:00:00'}), ['Indexed']);
    expect(badges({'is_missing': true, 'indexed': true, 'is_explicit': true}), ['18+', 'Missing']);
    expect(badges({'indexed': true, 'index_error': 'ocr'}), ['OCR']);
    expect(
      badges({'indexed': true, 'index_error': 'ocr', 'ocr_pages_skipped': 3, 'page_count': 10}),
      ['OCR 7/10'],
    );
    expect(badges({'indexed': true, 'index_error': 'image-only'}), ['Image only']);
    expect(badges({'index_error': 'ocr-failed'}), ['OCR failed']);
    expect(badges({'index_failed': true, 'index_error': 'ocr-failed'}), ['Index failed']);
    expect(
      badges({
        'variant_count': 2,
        'product_code': 'PZO1110',
        'linked_from': {'id': 's', 'name': 'Starfinder', 'game_type': 'ttrpg'},
      }),
      ['3 versions', 'PZO1110', 'Linked'],
    );
    expect(
      bookBadges(book({'index_failed': true, 'index_error': 'bad xref'}), now).single.tip,
      'Index failed: bad xref',
    );
    expect(bookBadges(book({'is_missing': true}), now).single.warn, isTrue);
    expect(recentlyAdded('2026-12-21T00:00:00+00:00', now), isTrue);
    expect(recentlyAdded(null, now), isFalse);
  });

  test('the shelf calls: groups, a folder page, facets, folder tags, archives', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add('${r.method} ${r.url.path}?${r.url.query} ${r.body}'.trim());
        final Object body = switch (r.url.path) {
          '/api/systems/s1/book-groups' => {'groups': [], 'total': 0},
          '/api/systems/s1/books' => {'books': [], 'total': 0},
          '/api/systems/s1/book-folders' when r.method == 'GET' => {
            'folders': [
              {
                'path': 'Core/Deep',
                'tags': ['dark'],
              },
            ],
          },
          '/api/systems/s1/book-folders' => {
            'path': 'Core/Deep',
            'tags': ['x'],
          },
          '/api/downloads/archive' => {},
          _ => {
            'categories': ['core'],
            'genres': [],
            'product_code_prefixes': [],
            'tags': [],
            'id': 's1',
            'name': 'S',
          },
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    const q = ShelfQuery(sort: 'year', q: 'deep');
    await client.system('s1');
    await client.bookGroups('s1', q);
    await client.systemBooks('s1', limit: 60, offset: 60, shelf: q, category: 'core', folder: '');
    expect((await client.bookFacets('s1')).categories, ['core']);
    expect((await client.bookFolders('s1')).single.tags, ['dark']);
    await client.setBookFolderTags('s1', 'Core/Deep', ['x']);
    await client.streamBookArchive('book_folder', 's1', category: 'core', folder: 'Deep');
    expect(sent, [
      'GET /api/systems/s1?include_books=false',
      'GET /api/systems/s1/book-groups?sort=year&order=asc&q=deep',
      'GET /api/systems/s1/books?sort=year&order=asc&q=deep&limit=60&offset=60&category=core&folder',
      'GET /api/systems/s1/book-facets?',
      'GET /api/systems/s1/book-folders?',
      'PATCH /api/systems/s1/book-folders? {"path":"Core/Deep","tags":["x"]}',
      'GET /api/downloads/archive?type=book_folder&id=s1&category=core&folder=Deep&fmt=zip',
    ]);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/local/catalog.dart';
import 'package:grimoire_desktop/local/local_shelf.dart';

CatalogBook b(
  String id,
  String title,
  String rel, {
  String? category,
  int pages = 1,
  int size = 1,
  int modified = 0,
}) => CatalogBook(
  id: id,
  systemId: 's',
  systemName: 'Mothership',
  gameType: 'ttrpg',
  title: title,
  category: category,
  relPath: rel,
  size: size,
  modified: modified,
  pageCount: pages,
  indexed: true,
  hasThumbnail: false,
  error: null,
);

void main() {
  final books = [
    b(
      '1',
      'Player Guide',
      'Mothership/Core/Player Guide.pdf',
      category: 'Core',
      pages: 40,
      size: 9,
    ),
    b(
      '2',
      'Dead Planet',
      'Mothership/Modules/Dead Planet.pdf',
      category: 'Modules',
      pages: 60,
      modified: 5,
    ),
    b(
      '3',
      'Ypsilon 14',
      'Mothership/Modules/Short/Ypsilon 14.pdf',
      category: 'Modules',
      pages: 20,
      modified: 9,
    ),
    b('4', 'Loose Sheet', 'Mothership/Loose Sheet.pdf', pages: 2),
  ];

  test("a folder's shelf: categories from folder names, subfolders beneath", () {
    expect(localCategory(books[3]), 'Other');
    expect(localFolder(books[0]), '');
    expect(localFolder(books[2]), 'Short');
    final groups = localShelfGroups(books, const ShelfQuery());
    expect(groups.total, 4);
    expect(
      {for (final g in groups.groups) '${g.category}|${g.path}': g.count},
      {'Core|': 1, 'Modules|': 1, 'Modules|Short': 1, 'Other|': 1},
    );
    final roots = buildShelf(groups.groups);
    expect(roots['Modules']!.count, 2);
    expect(localShelfGroups(books, const ShelfQuery(q: 'PLANET')).total, 1);
  });

  test("a folder's books: one folder's own, searched, sorted either way", () {
    List<String> titles(List<CatalogBook> l) => [for (final x in l) x.title];
    expect(titles(localShelfBooks(books, const ShelfQuery(), category: 'Modules', folder: '')), [
      'Dead Planet',
    ]);
    expect(
      titles(localShelfBooks(books, const ShelfQuery(), category: 'Modules', folder: 'Short')),
      ['Ypsilon 14'],
    );
    expect(
      titles(localShelfBooks(books, const ShelfQuery(sort: 'page_count', order: 'desc'))).first,
      'Dead Planet',
    );
    expect(titles(localShelfBooks(books, const ShelfQuery(sort: 'size'))).last, 'Player Guide');
    expect(
      titles(localShelfBooks(books, const ShelfQuery(sort: 'added_at', order: 'desc'))).first,
      'Ypsilon 14',
    );
    expect(titles(localShelfBooks(books, const ShelfQuery(q: 'sheet'))), ['Loose Sheet']);
  });
}

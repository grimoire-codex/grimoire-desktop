import 'package:grimoire_client/grimoire_client.dart';

import 'catalog.dart';

// A folder's shelf, worked out from its catalog the way a server works it out
// from its database: books grouped by category and the folders inside it,
// searched by title, sorted and paged. A folder keeps no genres, tags,
// favorites or product codes, so those filters have nothing to narrow.

/// The category a book of a folder sits in: its category folder, or "Other"
/// for one at the top of its system's folder.
String localCategory(CatalogBook b) => b.category ?? 'Other';

/// The folders between a book's category folder and the book itself.
String localFolder(CatalogBook b) {
  final parts = b.relPath.split('/');
  final at = b.category == null ? -1 : parts.indexOf(b.category!);
  if (at < 0 || at >= parts.length - 2) return '';
  return parts.sublist(at + 1, parts.length - 1).join('/');
}

bool _matches(CatalogBook b, ShelfQuery q) =>
    q.q == null || b.title.toLowerCase().contains(q.q!.toLowerCase());

/// [books] narrowed to [category] and [folder] (when given) and sorted as [shelf] asks.
List<CatalogBook> localShelfBooks(
  List<CatalogBook> books,
  ShelfQuery shelf, {
  String? category,
  String? folder,
}) {
  final out = [
    for (final b in books)
      if (_matches(b, shelf) &&
          (category == null || localCategory(b) == category) &&
          (folder == null || localFolder(b) == folder))
        b,
  ];
  final dir = shelf.order == 'desc' ? -1 : 1;
  int byTitle(CatalogBook a, CatalogBook b) => compareNames(a.title, b.title);
  final int Function(CatalogBook, CatalogBook) cmp = switch (shelf.sort) {
    'page_count' => (a, b) => (a.pageCount ?? 0).compareTo(b.pageCount ?? 0),
    'size' => (a, b) => a.size.compareTo(b.size),
    'added_at' => (a, b) => a.modified.compareTo(b.modified),
    _ => byTitle,
  };
  out.sort((a, b) {
    final c = dir * cmp(a, b);
    return c != 0 ? c : byTitle(a, b);
  });
  return out;
}

/// The shelf's groups: one per category and folder holding a matching book.
ShelfGroupsResponse localShelfGroups(List<CatalogBook> books, ShelfQuery shelf) {
  final counts = <(String, String), int>{};
  var total = 0;
  for (final b in books) {
    if (!_matches(b, shelf)) continue;
    total++;
    final key = (localCategory(b), localFolder(b));
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return ShelfGroupsResponse(
    total: total,
    groups: [
      for (final e in counts.entries)
        ShelfFolderGroup(category: e.key.$1, path: e.key.$2, count: e.value),
    ],
  );
}

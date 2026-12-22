import 'dart:convert';

import 'access.dart' show categoryLabels;
import 'generated/models.g.dart';
import 'library_browse.dart';
import 'media.dart' show recentlyAddedDays;

// A system's shelf: what the server is asked for, the category and folder tree
// it reports, and what a book row says about a book. Mirrors the web's
// shelfTree, browseParams, constants (categories) and BookRow.

/// The ways a shelf sorts; `added_at` starts newest first.
const bookSorts = {
  'title': 'Title',
  'year': 'Year',
  'page_count': 'Pages',
  'size': 'File size',
  'product_code': 'Product code',
  'added_at': 'Date added',
};

/// The role-playing categories in shelf order.
const ttrpgCategoryOrder = [
  'core',
  'starter-set',
  'supplement',
  'adventure',
  'handout',
  'character-sheet',
  'map',
  'magazine',
  'homebrew',
];

/// A wargame's categories in shelf order: a separate vocabulary.
const wargameCategoryOrder = [
  'core',
  'army-book',
  'starter-set',
  'supplement',
  'errata',
  'mission-pack',
  'campaign',
  'unit-reference',
  'magazine',
  'painting-guide',
  'lore',
];

const _wargameLabels = {
  'army-book': 'Army Books',
  'errata': 'Rules Updates & Errata',
  'mission-pack': 'Mission Packs',
  'campaign': 'Campaign Books',
  'unit-reference': 'Unit References',
  'painting-guide': 'Painting & Hobby',
  'lore': 'Lore & Fiction',
};

/// [categories] in shelf order for [gameType]: the known ones first, the rest
/// A to Z.
List<String> orderCategories(Iterable<String> categories, String gameType) {
  final order = gameType == 'wargame' ? wargameCategoryOrder : ttrpgCategoryOrder;
  final known = [
    for (final c in order)
      if (categories.contains(c)) c,
  ];
  final rest = [
    for (final c in categories)
      if (!order.contains(c)) c,
  ]..sort(compareNames);
  return [...known, ...rest];
}

String _titleCase(String slug) => slug
    .split(RegExp(r'[-_\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// A category's name: the library's own for a known one, else its folder's
/// name, else the slug in title case.
String shelfCategoryLabel(String slug, {String? folderName}) =>
    categoryLabels[slug] ?? _wargameLabels[slug] ?? folderName ?? _titleCase(slug);

// ------------------------------------------------------------ the query

/// What a shelf asks the server for: its sort and filters, from a
/// [SortFilterState] shaped as the web's book filter bar keeps it.
class ShelfQuery {
  const ShelfQuery({
    this.sort = 'title',
    this.order = 'asc',
    this.q,
    this.tags,
    this.favorites = false,
    this.addedSince,
    this.explicit,
    this.genre,
    this.productCode,
  });

  factory ShelfQuery.from(SortFilterState state, {DateTime? now}) {
    final f = state.filters;
    final groups = tagGroups(f['tags']);
    final search = state.search.trim();
    return ShelfQuery(
      sort: bookSorts.containsKey(state.sort) ? state.sort : 'title',
      order: state.order,
      q: search.isEmpty ? null : search,
      tags: groups.isEmpty ? null : jsonEncode([for (final g in groups) g.toJson()]),
      favorites: f['favorites'] == true,
      addedSince: f['recent'] == true
          ? (now ?? DateTime.now()).toUtc().subtract(const Duration(days: recentlyAddedDays))
          : null,
      explicit: f['explicit'] is bool ? f['explicit']! as bool : null,
      genre: _text(firstValue(f['genres'])),
      productCode: _text(f['productCode']),
    );
  }

  static String? _text(Object? v) => v == null || '$v'.isEmpty ? null : '$v';

  final String sort;
  final String order;
  final String? q;

  /// The tag groups as the server reads them: JSON.
  final String? tags;
  final bool favorites;
  final DateTime? addedSince;
  final bool? explicit;
  final String? genre;
  final String? productCode;

  Map<String, String?> toParams() => {
    'sort': sort,
    'order': order,
    'q': q,
    'tags': tags,
    if (favorites) 'favorites': 'true',
    'added_since': addedSince?.toIso8601String(),
    'explicit': explicit?.toString(),
    'genre': genre,
    'product_code': productCode,
  };

  @override
  bool operator ==(Object other) => other is ShelfQuery && '${other.toParams()}' == '${toParams()}';

  @override
  int get hashCode => '${toParams()}'.hashCode;
}

/// The categories a shelf starts with closed: on a long shelf (over 25 books
/// in more than one category) all of them, but a small core stays open.
Set<String> defaultClosedCategories(Map<String, int> counts) {
  final total = counts.values.fold(0, (a, b) => a + b);
  if (total <= 25 || counts.length <= 1) return const {};
  final keepCore = (counts['core'] ?? 0) <= 5;
  return {
    for (final c in counts.keys)
      if (!(keepCore && c == 'core')) c,
  };
}

// ------------------------------------------------------------ the tree

/// A category or a folder inside one, from the server's groups.
class ShelfNode {
  ShelfNode(this.category, this.name, this.path);

  final String category;

  /// The folder's own name; empty for a category.
  final String name;

  /// The folder path inside its category; empty for a category.
  final String path;

  /// Books sitting directly here, and here or below.
  int direct = 0;
  int count = 0;

  /// The library directories it stands for (rescan scopes).
  final dirs = <String>[];

  /// The sort value of its first own book, where the sort reads one.
  Object? first;
  final folders = <String, ShelfNode>{};

  /// The key its own books are listed under.
  String get key => nodeKey(category, path);
}

/// The key of one node's list of books.
String nodeKey(String category, String path) => '$category\u0000$path';

/// The book field each sort reads, as a folder's stand-in carries it.
const _sortField = {
  'title': 'title',
  'year': 'year',
  'page_count': 'page_count',
  'size': 'file_size',
  'product_code': 'product_code',
  'added_at': 'added_at',
};

/// `{category: root}` from the server's groups: folders nested by path, each
/// with what sits directly in it and in all.
Map<String, ShelfNode> buildShelf(
  List<ShelfFolderGroup> groups, {
  String sort = 'title',
  String order = 'asc',
}) {
  final dir = order == 'desc' ? -1 : 1;
  final roots = <String, ShelfNode>{};
  for (final g in groups) {
    final category = g.category.isEmpty ? 'core' : g.category;
    var node = roots.putIfAbsent(category, () => ShelfNode(category, '', ''));
    final segments = g.path.isEmpty ? const <String>[] : g.path.split('/');
    for (var i = 0; i < segments.length; i++) {
      node = node.folders.putIfAbsent(
        segments[i],
        () => ShelfNode(category, segments[i], segments.sublist(0, i + 1).join('/')),
      );
    }
    node.direct += g.count;
    if (g.dir.isNotEmpty) node.dirs.add(g.dir);
    final first = g.first;
    if (_sortField[sort] != 'title' && first != null) {
      if (node.first == null || dir * _compareValues(first, node.first) < 0) node.first = first;
    }
  }
  int total(ShelfNode n) => n.count = n.direct + n.folders.values.fold(0, (s, c) => s + total(c));
  roots.values.forEach(total);
  return roots;
}

/// A node's folders in display order: by name for a title sort, else by the
/// value of the first book beneath each, then name.
List<ShelfNode> orderedFolders(ShelfNode node, {String sort = 'title', String order = 'asc'}) {
  final desc = order == 'desc';
  Object? firstBeneath(ShelfNode n) {
    Object? best = n.first;
    for (final c in n.folders.values) {
      final sub = firstBeneath(c);
      if (sub == null) continue;
      if (best == null || _compareValues(sub, best) * (desc ? -1 : 1) < 0) best = sub;
    }
    return best;
  }

  final folders = node.folders.values.toList();
  if (_sortField[sort] == 'title' || sort == 'title') {
    folders.sort((a, b) => (desc ? -1 : 1) * compareNames(a.name, b.name));
    return folders;
  }
  folders.sort((a, b) {
    final va = firstBeneath(a);
    final vb = firstBeneath(b);
    // Folders with nothing to sort by go last, as the server's books do.
    if ((va == null) != (vb == null)) return va == null ? 1 : -1;
    final c = va == null ? 0 : (desc ? -1 : 1) * _compareValues(va, vb);
    return c != 0 ? c : compareNames(a.name, b.name);
  });
  return folders;
}

int _compareValues(Object a, Object? b) {
  if (a is num && b is num) return a.compareTo(b);
  return compareNames('$a', '$b');
}

/// Every directory at or below [node].
List<String> nodeDirs(ShelfNode node) => [
  ...node.dirs,
  for (final c in node.folders.values) ...nodeDirs(c),
];

/// The rescan scope for [node]: the deepest directory its books share, or
/// [fallback] (the system's folder) when they part above [depth].
String? nodeScope(ShelfNode node, {int depth = 2, String? fallback}) {
  final dirs = [
    for (final d in nodeDirs(node))
      if (d.isNotEmpty) d.split('/'),
  ];
  if (dirs.isEmpty) return fallback;
  final common = <String>[];
  for (var i = 0; i < dirs.first.length; i++) {
    final seg = dirs.first[i];
    if (dirs.every((p) => p.length > i && p[i] == seg)) {
      common.add(seg);
    } else {
      break;
    }
  }
  return common.length >= depth ? common.join('/') : fallback;
}

/// The category folder's own name ("GM Tools"), from a directory under it.
String? categoryFolderName(ShelfNode node, {int depth = 2}) {
  for (final d in nodeDirs(node)) {
    final parts = d.split('/');
    if (parts.length > depth) return parts[depth];
  }
  return null;
}

// ------------------------------------------------------------ a book's badges

/// One thing a book row says about a book, and whether it wants attention.
typedef BookBadge = ({String text, String? tip, bool warn});

/// Whether [book] arrived in the last week.
bool recentlyAdded(String? addedAt, DateTime now) {
  if (addedAt == null || addedAt.isEmpty) return false;
  final zoned = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(addedAt) ? addedAt : '${addedAt}Z';
  final at = DateTime.tryParse(zoned);
  return at != null && now.difference(at) < const Duration(days: recentlyAddedDays);
}

/// What a book row says about [book]: new, explicit, missing or how its text
/// was read, versions, product code, and the shelf it is linked from.
List<BookBadge> bookBadges(BookOut book, DateTime now) {
  final pages = book.pageCount ?? 0;
  final error = book.indexError;
  return [
    if (recentlyAdded(book.addedAt, now)) (text: 'New', tip: 'Added in the last week', warn: false),
    if (book.isExplicit) (text: '18+', tip: 'Explicit content', warn: false),
    if (book.isMissing)
      (text: 'Missing', tip: 'File not found on disk', warn: true)
    else ...[
      if (book.indexed == true && error != 'image-only' && error != 'ocr' && error != 'ocr-failed')
        (text: 'Indexed', tip: 'Full-text indexed', warn: false),
      if (book.indexed == true && error == 'ocr' && book.ocrPagesSkipped == 0)
        (text: 'OCR', tip: 'Full-text indexed via OCR (scanned pages)', warn: false),
      if (book.indexed == true && error == 'ocr' && book.ocrPagesSkipped > 0)
        (
          text: 'OCR ${pages - book.ocrPagesSkipped < 0 ? 0 : pages - book.ocrPagesSkipped}/$pages',
          tip:
              '${book.ocrPagesSkipped} of $pages pages could not be read, so some text may be missing',
          warn: true,
        ),
      if (book.indexed == true && error == 'image-only')
        (
          text: 'Image only',
          tip: 'This PDF contains only scanned images - no text layer to search',
          warn: false,
        ),
      if (book.indexFailed != true && error == 'ocr-failed')
        (text: 'OCR failed', tip: "No page could be read, so it can't be searched", warn: true),
      if (book.indexFailed == true)
        (
          text: 'Index failed',
          tip: error == null || error.isEmpty ? 'Index failed' : 'Index failed: $error',
          warn: true,
        ),
    ],
    if (book.variantCount > 0)
      (text: '${book.variantCount + 1} versions', tip: 'Other versions of this book', warn: false),
    if (book.productCode.isNotEmpty) (text: book.productCode, tip: 'Product code', warn: false),
    if (book.linkedFrom case final from?)
      (text: 'Linked', tip: 'Also on ${from.name}', warn: false),
  ];
}

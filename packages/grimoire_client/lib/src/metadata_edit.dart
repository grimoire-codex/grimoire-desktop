import 'generated/models.g.dart';

// Editing a book's or a system's metadata: the fields as the server names
// them, read from what it sent, and the changes worked out from an edit so
// only what changed is saved. Mirrors the web's BookEditor, SystemEditor and
// metadataUtils.

/// A link as an editor holds it.
typedef EditLink = ({String label, String url});

/// The level a book takes from its category, folder and system: sent as
/// `inherit`, read as null.
const accessInherit = 'inherit';

/// The access levels an admin can give, and what each is called.
const accessLevelNames = {'': 'Everyone', 'gm': 'GMs and admins only', 'admin': 'Admins only'};

/// [text] as a category slug: lower case, words joined by hyphens.
String slugify(String text) => text
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^\w\s-]'), '')
    .replaceAll(RegExp(r'[\s_]+'), '-')
    .replaceAll(RegExp(r'-+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// A comma-separated list as its parts, blanks dropped.
List<String> splitCsv(String text) => [
  for (final part in text.split(','))
    if (part.trim().isNotEmpty) part.trim(),
];

/// Links with a label or an address; blank rows dropped.
List<Map<String, String>> cleanLinks(List<EditLink> links) => [
  for (final l in links)
    if (l.label.trim().isNotEmpty || l.url.trim().isNotEmpty)
      {'label': l.label.trim(), 'url': l.url.trim()},
];

/// Why a tag can't be used, or null: a slash would split it into folders.
String? tagProblem(String tag) {
  if (tag.trim().isEmpty) return 'A tag needs a name.';
  if (tag.contains('/') || tag.contains(r'\')) return 'A tag cannot contain / or \\.';
  return null;
}

/// Why a publication date can't be saved, or null.
String? dateProblem(String year, String month, String day) {
  int? n(String s) => s.trim().isEmpty ? null : int.tryParse(s.trim());
  if (year.trim().isNotEmpty && (n(year) == null || n(year)! < 1 || n(year)! > 9999)) {
    return 'The year should be a number such as 2018.';
  }
  if (month.trim().isNotEmpty && (n(month) == null || n(month)! < 1 || n(month)! > 12)) {
    return 'The month should be 1 to 12.';
  }
  if (day.trim().isNotEmpty && (n(day) == null || n(day)! < 1 || n(day)! > 31)) {
    return 'The day should be 1 to 31.';
  }
  if (day.trim().isNotEmpty && month.trim().isEmpty) return 'A day needs a month.';
  if (month.trim().isNotEmpty && year.trim().isEmpty) return 'A month needs a year.';
  return null;
}

int? _number(String s) => s.trim().isEmpty ? null : int.tryParse(s.trim());

/// A book's editable fields, as the server names and shapes them.
Map<String, Object?> bookEditFields(BookDetail b) => {
  'title': b.title,
  'description': b.description ?? '',
  'category': b.category ?? 'core',
  'genres': [...b.genres],
  'tags': [...b.tags],
  'urls': [
    for (final l in b.urls) {'label': l.label, 'url': l.url},
  ],
  'authors': [...b.authors],
  'artists': [...b.artists],
  'publisher': b.publisher ?? '',
  'isbn': b.isbn,
  'product_code': b.productCode,
  'version': b.version,
  'language': b.language,
  'license': b.license,
  'year': b.year,
  'month': b.month,
  'day': b.day,
  'is_explicit': b.isExplicit,
  'access_level': b.accessLevel,
};

/// A system's editable fields, as the server names and shapes them.
Map<String, Object?> systemEditFields(SystemDetail s) => {
  'name': s.name,
  'description': s.description ?? '',
  'publishers': [
    for (final p in s.publishers) {'name': p.name, 'url': p.url},
  ],
  'urls': [
    for (final l in s.urls) {'label': l.label, 'url': l.url},
  ],
  'character_builder_urls': [
    for (final l in s.characterBuilderUrls) {'label': l.label, 'url': l.url},
  ],
  'tags': [...s.tags],
  'genres': [...s.genres],
  'dice_materials': [...s.diceMaterials],
  'system_family': s.systemFamily,
  'parent_system': s.parentSystem,
  'edition': s.edition,
  'license': s.license,
  'year': s.year,
  'cover_book_id': s.coverBookId,
  'is_explicit': s.isExplicit,
  'access_level': s.accessLevel,
};

/// A publication date from what was typed.
({int? year, int? month, int? day}) parseDate(String year, String month, String day) =>
    (year: _number(year), month: _number(month), day: _number(day));

/// What [edited] changes of [original]: only those fields. `access_level`
/// is left out unless [admin] (the server refuses it from anyone else), and
/// a book's null level (inherit) goes as `inherit`.
Map<String, Object?> fieldChanges(
  Map<String, Object?> original,
  Map<String, Object?> edited, {
  required bool admin,
  bool book = false,
}) {
  final out = <String, Object?>{};
  for (final MapEntry(:key, :value) in edited.entries) {
    if (key == 'access_level' && !admin) continue;
    if (_same(original[key], value)) continue;
    out[key] = key == 'access_level' && book && value == null ? accessInherit : value;
  }
  return out;
}

bool _same(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    return a.length == b.length && a.keys.every((k) => _same(a[k], b[k]));
  }
  // Blank text and none are the same to the server.
  if ((a == null || a == '') && (b == null || b == '')) return true;
  return a == b;
}

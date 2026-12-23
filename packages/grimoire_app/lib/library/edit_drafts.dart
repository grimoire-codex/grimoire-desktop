import 'package:grimoire_client/grimoire_client.dart';

// What a book's or a system's editor holds while it is open: the fields as
// the server names them, and the ones typed as text (dates, names, links),
// worked into the server's shapes when saved. One editor holds one; the bulk
// editor holds one per item.

List<EditLink> _links(Object? v, {String name = 'label'}) => [
  for (final l in (v as List? ?? const []).whereType<Map>())
    (label: '${l[name] ?? ''}', url: '${l['url'] ?? ''}'),
];

/// A book being edited.
class BookDraft {
  BookDraft(this.book)
    : original = bookEditFields(book),
      year = book.year?.toString() ?? '',
      month = book.month?.toString() ?? '',
      day = book.day?.toString() ?? '',
      authors = book.authors.join(', '),
      artists = book.artists.join(', '),
      links = [for (final l in book.urls) (label: l.label, url: l.url)] {
    f.addAll(original);
  }

  BookDetail book;

  /// The fields as saved.
  final Map<String, Object?> original;

  /// The fields as edited.
  final f = <String, Object?>{};
  String year;
  String month;
  String day;
  String authors;
  String artists;
  List<EditLink> links;

  /// A category typed rather than picked.
  bool otherCategory = false;

  /// Bumped when values arrive from elsewhere, so rows built once show them.
  int merges = 0;

  /// Why it can't be saved, or null.
  String? get problem => dateProblem(year, month, day);

  /// Every field as the server takes it.
  Map<String, Object?> edited() {
    final date = parseDate(year, month, day);
    final slug = slugify('${f['category'] ?? ''}');
    return {
      ...f,
      'category': slug.isEmpty ? 'core' : slug,
      'authors': splitCsv(authors),
      'artists': splitCsv(artists),
      'urls': cleanLinks(links),
      'year': date.year,
      'month': date.month,
      'day': date.day,
    };
  }

  /// What would be saved: only the fields that changed.
  Map<String, Object?> changes({required bool admin}) =>
      fieldChanges(original, edited(), admin: admin, book: true);

  /// Takes in fields already saved (by a fetch): they are no longer changes.
  void merge(Map<String, Object?> saved) {
    for (final MapEntry(:key, :value) in saved.entries) {
      original[key] = value;
      f[key] = value;
    }
    _text(saved);
    merges++;
  }

  void _text(Map<String, Object?> v) {
    if (v.containsKey('year')) year = '${v['year'] ?? ''}';
    if (v.containsKey('month')) month = '${v['month'] ?? ''}';
    if (v.containsKey('day')) day = '${v['day'] ?? ''}';
    if (v['authors'] is List) authors = (v['authors']! as List).join(', ');
    if (v['artists'] is List) artists = (v['artists']! as List).join(', ');
    if (v['urls'] is List) links = _links(v['urls']);
  }

  /// Gives this book [other]'s value for [field], as edited.
  void copyFrom(BookDraft other, String field) {
    final value = other.edited()[field];
    f[field] = value is List ? [...value] : value;
    _text({field: value});
    if (field == 'category') otherCategory = other.otherCategory;
    merges++;
  }
}

/// The fields a bulk edit can give every book: not the ones that are each
/// book's own (ISBN, product code), and who can see it only for admins.
List<String> bookCopyable({required bool admin}) => [
  'description',
  'category',
  'genres',
  'tags',
  'authors',
  'artists',
  'publisher',
  'license',
  'version',
  'language',
  'year',
  'month',
  'day',
  'urls',
  'is_explicit',
  if (admin) 'access_level',
];

/// A system being edited.
class SystemDraft {
  SystemDraft(this.system)
    : original = systemEditFields(system),
      year = system.year?.toString() ?? '',
      publishers = [for (final p in system.publishers) (label: p.name, url: p.url)],
      links = [for (final l in system.urls) (label: l.label, url: l.url)],
      builders = [for (final l in system.characterBuilderUrls) (label: l.label, url: l.url)] {
    f.addAll(original);
  }

  SystemDetail system;
  final Map<String, Object?> original;
  final f = <String, Object?>{};
  String year;
  List<EditLink> publishers;
  List<EditLink> links;
  List<EditLink> builders;
  int merges = 0;

  /// Why it can't be saved, or null.
  String? get problem {
    if ('${f['name'] ?? ''}'.trim().isEmpty) return 'A system needs a name.';
    return dateProblem(year, '', '');
  }

  Map<String, Object?> edited() => {
    ...f,
    'name': '${f['name'] ?? ''}'.trim(),
    'publishers': [
      for (final p in publishers)
        if (p.label.trim().isNotEmpty) {'name': p.label.trim(), 'url': p.url.trim()},
    ],
    'urls': cleanLinks(links),
    'character_builder_urls': cleanLinks(builders),
    'year': parseDate(year, '', '').year,
  };

  Map<String, Object?> changes({required bool admin}) =>
      fieldChanges(original, edited(), admin: admin);

  void merge(Map<String, Object?> saved) {
    for (final MapEntry(:key, :value) in saved.entries) {
      original[key] = value;
      f[key] = value;
    }
    _text(saved);
    merges++;
  }

  void _text(Map<String, Object?> v) {
    if (v.containsKey('year')) year = '${v['year'] ?? ''}';
    if (v.containsKey('publishers')) publishers = _links(v['publishers'], name: 'name');
    if (v.containsKey('urls')) links = _links(v['urls']);
    if (v.containsKey('character_builder_urls')) builders = _links(v['character_builder_urls']);
  }

  void copyFrom(SystemDraft other, String field) {
    final value = other.edited()[field];
    f[field] = value is List ? [...value] : value;
    _text({field: value});
    merges++;
  }
}

/// The fields a bulk edit can give every system: not its name or cover book.
List<String> systemCopyable({required bool admin}) => [
  'description',
  'system_family',
  'parent_system',
  'edition',
  'license',
  'year',
  'genres',
  'tags',
  'dice_materials',
  'publishers',
  'urls',
  'character_builder_urls',
  'is_explicit',
  if (admin) 'access_level',
];

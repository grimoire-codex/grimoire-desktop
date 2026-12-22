import 'generated/models.g.dart';

// Browsing the library: the sort and filter state (shaped as the web's, so a
// saved filter made on either works on both), the grouped tag expression, the
// systems grid's sort and filter, and the letter rail beside a long list.
// Mirrors the web's applySystemSortFilter, specialFilters, tagQuery and
// thumbIndex.

// ------------------------------------------------------------ special values

/// A select filter's "has no value" choice.
const filterNone = '__grim:none__';

/// A select filter's "has any value" choice.
const filterAny = '__grim:any__';

bool isSpecialFilter(Object? v) => v == filterNone || v == filterAny;

/// Whether [field] holds nothing: null, blank text, or an empty list.
bool isEmptyField(Object? field) {
  if (field is List) return field.isEmpty;
  return field == null || '$field'.trim().isEmpty;
}

/// A select filter's value, taken from a list when an old preset saved one.
Object? firstValue(Object? v) => v is List ? (v.isEmpty ? null : v.first) : v;

/// Whether [field] passes select filter [wanted]: none, any, or one value
/// (matched without case, and anywhere in a list).
bool matchesSelect(Object? field, Object? wanted) {
  if (wanted == null || wanted == '') return true;
  if (wanted == filterNone) return isEmptyField(field);
  if (wanted == filterAny) return !isEmptyField(field);
  final w = '$wanted'.toLowerCase();
  if (field is List) return field.any((v) => '$v'.toLowerCase() == w);
  return '${field ?? ''}'.toLowerCase() == w;
}

// ------------------------------------------------------------ tag expression

/// One AND term of a tag filter: tags OR'd together, required or ruled out.
class TagGroup {
  const TagGroup(this.tags, {this.exclude = false});

  final List<String> tags;
  final bool exclude;

  Map<String, Object?> toJson() => {'mode': exclude ? 'exclude' : 'include', 'tags': tags};

  @override
  bool operator ==(Object other) =>
      other is TagGroup &&
      other.exclude == exclude &&
      other.tags.length == tags.length &&
      [for (var i = 0; i < tags.length; i++) other.tags[i] == tags[i]].every((x) => x);

  @override
  int get hashCode => Object.hash(exclude, Object.hashAll(tags));

  @override
  String toString() => '${exclude ? 'NOT ' : ''}$tags';
}

/// A saved tag filter as groups. An older flat list of tags meant "all of
/// these", so it reads as one group per tag; empty groups are dropped.
List<TagGroup> tagGroups(Object? value) {
  if (value is! List || value.isEmpty) return const [];
  // Decided on the first usable entry, so a stray null can't make a group
  // list read as a list of tags. (Not firstWhere: a typed list refuses null.)
  Object? first;
  for (final v in value) {
    if (v != null) {
      first = v;
      break;
    }
  }
  final List<TagGroup> groups;
  if (first is Map) {
    groups = [
      for (final g in value)
        if (g is Map && g['tags'] is List)
          TagGroup([
            for (final t in g['tags'] as List)
              if (t is String) t,
          ], exclude: g['mode'] == 'exclude'),
    ];
  } else {
    groups = [
      for (final t in value)
        if (t is String) TagGroup([t]),
    ];
  }
  return [
    for (final g in groups)
      if (g.tags.isNotEmpty) g,
  ];
}

/// The tags named anywhere in the expression, special values left out.
List<String> queryTags(Object? value) => {
  for (final g in tagGroups(value))
    for (final t in g.tags)
      if (!isSpecialFilter(t)) t,
}.toList();

/// Whether an item with [tags] passes the expression: every group must hit
/// (or, for an excluded one, miss); inside a group any tag will do.
bool matchesTagQuery(Object? value, List<String>? tags) {
  final groups = tagGroups(value);
  if (groups.isEmpty) return true;
  final owned = {for (final t in tags ?? const <String>[]) t.toLowerCase()};
  final empty = owned.isEmpty;
  bool hit(String term) => switch (term) {
    filterNone => empty,
    filterAny => !empty,
    _ => owned.contains(term.toLowerCase()),
  };
  for (final g in groups) {
    final any = g.tags.any(hit);
    if (g.exclude ? any : !any) return false;
  }
  return true;
}

/// "Building AND (store OR shop) AND NOT (ruined)".
String describeTagQuery(Object? value) {
  String term(String t) => switch (t) {
    filterNone => 'No tags',
    filterAny => 'Any tags',
    _ => t,
  };
  return [
    for (final g in tagGroups(value))
      g.exclude
          ? 'NOT (${g.tags.map(term).join(' OR ')})'
          : g.tags.length > 1
          ? '(${g.tags.map(term).join(' OR ')})'
          : term(g.tags.single),
  ].join(' AND ');
}

/// [tag] taken out wherever it is required, or added as one more AND term.
List<TagGroup> toggleQueryTag(Object? value, String tag) {
  final groups = tagGroups(value);
  final lower = tag.toLowerCase();
  final present = groups.any((g) => !g.exclude && g.tags.any((t) => t.toLowerCase() == lower));
  if (!present) {
    return [
      ...groups,
      TagGroup([tag]),
    ];
  }
  return [
    for (final g in groups)
      if (g.tags.where((t) => t.toLowerCase() != lower).toList() case final kept
          when kept.isNotEmpty)
        TagGroup(kept, exclude: g.exclude),
  ];
}

// ------------------------------------------------------------ sort and filter

/// A list's sort and filters, as a saved filter's `state` holds them:
/// `{sort, order, filters: {search, genre, family, tags, favorites, ...}}`.
class SortFilterState {
  const SortFilterState({this.sort = 'name', this.order = 'asc', this.filters = const {}});

  factory SortFilterState.fromJson(Map<String, Object?>? json) => SortFilterState(
    sort: json?['sort'] is String ? json!['sort']! as String : 'name',
    order: json?['order'] == 'desc' ? 'desc' : 'asc',
    filters: json?['filters'] is Map
        ? (json!['filters']! as Map).cast<String, Object?>()
        : const {},
  );

  final String sort;
  final String order;
  final Map<String, Object?> filters;

  bool get descending => order == 'desc';
  String get search => '${filters['search'] ?? ''}';

  Map<String, Object?> toJson() => {'sort': sort, 'order': order, 'filters': filters};

  SortFilterState copyWith({String? sort, String? order, Map<String, Object?>? filters}) =>
      SortFilterState(
        sort: sort ?? this.sort,
        order: order ?? this.order,
        filters: filters ?? this.filters,
      );

  /// With filter [key] set to [value]; null, false or blank removes it.
  SortFilterState withFilter(String key, Object? value) {
    final next = {...filters}..remove(key);
    final blank =
        value == null ||
        value == false && key == 'favorites' ||
        value is String && value.isEmpty ||
        value is List && value.isEmpty;
    if (!blank) next[key] = value;
    return copyWith(filters: next);
  }

  /// The filters set besides the name search, as the Filters button counts them.
  int get activeCount => [
    for (final e in filters.entries)
      if (e.key != 'search' &&
          !(e.key == 'tags' && tagGroups(e.value).isEmpty) &&
          // Hiding explicit systems is a filter; favorites off is none.
          !(e.key == 'favorites' && e.value != true) &&
          e.value != null &&
          e.value != '')
        e.key,
  ].length;

  @override
  bool operator ==(Object other) =>
      other is SortFilterState &&
      other.sort == sort &&
      other.order == order &&
      _sameJson(other.filters, filters);

  @override
  int get hashCode => Object.hash(sort, order, filters.length);
}

bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length && a.keys.every((k) => b.containsKey(k) && _sameJson(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is TagGroup || b is TagGroup) {
    return _sameJson(a is TagGroup ? a.toJson() : a, b is TagGroup ? b.toJson() : b);
  }
  return a == b;
}

/// The ways the systems grid sorts.
const systemSorts = {'name': 'Name', 'book_count': 'Books', 'page_count': 'Pages', 'year': 'Year'};

/// [systems] filtered and sorted by [state]. A container ranks by everything
/// it holds ([collectionTotals]) unless its children are listed beside it.
List<SystemSummary> applySystemSortFilter(
  List<SystemSummary> systems,
  SortFilterState state, {
  bool Function(String id)? isFavorite,
  bool collectionTotals = true,
}) {
  final f = state.filters;
  final search = state.search.trim().toLowerCase();
  final explicit = f['explicit'];
  final out = [
    for (final s in systems)
      if ((search.isEmpty || s.name.toLowerCase().contains(search)) &&
          (explicit is! bool || s.isExplicit == explicit) &&
          matchesSelect(s.genres, f['genre']) &&
          matchesSelect(s.systemFamily, f['family']) &&
          matchesSelect(s.parentSystem, f['parent_system']) &&
          matchesSelect(s.edition, f['edition']) &&
          matchesSelect(s.diceMaterials, firstValue(f['dice'])) &&
          (f['favorites'] != true || isFavorite == null || isFavorite(s.id)) &&
          matchesTagQuery(f['tags'], s.tags))
        s,
  ];
  int books(SystemSummary s) =>
      collectionTotals && s.collectionBookCount > 0 ? s.collectionBookCount : s.bookCount;
  int pages(SystemSummary s) =>
      collectionTotals && s.collectionPageCount > 0 ? s.collectionPageCount : s.totalPageCount;
  final int Function(SystemSummary, SystemSummary) cmp = switch (state.sort) {
    'book_count' => (a, b) => books(a).compareTo(books(b)),
    'page_count' => (a, b) => pages(a).compareTo(pages(b)),
    'year' => (a, b) => (a.year ?? 0).compareTo(b.year ?? 0),
    _ => (a, b) => compareNames(a.name, b.name),
  };
  final dir = state.descending ? -1 : 1;
  // A stable sort, so ties keep the server's (name) order. A system with no
  // year goes last whichever way round (the web puts it first descending).
  final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
  indexed.sort((a, b) {
    if (state.sort == 'year' && (a.$2.year == null) != (b.$2.year == null)) {
      return a.$2.year == null ? 1 : -1;
    }
    final c = dir * cmp(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final (_, s) in indexed) s];
}

/// The values a select filter offers: every one the rows hold, A to Z.
List<String> filterOptions(Iterable<SystemSummary> systems, Object? Function(SystemSummary) pick) {
  final values = <String>{};
  for (final s in systems) {
    final v = pick(s);
    if (v is List) {
      values.addAll([
        for (final x in v)
          if ('$x'.isNotEmpty) '$x',
      ]);
    } else if (v != null && '$v'.isNotEmpty) {
      values.add('$v');
    }
  }
  return values.toList()..sort(compareNames);
}

// ------------------------------------------------------------ the grid's systems

/// A system worth a place in the library: it holds books, or is a container
/// holding other systems.
bool systemVisible(SystemSummary s) =>
    s.bookCount > 0 || (s.containerKind.isNotEmpty && s.childCount > 0);

/// System-agnostic books and one-page collections, shown as chips above the grid.
bool isSpecialCollection(SystemSummary s) => s.isSystemAgnostic || s.isOnePage;

/// Whether [s] has a card in the grid. Grouped, a container stands for what it
/// holds and its children stay inside; flattened, the children take its place
/// (it keeps a card only for books of its own). A one-page collection's games
/// never spill into the grid.
bool inSystemGrid(SystemSummary s, {required bool grouped}) =>
    systemVisible(s) &&
    !isSpecialCollection(s) &&
    !(s.parentId != null && s.parentIsOnePage) &&
    (grouped ? s.parentId == null : s.containerKind.isEmpty || s.bookCount > 0);

/// Whether the grouped and flat views differ at all.
bool hasContainers(List<SystemSummary> systems) =>
    systems.any((s) => s.containerKind.isNotEmpty && !isSpecialCollection(s) && s.childCount > 0);

/// What a container's card says it is.
String containerLabel(String kind) => switch (kind) {
  'parent' => 'System collection',
  'family' => 'Family',
  'publisher' => 'Publisher',
  'one_page' || 'one-page' => 'One-page games',
  '' => '',
  _ => 'Collection',
};

// ------------------------------------------------------------ names

/// Letters folded onto the one the library files them under: accents dropped,
/// and the few letters that don't decompose (Æ, Ł, Ø, ß...) mapped by hand.
const _fold = {
  'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A', 'Ā': 'A', 'Ă': 'A', 'Ą': 'A', //
  'Æ': 'A', 'Ç': 'C', 'Ć': 'C', 'Č': 'C', 'Ď': 'D', 'Đ': 'D', 'Ð': 'D', //
  'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E', 'Ē': 'E', 'Ė': 'E', 'Ę': 'E', 'Ě': 'E', //
  'Ğ': 'G', 'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I', 'Ī': 'I', 'İ': 'I', 'ı': 'i', //
  'Ł': 'L', 'Ľ': 'L', 'Ñ': 'N', 'Ń': 'N', 'Ň': 'N', //
  'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O', 'Ø': 'O', 'Ő': 'O', 'Œ': 'O', //
  'Ř': 'R', 'Ś': 'S', 'Š': 'S', 'Ş': 'S', 'ẞ': 'S', 'ß': 's', 'Ť': 'T', 'Ţ': 'T', //
  'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U', 'Ū': 'U', 'Ů': 'U', 'Ű': 'U', //
  'Ý': 'Y', 'Ÿ': 'Y', 'Ź': 'Z', 'Ż': 'Z', 'Ž': 'Z', 'Þ': 'Þ',
};

String _foldChar(String c) {
  final upper = c.toUpperCase();
  final folded = _fold[c] ?? _fold[upper];
  if (folded == null) return c;
  return c == upper ? folded : folded.toLowerCase();
}

/// [name] with accents folded and case dropped, for sorting the way a reader
/// expects: "Élan" among the E's.
String sortKey(String name) => name.split('').map(_foldChar).join().toLowerCase();

/// Names in library order.
int compareNames(String a, String b) {
  final c = sortKey(a).compareTo(sortKey(b));
  return c != 0 ? c : a.compareTo(b);
}

// ------------------------------------------------------------ the letter rail

/// The rail letter for [name]: its first letter, accents folded and upper-cased;
/// a digit or symbol files under `#`.
String indexLetter(String? name) {
  final text = (name ?? '').trimLeft();
  if (text.isEmpty) return '#';
  final first = String.fromCharCode(text.runes.first);
  final base = _foldChar(first).toUpperCase();
  final code = first.runes.first;
  // A letter has case (Latin, Greek, Cyrillic...), or comes from a script
  // without it; anything else (digits, quotes, "…") is a symbol.
  final isLetter =
      base.toLowerCase() != base.toUpperCase() ||
      first == 'Þ' ||
      _caselessScripts.any((r) => code >= r.$1 && code <= r.$2);
  return isLetter ? base : '#';
}

/// Scripts without case whose names keep their own first letter: Hebrew and
/// Arabic, the Indic scripts, Thai, kana, CJK, Hangul.
const _caselessScripts = [
  (0x0590, 0x08FF),
  (0x0900, 0x0DFF),
  (0x0E00, 0x0FFF),
  (0x3040, 0x30FF),
  (0x3400, 0x9FFF),
  (0xAC00, 0xD7AF),
];

/// The decade a year falls in ("1990s"), or `#` when it is unknown.
String decadeKey(int? year) => year == null ? '#' : '${year ~/ 10 * 10}s';

/// One run of a list sharing a rail key.
class IndexRun {
  IndexRun({required this.key, required this.label, required this.start});

  /// Unique within the list.
  final String key;

  /// What the tab shows ("T", "#", "1990s").
  final String label;

  /// Where the run starts in the list.
  final int start;
  int count = 0;
  final preview = <String>[];
}

/// [names] (in display order) cut into runs of the same [keyOf]. A key that
/// comes back after another starts a run of its own.
List<IndexRun> buildRuns<T>(List<T> items, String Function(T) keyOf, String Function(T) nameOf) {
  final runs = <IndexRun>[];
  final seen = <String, int>{};
  for (var i = 0; i < items.length; i++) {
    final label = keyOf(items[i]);
    if (runs.isEmpty || runs.last.label != label) {
      final repeat = seen[label] ?? 0;
      seen[label] = repeat + 1;
      runs.add(IndexRun(key: repeat == 0 ? label : '$label~$repeat', label: label, start: i));
    }
    final run = runs.last..count += 1;
    if (run.preview.length < 4) run.preview.add(nameOf(items[i]));
  }
  return runs;
}

/// A tab on the rail: one run, or neighbours merged ("U–Z").
class RailTab {
  const RailTab({
    required this.label,
    required this.start,
    required this.count,
    required this.preview,
    required this.keys,
  });

  final String label;
  final int start;
  final int count;
  final List<String> preview;
  final List<String> keys;
}

/// [runs] as at most [maxTabs] tabs: while there are too many, the neighbouring
/// pair holding the fewest rows merges, so sparse letters fold together first.
List<RailTab> mergeTabs(List<IndexRun> runs, int maxTabs) {
  final tabs = [
    for (final r in runs)
      RailTab(label: r.label, start: r.start, count: r.count, preview: r.preview, keys: [r.key]),
  ];
  final limit = maxTabs < 1 ? 1 : maxTabs;
  while (tabs.length > limit) {
    var best = 0;
    for (var i = 1; i < tabs.length - 1; i++) {
      if (tabs[i].count + tabs[i + 1].count < tabs[best].count + tabs[best + 1].count) best = i;
    }
    final a = tabs[best];
    final b = tabs[best + 1];
    final first = a.label.split('–').first;
    final last = b.label.split('–').last;
    tabs.replaceRange(best, best + 2, [
      RailTab(
        label: first == last ? first : '$first–$last',
        start: a.start,
        count: a.count + b.count,
        preview: [...a.preview, ...b.preview].take(4).toList(),
        keys: [...a.keys, ...b.keys],
      ),
    ]);
  }
  return tabs;
}

/// Whether typing [char] moves to [tab]: its letter, or one inside its range.
bool tabMatches(RailTab tab, String char) {
  final c = indexLetter(char);
  final parts = tab.label.split('–');
  final first = parts.first;
  final last = parts.last;
  if (first == c || last == c) return true;
  if (first.length != 1 || last.length != 1) return false;
  return first.compareTo(c) <= 0 && c.compareTo(last) <= 0;
}

/// Whether a list earns a rail: long enough, cut into enough runs.
bool railWorthwhile(int items, int runs) => items >= 30 && runs >= 3;

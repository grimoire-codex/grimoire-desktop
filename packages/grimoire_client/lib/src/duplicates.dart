// Duplicate detection: groups of copies, which copy a merge keeps, and what a
// merge will do. Mirrors the web's utils/duplicateGroups and its merge summary.

import 'generated/models.g.dart';
import 'library_tools.dart' show variantKindsFor;
import 'media.dart' show formatFileSize;

/// The collections a scan can compare, in the order the app lists them.
const duplicateTypes = ['book', 'map', 'token', 'audio'];

/// Each collection's name in a list of duplicates.
const duplicateTypeNames = {
  'book': 'Books',
  'map': 'Maps',
  'token': 'Tokens',
  'audio': 'Audio',
  'model': '3D models',
};

/// How hard a scan looks, loosest last, with what each finds.
const duplicateAccuracies = <({String id, String label, String hint})>[
  (
    id: 'exact',
    label: 'Exact',
    hint: 'Byte-identical files only. Fastest, and never a false positive.',
  ),
  (
    id: 'high',
    label: 'High',
    hint: 'Identical files plus very close titles. Few false positives, and the usual choice.',
  ),
  (
    id: 'medium',
    label: 'Medium',
    hint: 'Identical files plus similar titles and overlapping text. Casts a wider net.',
  ),
  (
    id: 'low',
    label: 'Low',
    hint: 'Casts the widest net. Slowest, and expect matches that need judging.',
  ),
];

/// How sure a group is, strongest first: the list's second filter.
const matchStrengths = {
  'exact': 'Identical files',
  'text': 'Overlapping text',
  'metadata': 'Similar names',
};

/// Field names as the comparison shows them.
const duplicateFieldNames = {
  'album': 'Album',
  'artist': 'Artist',
  'category': 'Category',
  'content_hash': 'Content hash',
  'description': 'Description',
  'duration': 'Duration',
  'file_size': 'Size',
  'grid_size': 'Grid size',
  'is_explicit': 'Explicit',
  'isbn': 'ISBN',
  'language': 'Language',
  'map_type': 'Map type',
  'mime_type': 'Format',
  'page_count': 'Pages',
  'publisher': 'Publisher',
  'title': 'Title',
  'version': 'Version',
  'year': 'Year',
};

String duplicateFieldName(String field) => duplicateFieldNames[field] ?? field;

/// What points at a copy, as the merge moves it: (one, many), in the server's order.
const _referenceNames = <String, (String, String)>{
  'bookmarks': ('bookmark', 'bookmarks'),
  'favorites': ('favorite', 'favorites'),
  'tags': ('tag', 'tags'),
  'campaigns': ('campaign link', 'campaign links'),
  'leagues': ('league link', 'league links'),
  'share_links': ('share link', 'share links'),
  'access_grants': ('access grant', 'access grants'),
  'audio_sets': ('soundboard or playlist entry', 'soundboard or playlist entries'),
  'system_covers': ('system cover', 'system covers'),
  'system_links': ('link onto another system', 'links onto other systems'),
  'notes': ('campaign note that embeds it', 'campaign notes that embed it'),
};

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// A copy's reference counts in words, the non-zero ones only:
/// "2 bookmarks, 1 favorite". Empty when nothing points at it.
String referenceCountsText(Map<String, int> counts) => [
  for (final e in counts.entries)
    if (e.value > 0)
      if (_referenceNames[e.key] case final names?)
        _count(e.value, names.$1, names.$2)
      else
        '${e.value} ${e.key}',
].join(', ');

/// The copy to keep scores highest: a file on disk, then more pages, then
/// more bytes. What points at a copy doesn't count: a merge moves it all.
int keeperScore(GroupMember? m) {
  if (m == null) return -1;
  final present = m.isMissing ? 0 : 1;
  return present * 1000000000000000 + (m.pageCount ?? 0) * 10000000000 + m.fileSize;
}

/// The member a group should merge into: the best score, with the scan's own
/// suggestion breaking a tie.
GroupMember? pickKeeper(DuplicateGroupOut group) {
  if (group.members.isEmpty) return null;
  var best = group.members.first;
  for (final m in group.members) {
    final diff = keeperScore(m) - keeperScore(best);
    if (diff > 0 || (diff == 0 && m.id == group.suggestedParentId)) best = m;
  }
  return best;
}

/// Every member byte-identical: the one case a merge needs no judgement.
bool isExactGroup(DuplicateGroupOut group) {
  final members = group.members;
  final hash = members.isEmpty ? null : members.first.contentHash;
  return members.length >= 2 &&
      hash != null &&
      hash.isNotEmpty &&
      members.every((m) => m.contentHash == hash);
}

/// The strongest claim a group makes: `exact`, `text` or `metadata`.
String matchStrength(DuplicateGroupOut group) {
  if (isExactGroup(group)) return 'exact';
  if (group.reasons.contains('text')) return 'text';
  return 'metadata';
}

/// [groups] of collection [type] and strength [match]; empty means any.
List<DuplicateGroupOut> filterGroups(
  List<DuplicateGroupOut> groups, {
  String type = '',
  String match = '',
}) => [
  for (final g in groups)
    if ((type.isEmpty || g.resourceType == type) && (match.isEmpty || matchStrength(g) == match)) g,
];

/// The merge that settles [group] into its keeper.
Map<String, Object?> groupMerge(DuplicateGroupOut group) {
  final keep = pickKeeper(group)?.id ?? '';
  return {
    'resource_type': group.resourceType,
    'keep_id': keep,
    'merge_ids': [
      for (final m in group.members)
        if (m.id != keep) m.id,
    ],
  };
}

/// A copy's size, pages and whether its file is gone: "2 MB · 120p · File missing".
String copyFacts({required int fileSize, int? pageCount, String? system, bool missing = false}) => [
  formatFileSize(fileSize),
  if ((pageCount ?? 0) > 0) '${pageCount}p',
  if (system != null && system.isNotEmpty) system,
  if (missing) 'File missing',
].join(' · ');

/// The progress of a running scan: "book · hashing · 40%".
String scanProgressText(ScanStatus s) {
  final pct = s.total > 0 ? (s.scanned * 100 / s.total).round().clamp(0, 100) : null;
  return [
    if (s.resourceType case final t? when t.isNotEmpty) t,
    if (s.phase case final p? when p.isNotEmpty) p,
    if (pct != null) '$pct%',
  ].join(' · ');
}

/// The kinds a version of [type] can be, keeping [current] when the item
/// already carries one the collection no longer offers.
List<String> versionKindsFor(String type, [String current = '']) {
  final kinds = variantKindsFor(type);
  if (current.isEmpty || kinds.contains(current)) return kinds;
  return [...kinds, current];
}

/// One line of a merge's summary. [items] lists under it; [tone] is
/// `danger` for files leaving the disk and `warning` for a caution.
typedef MergeLine = ({String text, String tone, List<String> items});

MergeLine _line(String text, {String tone = '', List<String> items = const []}) =>
    (text: text, tone: tone, items: items);

/// What a merge will do, read from its dry run, or several summed (a batch):
/// fields filled in, references moved, versions re-homed, files deleted, and
/// any warnings. Says nothing the merge doesn't do.
List<MergeLine> mergeSummary(List<MergeResult> results) {
  if (results.isEmpty) return const [];
  final single = results.length == 1 ? results.single : null;
  final lines = <MergeLine>[];
  if (single != null && single.fields.isNotEmpty) {
    final names = [for (final f in single.fields) duplicateFieldName(f.field)];
    lines.add(_line('Fills in ${names.join(', ')} from the other copies.'));
  }
  final fieldCount = results.fold<int>(0, (n, r) => n + r.fields.length);
  if (single == null && fieldCount > 0) {
    lines.add(
      _line('Fills in ${_count(fieldCount, 'blank field', 'blank fields')} from the other copies.'),
    );
  }
  final tags = <String>{for (final r in results) ...r.tagsAdded};
  if (tags.isNotEmpty) lines.add(_line('Adds tags: ${tags.join(', ')}.'));

  final moves = <String>[];
  for (final e in _referenceNames.entries) {
    var moved = 0, deduplicated = 0;
    for (final r in results) {
      moved += r.references[e.key]?.moved ?? 0;
      deduplicated += r.references[e.key]?.deduplicated ?? 0;
    }
    if (moved + deduplicated == 0) continue;
    moves.add(
      _count(moved + deduplicated, e.value.$1, e.value.$2) +
          (deduplicated > 0 ? ' ($deduplicated already there, so merged into it)' : ''),
    );
  }
  lines.add(
    moves.isEmpty
        ? _line('Nothing points at the other copies, so nothing needs moving.')
        : _line('Moves to the kept copy:', items: moves),
  );

  final reparented = results.fold<int>(0, (n, r) => n + r.variantsReparented);
  if (reparented > 0) {
    lines.add(
      _line(
        reparented == 1
            ? '1 version moves under the kept copy.'
            : '$reparented versions move under the kept copy.',
      ),
    );
  }
  if (single?.keeperPromoted ?? false) {
    lines.add(_line('The kept copy becomes the main version of its family.'));
  }
  final files = [for (final r in results) ...r.files];
  final deleting = [
    for (final f in files)
      if (f.delete) f,
  ];
  final keeping = files.length - deleting.length;
  if (deleting.isNotEmpty) {
    lines.add(
      _line(
        'Deletes ${_count(deleting.length, 'file', 'files')} from disk:',
        tone: 'danger',
        items: single == null ? const [] : [for (final f in deleting) f.path],
      ),
    );
  }
  if (keeping > 0) {
    lines.add(
      _line(
        keeping == 1
            ? 'Leaves 1 file on disk - only its library entry is removed.'
            : 'Leaves $keeping files on disk - only their library entries are removed.',
      ),
    );
  }
  for (final r in results) {
    for (final w in r.warnings) {
      lines.add(_line(mergeWarningText(w), tone: 'warning'));
    }
  }
  return lines;
}

/// A merge warning in words.
String mergeWarningText(MergeWarning w) {
  final n = w.count ?? 0;
  final text = switch (w.code) {
    'page_mismatch' =>
      n == 1
          ? '1 bookmark moves from a ${w.pages}-page copy to a ${w.keepPages}-page one, so it '
                'may not land on the same content.'
          : '$n bookmarks move from a ${w.pages}-page copy to a ${w.keepPages}-page one, so '
                'they may not land on the same content.',
    'keep_missing' => 'The copy you are keeping has no file on disk.',
    'read_only' => 'The library is mounted read-only, so the other files cannot be deleted.',
    _ => w.code,
  };
  final past = w.outOfRange;
  return past != null && past > 0 ? "$text $past point past the kept copy's last page." : text;
}

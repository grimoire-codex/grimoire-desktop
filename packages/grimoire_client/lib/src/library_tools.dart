import 'generated/models.g.dart';

// What the admin's Library area needs beyond the models: describing a scan,
// the rescan schedule in local time, cleanup counts, and the vocabularies of
// naming patterns and variant rules. Mirrors the web's RescanSection,
// scanPhaseLabel, rescanTime, DatabaseCleanupSection and VariantRuleRow.

/// The collections a scan walks, as its counters name them.
const scanCollections = ['books', 'maps', 'tokens', 'audio', 'models'];

int _n(int? v) => v ?? 0;

({int scanned, int total}) _counts(ScanStatusResponse s, String collection) => switch (collection) {
  'books' => (scanned: _n(s.scannedBooks), total: _n(s.totalBooks)),
  'maps' => (scanned: _n(s.scannedMaps), total: _n(s.totalMaps)),
  'tokens' => (scanned: _n(s.scannedTokens), total: _n(s.totalTokens)),
  'audio' => (scanned: _n(s.scannedAudio), total: _n(s.totalAudio)),
  _ => (scanned: _n(s.scannedModels), total: _n(s.totalModels)),
};

/// Files walked so far across every collection, of those to walk.
({int scanned, int total}) scanTotals(ScanStatusResponse s) {
  var scanned = 0;
  var total = 0;
  for (final c in scanCollections) {
    final n = _counts(s, c);
    scanned += n.scanned;
    total += n.total;
  }
  return (scanned: scanned, total: total);
}

int _pct(int done, int total) => total > 0 ? (done * 100 / total).round() : 0;

/// How far the walk is, or null before any totals are known.
int? scanPercent(ScanStatusResponse s) {
  final t = scanTotals(s);
  return t.total > 0 ? _pct(t.scanned, t.total) : null;
}

/// How far a running scan's current phase is, 0 to 1, or null when that
/// can't be told (the walk before its totals are known).
double? phaseProgress(ScanStatusResponse s) => switch (s.phase) {
  'indexing' => _n(s.toIndex) > 0 ? _n(s.indexed) / _n(s.toIndex) : null,
  'ocr' => _n(s.totalOcr) > 0 ? _n(s.ocrDone) / _n(s.totalOcr) : null,
  'thumbnails' => _n(s.totalThumbs) > 0 ? _n(s.thumbsDone) / _n(s.totalThumbs) : null,
  'reconciling' || 'pruning' => _n(s.stepTotal) > 0 ? _n(s.stepDone) / _n(s.stepTotal) : null,
  _ => switch (scanTotals(s)) {
    (scanned: final done, total: final total) when total > 0 => done / total,
    _ => null,
  },
};

/// A running scan in one line, as its button says it.
String scanPhaseLabel(ScanStatusResponse s) => switch (s.phase) {
  'indexing' => 'Indexing PDFs… ${_n(s.indexed)} / ${_n(s.toIndex)}',
  'ocr' => 'OCR… ${_n(s.ocrDone)} / ${_n(s.totalOcr)}',
  'thumbnails' => 'Rendering model previews (${_n(s.thumbsDone)}/${_n(s.totalThumbs)})…',
  'reconciling' => 'Checking for missing files… ${_pct(_n(s.stepDone), _n(s.stepTotal))}%',
  'pruning' => 'Removing vanished systems… ${_n(s.stepDone)} / ${_n(s.stepTotal)}',
  _ => switch (scanPercent(s)) {
    final int pct when s.phase == 'scanning' => 'Scanning… $pct%',
    _ => 'Scanning…',
  },
};

/// The line under a running scan's bar: its counts.
String? scanDetail(ScanStatusResponse s) {
  String of(int done, int total, [String what = '']) =>
      '${_pct(done, total)}% - $done of $total$what';
  switch (s.phase) {
    case 'indexing' when _n(s.toIndex) > 0:
      return of(_n(s.indexed), _n(s.toIndex), ' PDFs indexed');
    case 'ocr' when _n(s.totalOcr) > 0:
      return of(_n(s.ocrDone), _n(s.totalOcr), " scanned books OCR'd");
    case 'thumbnails' when _n(s.totalThumbs) > 0:
      return of(_n(s.thumbsDone), _n(s.totalThumbs), ' models');
    case 'reconciling' || 'pruning' when _n(s.stepTotal) > 0:
      return of(_n(s.stepDone), _n(s.stepTotal));
    case 'scanning':
      final t = scanTotals(s);
      if (t.total == 0) return null;
      return [
        '${_pct(t.scanned, t.total)}% (${t.scanned}/${t.total})',
        for (final c in scanCollections)
          if (_counts(s, c) case (scanned: final done, total: final total) when total > 0)
            '$done/$total $c',
      ].join(' · ');
  }
  return null;
}

/// The file being worked on, during OCR or model previews.
String? scanCurrent(ScanStatusResponse s) => switch (s.phase) {
  'ocr' => s.ocrCurrent,
  'thumbnails' => s.thumbsCurrent,
  _ => null,
};

String _plural(int n, String one, [String? many]) => n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';

/// What a finished scan found, for its summary; empty when nothing.
List<String> scanFindings(ScanStatusResponse s) => [
  if (_n(s.newBooks) > 0) '+${_plural(_n(s.newBooks), 'book')}',
  if (_n(s.newMaps) > 0) '+${_plural(_n(s.newMaps), 'map')}',
  if (_n(s.newTokens) > 0) '+${_plural(_n(s.newTokens), 'token')}',
  if (_n(s.newAudio) > 0) '+${_plural(_n(s.newAudio), 'audio track')}',
  if (_n(s.newModels) > 0) '+${_plural(_n(s.newModels), '3D model')}',
  if (_n(s.indexed) > 0) '${_plural(_n(s.indexed), 'PDF')} indexed',
  if (_n(s.updatedBooks) > 0) '${_n(s.updatedBooks)} updated',
];

/// The three ways a rescan treats metadata, with what each does.
const rescanModes = <String, ({String label, String description, String? warning})>{
  'new': (
    label: 'Find new files',
    description:
        'Add newly added files and flag any that have gone missing. Existing entries are left '
        'as they are.',
    warning: null,
  ),
  'missing': (
    label: 'Update missing metadata',
    description:
        'Also fill in empty fields from sidecar files (OPF, tags.json). Fields already set are '
        'kept.',
    warning: null,
  ),
  'replace': (
    label: 'Replace all metadata',
    description: 'Overwrite metadata with whatever the sidecar files provide.',
    warning: 'This overwrites fields edited in Grimoire.',
  ),
};

// ------------------------------------------------------------ the schedule

/// How often the library is rescanned; `off` stores as not enabled.
const scheduleIntervals = {
  'off': 'Off',
  'hourly': 'Every hour',
  'daily': 'Every day',
  'weekly': 'Every week',
};

/// Weekdays as the server numbers them, Monday first.
const scheduleWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A schedule's time and weekday (0 = Monday) in one time zone.
typedef ScheduleTime = ({int weekday, int hour, int minute});

const _minutesPerDay = 24 * 60;
const _minutesPerWeek = 7 * _minutesPerDay;

ScheduleTime _shifted(int weekday, int hour, int minute, int shift) {
  final total =
      ((weekday * _minutesPerDay + hour * 60 + minute + shift) % _minutesPerWeek +
          _minutesPerWeek) %
      _minutesPerWeek;
  return (
    weekday: total ~/ _minutesPerDay,
    hour: (total % _minutesPerDay) ~/ 60,
    minute: total % 60,
  );
}

/// A schedule stored in UTC, as it falls in a zone [offset] from UTC. The day
/// moves with the time: Monday 08:00 at UTC+10 is Sunday 22:00 in UTC.
ScheduleTime scheduleToLocal(ScheduleTime utc, Duration offset) =>
    _shifted(utc.weekday, utc.hour, utc.minute, offset.inMinutes);

/// A local schedule as the server stores it, in UTC.
ScheduleTime scheduleToUtc(ScheduleTime local, Duration offset) =>
    _shifted(local.weekday, local.hour, local.minute, -offset.inMinutes);

// ------------------------------------------------------------ watching

/// How the server notices changes to the library folder.
const watchModes = {'auto': 'Automatic', 'events': 'File system events', 'poll': 'Check regularly'};

/// What a watch mode does; [seconds] is how often `poll` looks.
String watchModeHelp(String mode, int seconds) => switch (mode) {
  'events' =>
    'Instant and light, but only hears about changes made on this machine. Changes made from '
        'another computer to a network share are missed.',
  'poll' =>
    'Looks through the whole library every $seconds seconds. Works on any share; set '
        'LIBRARY_WATCH_POLL_INTERVAL to look less often on a large library.',
  _ =>
    'Uses file system events, and checks regularly instead when the library is on a network '
        'share (NFS, SMB or a FUSE mount).',
};

/// What the watcher last reported doing.
String watchStateText(LibraryWatchState state, int seconds) => switch (state.state) {
  'watching' => 'Watching for changes.',
  'polling' => 'Checking for changes every $seconds seconds.',
  'unavailable' => "Can't watch the library: ${state.detail}",
  _ => 'Not watching. New files appear after a manual or scheduled rescan.',
};

// ------------------------------------------------------------ cleanup

/// The kinds of record a cleanup counts, in its order, with their names.
const cleanupKinds = {
  'books': ('book', 'books'),
  'maps': ('map', 'maps'),
  'tokens': ('token', 'tokens'),
  'audio': ('audio file', 'audio files'),
  'models': ('3D model', '3D models'),
};

int countOf(CollectionCounts c, String kind) => switch (kind) {
  'books' => c.books,
  'maps' => c.maps,
  'tokens' => c.tokens,
  'audio' => c.audio,
  _ => c.models,
};

int countSum(CollectionCounts c) => cleanupKinds.keys.fold(0, (n, k) => n + countOf(c, k));

/// "3 books", for each kind with any.
List<String> countLines(CollectionCounts c) => [
  for (final MapEntry(key: k, value: (one, many)) in cleanupKinds.entries)
    if (countOf(c, k) > 0) countOf(c, k) == 1 ? '1 $one' : '${countOf(c, k)} $many',
];

/// Whether every record of some kind is missing: more often an unmounted
/// folder than a real clear-out.
bool wholeKindMissing(CleanupPreviewResponse p) => cleanupKinds.keys.any(
  (k) => countOf(p.missing, k) > 0 && countOf(p.missing, k) == countOf(p.total, k),
);

// ------------------------------------------------------------ naming

bool canChangeTitle(PreviewRow r) => r.titleStatus == 'change';
bool canRename(PreviewRow r) => r.renameStatus == 'ok';

/// Whether either action could do anything to a preview row.
bool isActionable(PreviewRow r) => canChangeTitle(r) || canRename(r);

/// Why a preview row won't be renamed, or null when it will (or can't be told).
String? renameProblem(PreviewRow r) => switch (r.renameStatus) {
  'same' => 'Already named',
  'missing' => 'Missing ${[for (final f in r.missing) '{$f}'].join(', ')}',
  'too_long' => 'Name too long',
  'conflict' => 'Name already taken',
  _ => null,
};

/// Whether naming patterns can be set on [path]: a folder under books/.
bool namingFolder(String path) => path == 'books' || path.startsWith('books/');

// ------------------------------------------------------------ variant rules

/// How a rule matches a filename.
const variantMatches = {'token': 'Whole word', 'prefix': 'Starts with', 'suffix': 'Ends with'};

/// The collections a rule can be kept to, by their singular names.
const variantCollections = {
  'book': 'Books',
  'map': 'Maps',
  'token': 'Tokens',
  'audio': 'Audio',
  'model': 'Models',
};

/// The kinds each collection's versions can be, in review order. Mirrors the
/// server's `VARIANT_KINDS_BY_TYPE`.
const variantKindsByCollection = {
  'book': [
    'version',
    'printer-friendly',
    'form-fillable',
    'black-and-white',
    'spreads',
    'single-page',
    'other',
  ],
  'map': [
    'version',
    'gridded',
    'gridless',
    'universal-vtt',
    'video',
    'image',
    'printer-friendly',
    'black-and-white',
    'other',
  ],
  'token': ['version', 'color-variation', 'black-and-white', 'video', 'image', 'other'],
  'audio': ['version', 'remix', 'slowed', 'sped-up', 'other'],
  'model': ['version', 'presupported', 'unsupported', 'split', 'merged', 'other'],
};

/// The kinds a rule kept to [collection] may give (every kind for none),
/// `other` last.
List<String> variantKindsFor(String? collection) {
  if (collection != null) return variantKindsByCollection[collection] ?? const [];
  final all = <String>{
    for (final kinds in variantKindsByCollection.values)
      for (final k in kinds)
        if (k != 'other') k,
  };
  return [...all, 'other'];
}

/// [rule] kept to [collection], its kind dropped if that collection has none such.
VariantRule withCollection(VariantRule rule, String? collection) => VariantRule(
  match: rule.match,
  value: rule.value,
  label: rule.label,
  collection: collection,
  kind: rule.kind != null && variantKindsFor(collection).contains(rule.kind) ? rule.kind : null,
);

import 'generated/models.g.dart';
import 'media.dart';

// The library's audio: how tracks are named, the play queue, and the
// soundboard's pads. Mirrors the web's trackLabel.ts, AudioPlayerContext and
// SoundboardContext.

/// A length of time as a clock reads it: `3:07`, `1:02:09`.
String formatDuration(num? seconds) {
  final total = (seconds ?? 0) < 0 ? 0 : (seconds ?? 0).round();
  final h = total ~/ 3600, m = (total % 3600) ~/ 60, s = total % 60;
  final ss = '$s'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// How a track is named: `03 · Title`, its title alone, or its file name
/// without the extension when it has no title. An archive keeps its name.
String trackLabel({
  required String filename,
  String title = '',
  int? trackNumber,
  bool isArchive = false,
}) {
  if (isArchive) return filename;
  if (title.isEmpty) return fileStemOf(filename);
  if (trackNumber == null || trackNumber == 0) return title;
  return '${'$trackNumber'.padLeft(2, '0')} · $title';
}

/// The line under a track's name: artist and album, else its size; then its
/// length.
String trackDetails({String artist = '', String album = '', int? fileSize, num duration = 0}) {
  final parts = [
    for (final p in [artist, album])
      if (p.isNotEmpty) p,
  ];
  if (parts.isEmpty) parts.add(formatFileSize(fileSize ?? 0));
  if (duration > 0) parts.add(formatDuration(duration));
  return parts.join(' · ');
}

/// A file name without its extension.
String fileStemOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// A track in the play queue or on the soundboard.
class QueueTrack {
  const QueueTrack({required this.id, this.title = '', this.artist = '', this.hasArtwork = false});

  factory QueueTrack.of(AudioOut a) => QueueTrack(
    id: a.id,
    title: trackLabel(filename: a.filename, title: a.title, isArchive: a.isArchive),
    artist: a.artist,
    hasArtwork: a.hasArtwork,
  );

  factory QueueTrack.ofDetail(AudioDetailResponse a) => QueueTrack(
    id: a.id,
    title: trackLabel(filename: a.filename, title: a.title, isArchive: a.isArchive),
    artist: a.artist,
    hasArtwork: a.hasArtwork,
  );

  final String id;
  final String title;
  final String artist;
  final bool hasArtwork;

  @override
  bool operator ==(Object other) =>
      other is QueueTrack &&
      other.id == id &&
      other.title == title &&
      other.artist == artist &&
      other.hasArtwork == hasArtwork;

  @override
  int get hashCode => Object.hash(id, title, artist, hasArtwork);
}

/// Whether a track can be played: not an archive, and its file still there.
bool isPlayable(AudioOut a) => !a.isArchive && !a.isMissing;

/// The play queue and which of it is playing (-1 for none).
class PlayQueue {
  const PlayQueue([this.tracks = const [], this.index = -1]);

  final List<QueueTrack> tracks;
  final int index;

  bool get isEmpty => tracks.isEmpty;
  QueueTrack? get current => index >= 0 && index < tracks.length ? tracks[index] : null;
  bool get hasNext => index < tracks.length - 1;
  bool get hasPrevious => index > 0;

  /// [tracks] in place of the queue, playing from [at].
  static PlayQueue start(List<QueueTrack> tracks, [int at = 0]) =>
      tracks.isEmpty ? const PlayQueue() : PlayQueue(tracks, at.clamp(0, tracks.length - 1));

  /// [track] to play after the current one; on an empty queue, at once.
  PlayQueue insertNext(QueueTrack track) =>
      isEmpty ? PlayQueue([track], 0) : PlayQueue([...tracks]..insert(index + 1, track), index);

  /// [track] at the end; on an empty queue, at once.
  PlayQueue append(QueueTrack track) =>
      isEmpty ? PlayQueue([track], 0) : PlayQueue([...tracks, track], index);

  /// [more] at the end; on an empty queue, playing from the first.
  PlayQueue appendAll(List<QueueTrack> more) =>
      isEmpty ? start(more) : PlayQueue([...tracks, ...more], index);

  PlayQueue jumpTo(int i) => i < 0 || i >= tracks.length ? this : PlayQueue(tracks, i);

  /// The queue without track [i]. Taking out the current one moves on to the
  /// track after it, so [restarts] says the current track changed.
  ({PlayQueue queue, bool restarts}) removeAt(int i) {
    if (i < 0 || i >= tracks.length) return (queue: this, restarts: false);
    final rest = [...tracks]..removeAt(i);
    if (rest.isEmpty) return (queue: const PlayQueue(), restarts: false);
    if (i < index) return (queue: PlayQueue(rest, index - 1), restarts: false);
    if (i == index) {
      return (queue: PlayQueue(rest, index.clamp(0, rest.length - 1)), restarts: true);
    }
    return (queue: PlayQueue(rest, index), restarts: false);
  }

  /// Track [from] moved to [to], the current one followed.
  PlayQueue move(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= tracks.length || to >= tracks.length) {
      return this;
    }
    final next = [...tracks];
    next.insert(to, next.removeAt(from));
    var at = index;
    if (index == from) {
      at = to;
    } else if (from < index && to >= index) {
      at = index - 1;
    } else if (from > index && to <= index) {
      at = index + 1;
    }
    return PlayQueue(next, at);
  }

  /// The queue with each track's name brought up to date from [fresh].
  PlayQueue named(Map<String, QueueTrack> fresh) =>
      PlayQueue([for (final t in tracks) fresh[t.id] ?? t], index);
}

/// The chapter playing at [position] seconds: the last to start by then.
int chapterAt(List<AudioChapterOut> chapters, num position) {
  var at = -1;
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].start <= position) at = i;
  }
  return at;
}

/// A chapter's name, `Chapter 3` when it has none.
String chapterName(AudioChapterOut c, int index) =>
    c.title.trim().isEmpty ? 'Chapter ${index + 1}' : c.title;

// ------------------------------------------------------------ soundboard

/// One sound on the soundboard: a track, and whether it loops.
class Pad {
  const Pad({required this.id, this.title = '', this.loop = false});

  factory Pad.fromJson(Map<String, Object?> json) => Pad(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    loop: json['loop'] == true,
  );

  final String id;
  final String title;
  final bool loop;

  Pad copyWith({String? title, bool? loop}) =>
      Pad(id: id, title: title ?? this.title, loop: loop ?? this.loop);

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'loop': loop};

  @override
  bool operator ==(Object other) =>
      other is Pad && other.id == id && other.title == title && other.loop == loop;

  @override
  int get hashCode => Object.hash(id, title, loop);
}

/// The soundboard's grid: its columns, and how many rows show before it
/// scrolls.
class BoardLayout {
  const BoardLayout({this.cols = 4, this.rows = 4});

  /// [cols] and [rows] kept within what the board allows, 4 by 4 when unset.
  factory BoardLayout.clamped(Object? cols, Object? rows) =>
      BoardLayout(cols: _clamp(cols, 4, maxCols), rows: _clamp(rows, 4, maxRows));

  factory BoardLayout.fromJson(Map<String, Object?>? json) =>
      BoardLayout.clamped(json?['cols'], json?['rows']);

  static const maxCols = 8;
  static const maxRows = 15;

  static int _clamp(Object? v, int fallback, int max) {
    final n = v is num ? v.round() : fallback;
    return n < 1 ? 1 : (n > max ? max : n);
  }

  final int cols;
  final int rows;

  Map<String, Object?> toJson() => {'cols': cols, 'rows': rows};

  @override
  bool operator ==(Object other) =>
      other is BoardLayout && other.cols == cols && other.rows == rows;

  @override
  int get hashCode => Object.hash(cols, rows);
}

/// [pads] with each of [tracks] not already on the board added at the end,
/// and how many were added.
({List<Pad> pads, int added}) addPads(List<Pad> pads, List<QueueTrack> tracks) {
  final have = {for (final p in pads) p.id};
  final fresh = <Pad>[];
  for (final t in tracks) {
    if (have.add(t.id)) fresh.add(Pad(id: t.id, title: t.title));
  }
  return (pads: [...pads, ...fresh], added: fresh.length);
}

/// [pads] with pad [from] moved to [to].
List<Pad> movePad(List<Pad> pads, int from, int to) {
  if (from == to || from < 0 || to < 0 || from >= pads.length || to >= pads.length) return pads;
  final next = [...pads];
  next.insert(to, next.removeAt(from));
  return next;
}

/// A saved set's entries as pads, with their loops.
List<Pad> padsOfSet(AudioSetOut set) => [
  for (final e in set.entries) Pad(id: e.audioId, title: e.title, loop: e.loop),
];

/// A saved playlist's entries as queue tracks.
List<QueueTrack> tracksOfSet(AudioSetOut set) => [
  for (final e in set.entries)
    QueueTrack(id: e.audioId, title: e.title, artist: e.artist, hasArtwork: e.hasArtwork),
];

/// What a saved set's load says of tracks gone from the library, or null.
String? missingNotice(AudioSetOut set) {
  if (set.missing == 0) return null;
  if (set.entries.isEmpty) return 'None of the tracks are in your library any more.';
  return set.missing == 1
      ? '1 track is no longer in your library and was skipped.'
      : '${set.missing} tracks are no longer in your library and were skipped.';
}

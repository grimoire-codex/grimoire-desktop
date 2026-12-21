import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import 'track_player.dart';

/// What the player is doing: its queue, whether it plays, where it is in the
/// track, the track's chapters, and which panels are open.
class PlayerState {
  const PlayerState({
    this.queue = const PlayQueue(),
    this.playing = false,
    this.position = Duration.zero,
    this.duration,
    this.repeatOne = false,
    this.chapters = const [],
    this.error,
    this.showQueue = false,
    this.showChapters = false,
  });

  final PlayQueue queue;
  final bool playing;
  final Duration position;
  final Duration? duration;
  final bool repeatOne;
  final List<AudioChapterOut> chapters;

  /// Why the current track couldn't be played, when it couldn't.
  final String? error;
  final bool showQueue;
  final bool showChapters;

  QueueTrack? get current => queue.current;

  bool isCurrent(String id) => current?.id == id;
  bool isPlaying(String id) => playing && isCurrent(id);

  PlayerState copyWith({
    PlayQueue? queue,
    bool? playing,
    Duration? position,
    Duration? Function()? duration,
    bool? repeatOne,
    List<AudioChapterOut>? chapters,
    String? Function()? error,
    bool? showQueue,
    bool? showChapters,
  }) => PlayerState(
    queue: queue ?? this.queue,
    playing: playing ?? this.playing,
    position: position ?? this.position,
    duration: duration == null ? this.duration : duration(),
    repeatOne: repeatOne ?? this.repeatOne,
    chapters: chapters ?? this.chapters,
    error: error == null ? this.error : error(),
    showQueue: showQueue ?? this.showQueue,
    showChapters: showChapters ?? this.showChapters,
  );
}

/// The app's playlist player: one queue that keeps playing as the user moves
/// around the app, until it is closed or another library is opened. Mirrors
/// the web's `AudioPlayerContext`.
class PlayerController extends Notifier<PlayerState> {
  TrackPlayer? _player;
  final _subs = <StreamSubscription<Object?>>[];

  /// Counts track changes, so a slow load for a track since skipped is dropped.
  var _loading = 0;

  @override
  PlayerState build() {
    // Another library, or another user, starts with nothing playing.
    ref.watch(activeSourceProvider.select((s) => (s?.id, s?.username)));
    ref.onDispose(_release);
    return const PlayerState();
  }

  void _release() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    final player = _player;
    _player = null;
    if (player != null) unawaited(player.dispose());
  }

  TrackPlayer get _p {
    final existing = _player;
    if (existing != null) return existing;
    final player = ref.read(trackPlayerFactoryProvider)();
    _player = player;
    _subs.addAll([
      player.playing.listen((v) => state = state.copyWith(playing: v)),
      player.position.listen((v) => state = state.copyWith(position: v)),
      player.duration.listen((v) => state = state.copyWith(duration: () => v)),
      player.completed.listen((_) => _ended()),
    ]);
    return player;
  }

  /// Loads the current track, and plays it unless [play] is false.
  Future<void> _load({bool play = true}) async {
    final track = state.current;
    final ticket = ++_loading;
    state = state.copyWith(
      chapters: const [],
      position: Duration.zero,
      duration: () => null,
      error: () => null,
      showChapters: false,
    );
    if (track == null) return;
    try {
      await _p.open(track.id);
      if (ticket != _loading) return;
      if (play) _p.play();
    } on Object catch (e) {
      if (ticket != _loading) return;
      state = state.copyWith(
        playing: false,
        error: () => e is GrimoireException ? e.message : "Couldn't play ${track.title}.",
      );
      return;
    }
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    try {
      final chapters = await client.trackChapters(track.id);
      if (ticket == _loading) state = state.copyWith(chapters: chapters);
    } on GrimoireException {
      // A track without readable chapters simply has none.
    }
  }

  void _ended() {
    if (state.repeatOne) {
      unawaited(_p.seek(Duration.zero));
      _p.play();
      return;
    }
    next();
  }

  /// Plays [tracks] in place of the queue, from [at].
  Future<void> playQueue(List<QueueTrack> tracks, [int at = 0]) async {
    if (tracks.isEmpty) return;
    state = state.copyWith(queue: PlayQueue.start(tracks, at), showQueue: false);
    await _load();
  }

  /// Plays [track] after the current one; plays it at once when nothing is.
  Future<void> playNext(QueueTrack track) async {
    final wasEmpty = state.queue.isEmpty;
    state = state.copyWith(queue: state.queue.insertNext(track));
    if (wasEmpty) await _load();
  }

  /// Puts [tracks] at the end of the queue; plays them when nothing is.
  Future<void> addToQueue(List<QueueTrack> tracks) async {
    if (tracks.isEmpty) return;
    final wasEmpty = state.queue.isEmpty;
    state = state.copyWith(queue: state.queue.appendAll(tracks));
    if (wasEmpty) await _load();
  }

  /// Plays or pauses track [id]: the current one toggles, another starts.
  Future<void> playOrPause(QueueTrack track) async {
    if (state.isCurrent(track.id)) return toggle();
    final at = state.queue.tracks.indexWhere((t) => t.id == track.id);
    if (at >= 0) return jumpTo(at);
    await playQueue([track]);
  }

  Future<void> toggle() async {
    if (state.current == null) return;
    if (state.playing) {
      await _p.pause();
    } else if (state.error != null) {
      await _load();
    } else {
      _p.play();
    }
  }

  /// The next track; at the end of the queue, playing stops.
  Future<void> next() async {
    if (state.queue.hasNext) {
      state = state.copyWith(queue: state.queue.jumpTo(state.queue.index + 1));
      await _load();
    } else {
      await _player?.pause();
      state = state.copyWith(playing: false);
    }
  }

  /// Back to the start of the track, or, near its start, the one before.
  Future<void> previous() async {
    if (state.position > const Duration(seconds: 3) || !state.queue.hasPrevious) {
      await seek(Duration.zero);
      return;
    }
    state = state.copyWith(queue: state.queue.jumpTo(state.queue.index - 1));
    await _load();
  }

  Future<void> seek(Duration to) async {
    if (state.current == null) return;
    state = state.copyWith(position: to);
    await _p.seek(to);
  }

  /// Jumps to chapter [c] and plays from there.
  Future<void> playChapter(AudioChapterOut c) async {
    await seek(Duration(milliseconds: (c.start * 1000).round()));
    if (!state.playing) _p.play();
  }

  void toggleRepeat() => state = state.copyWith(repeatOne: !state.repeatOne);

  Future<void> jumpTo(int i) async {
    final next = state.queue.jumpTo(i);
    if (identical(next, state.queue)) return;
    state = state.copyWith(queue: next);
    await _load();
  }

  Future<void> removeAt(int i) async {
    final out = state.queue.removeAt(i);
    state = state.copyWith(queue: out.queue);
    if (out.queue.isEmpty) return close();
    if (out.restarts) await _load();
  }

  void move(int from, int to) => state = state.copyWith(queue: state.queue.move(from, to));

  /// Stops playing and empties the queue, which hides the player.
  Future<void> close() async {
    _loading++;
    await _player?.pause();
    state = PlayerState(repeatOne: state.repeatOne);
  }

  void showQueue(bool show) =>
      state = state.copyWith(showQueue: show, showChapters: show ? false : null);
  void showChapters(bool show) =>
      state = state.copyWith(showChapters: show, showQueue: show ? false : null);
}

final playerProvider = NotifierProvider<PlayerController, PlayerState>(PlayerController.new);

import 'dart:async';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/audio/soundboard_controller.dart';
import 'package:grimoire_desktop/audio/track_player.dart';

/// A track player that plays nothing: it records what it was asked to do,
/// and a test moves it along (to a position, to a track's end).
class FakeTrackPlayer implements TrackPlayer {
  FakeTrackPlayer(this.players);

  final FakePlayers players;
  final _playing = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration?>.broadcast();
  final _completed = StreamController<void>.broadcast();

  /// Everything asked of it, in order: `open a1`, `play`, `pause`, `seek 0:00`, `loop on`.
  final calls = <String>[];
  String? track;
  bool isPlaying = false;
  bool looping = false;
  bool disposed = false;

  @override
  Future<void> open(String audioId) async {
    calls.add('open $audioId');
    final refused = players.refuse[audioId];
    if (refused != null) throw GrimoireException(refused, statusCode: 404);
    track = audioId;
    _duration.add(players.durations[audioId] ?? const Duration(minutes: 3));
  }

  @override
  void play() {
    calls.add('play');
    isPlaying = true;
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    isPlaying = false;
    _playing.add(false);
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${formatDuration(to.inSeconds)}');
    _position.add(to);
  }

  @override
  Future<void> setLooping(bool loop) async {
    calls.add('loop ${loop ? 'on' : 'off'}');
    looping = loop;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  /// The track has played as far as [at].
  void reach(Duration at) => _position.add(at);

  /// The track has played to its end.
  void finish() {
    isPlaying = false;
    _playing.add(false);
    _completed.add(null);
  }

  @override
  Stream<bool> get playing => _playing.stream;
  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<Duration?> get duration => _duration.stream;
  @override
  Stream<void> get completed => _completed.stream;
}

/// The fake players a test's app made: the first is the playlist's, the rest
/// the soundboard's pads, in the order they were first played.
class FakePlayers {
  final made = <FakeTrackPlayer>[];

  /// Tracks that fail to open, with why.
  final refuse = <String, String>{};

  /// Track lengths; three minutes otherwise.
  final durations = <String, Duration>{};

  TrackPlayer make() {
    final p = FakeTrackPlayer(this);
    made.add(p);
    return p;
  }

  /// The player that last opened [audioId].
  FakeTrackPlayer? playing(String audioId) =>
      made.reversed.where((p) => p.track == audioId).firstOrNull;
}

/// The soundboard kept in memory, as the app keeps it in its preferences.
class MemorySoundboardStore implements SoundboardStore {
  final boards = <String, ({List<Pad> pads, BoardLayout layout})>{};

  @override
  Future<({List<Pad> pads, BoardLayout layout})?> read(String key) async => boards[key];

  @override
  Future<void> write(String key, List<Pad> pads, BoardLayout layout) async =>
      boards[key] = (pads: pads, layout: layout);
}

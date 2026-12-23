import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:just_audio/just_audio.dart';

import '../sources/client_providers.dart';
import '../offline/offline_items.dart';

/// Plays one track at a time: the playlist's player, or one soundboard pad.
/// Tests swap in a player of their own.
abstract class TrackPlayer {
  /// Gets track [audioId] ready, from the start, without playing it.
  Future<void> open(String audioId);
  void play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> setLooping(bool loop);
  Future<void> dispose();

  Stream<bool> get playing;
  Stream<Duration> get position;
  Stream<Duration?> get duration;

  /// Fires when a track plays to its end (and isn't looping).
  Stream<void> get completed;
}

typedef TrackPlayerFactory = TrackPlayer Function();

/// Makes the players the app plays through; tests swap it.
final trackPlayerFactoryProvider = Provider<TrackPlayerFactory>((ref) {
  return () => JustAudioTrackPlayer(
    () => ref.read(activeClientProvider),
    // A track on this device plays from here, whether or not the server answers.
    saved: (id) {
      final source = ref.read(activeSourceIdProvider);
      final items = ref.read(offlineItemsProvider.notifier);
      final item = source == null ? null : items.ready(source, 'audio', id);
      return item == null ? null : items.file(item).path;
    },
  );
});

/// A [TrackPlayer] on just_audio, reading each track through the signed-in
/// client, so its token is refreshed and it is asked for a range at a time.
class JustAudioTrackPlayer implements TrackPlayer {
  JustAudioTrackPlayer(this._client, {this._saved});

  final GrimoireClient? Function() _client;

  /// The path of a track's file on this device, if it is here.
  final String? Function(String audioId)? _saved;
  final _player = AudioPlayer();

  @override
  Future<void> open(String audioId) async {
    final path = _saved?.call(audioId);
    if (path != null) {
      await _player.setAudioSource(AudioSource.file(path));
      return;
    }
    final client = _client();
    if (client == null) throw const GrimoireException('Not signed in');
    await _player.setAudioSource(_TrackSource(client, audioId));
  }

  // just_audio's play() completes only once playback stops.
  @override
  void play() => unawaited(_player.play());

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration to) => _player.seek(to);

  @override
  Future<void> setLooping(bool loop) => _player.setLoopMode(loop ? LoopMode.one : LoopMode.off);

  @override
  Future<void> dispose() => _player.dispose();

  @override
  Stream<bool> get playing => _player.playingStream;

  @override
  Stream<Duration> get position => _player.positionStream;

  @override
  Stream<Duration?> get duration => _player.durationStream;

  @override
  Stream<void> get completed =>
      _player.processingStateStream.where((s) => s == ProcessingState.completed).map((_) {});
}

// StreamAudioSource is just_audio's "experimental" API, used on purpose: a
// plain URL source would carry one fixed token, which expires during a long
// track, where this reads through the client and its refresh.
// ignore: experimental_member_use
class _TrackSource extends StreamAudioSource {
  _TrackSource(this._client, this._id);

  final GrimoireClient _client;
  final String _id;

  @override
  // ignore: experimental_member_use
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final part = await _client.streamTrack(_id, start: start, end: end);
    // ignore: experimental_member_use
    return StreamAudioResponse(
      sourceLength: start == null ? null : part.total,
      contentLength: part.length,
      offset: part.offset,
      stream: part.bytes,
      contentType: part.contentType,
    );
  }
}

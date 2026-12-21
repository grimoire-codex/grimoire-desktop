import 'dart:async';
import 'dart:convert';

import 'dart:ui' show Offset;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import 'track_player.dart';

/// Where the soundboard is kept between runs: on this computer, as the web
/// keeps it in the browser, by library and user.
abstract class SoundboardStore {
  Future<({List<Pad> pads, BoardLayout layout})?> read(String key);
  Future<void> write(String key, List<Pad> pads, BoardLayout layout);
}

class PrefsSoundboardStore implements SoundboardStore {
  PrefsSoundboardStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<({List<Pad> pads, BoardLayout layout})?> read(String key) async {
    final raw = await _prefs.getString(key);
    if (raw == null) return null;
    try {
      final json = (jsonDecode(raw) as Map).cast<String, Object?>();
      return (
        pads: [
          for (final p in (json['pads'] as List? ?? const []).whereType<Map>())
            Pad.fromJson(p.cast<String, Object?>()),
        ],
        layout: BoardLayout.fromJson((json['layout'] as Map?)?.cast<String, Object?>()),
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, List<Pad> pads, BoardLayout layout) => _prefs.setString(
    key,
    jsonEncode({
      'pads': [for (final p in pads) p.toJson()],
      'layout': layout.toJson(),
    }),
  );
}

final soundboardStoreProvider = Provider<SoundboardStore>((ref) => PrefsSoundboardStore());

/// The soundboard: its pads, grid, which pads play, and whether it is open or
/// being arranged.
class BoardState {
  const BoardState({
    this.pads = const [],
    this.layout = const BoardLayout(),
    this.playing = const {},
    this.open = false,
    this.editing = false,
    this.offset = Offset.zero,
  });

  final List<Pad> pads;
  final BoardLayout layout;
  final Set<String> playing;
  final bool open;
  final bool editing;

  /// How far it has been dragged from its corner.
  final Offset offset;

  bool has(String id) => pads.any((p) => p.id == id);

  BoardState copyWith({
    List<Pad>? pads,
    BoardLayout? layout,
    Set<String>? playing,
    bool? open,
    bool? editing,
    Offset? offset,
  }) => BoardState(
    pads: pads ?? this.pads,
    layout: layout ?? this.layout,
    playing: playing ?? this.playing,
    open: open ?? this.open,
    editing: editing ?? this.editing,
    offset: offset ?? this.offset,
  );
}

/// Sounds layered over the playlist and each other, each pad its own player.
/// Mirrors the web's `SoundboardContext`.
class SoundboardController extends Notifier<BoardState> {
  final _players = <String, TrackPlayer>{};
  final _subs = <String, StreamSubscription<void>>{};
  final _opened = <String>{};
  String? _key;

  @override
  BoardState build() {
    final source = ref.watch(activeSourceProvider.select((s) => s?.id));
    final user = ref.watch(currentUserProvider.select((u) => u.value?.id));
    ref.onDispose(_release);
    _key = source == null || user == null ? null : 'grimoire_soundboard:$source:$user';
    final key = _key;
    if (key != null) {
      unawaited(
        ref.read(soundboardStoreProvider).read(key).then((saved) {
          if (saved != null && _key == key) {
            state = state.copyWith(pads: saved.pads, layout: saved.layout);
          }
        }),
      );
    }
    return const BoardState();
  }

  void _release() {
    for (final s in _subs.values) {
      s.cancel();
    }
    for (final p in _players.values) {
      unawaited(p.dispose());
    }
    _subs.clear();
    _players.clear();
    _opened.clear();
  }

  void _save() {
    final key = _key;
    if (key != null) {
      unawaited(ref.read(soundboardStoreProvider).write(key, state.pads, state.layout));
    }
  }

  void _setPlaying(String id, bool on) {
    final next = {...state.playing};
    on ? next.add(id) : next.remove(id);
    state = state.copyWith(playing: next);
  }

  TrackPlayer _playerFor(String id) => _players.putIfAbsent(id, () {
    final player = ref.read(trackPlayerFactoryProvider)();
    _subs[id] = player.completed.listen((_) => _setPlaying(id, false));
    return player;
  });

  /// A tap on a pad: a looping pad that plays stops; anything else plays from
  /// its start.
  Future<void> tap(Pad pad) async {
    if (pad.loop && state.playing.contains(pad.id)) return stop(pad.id);
    final player = _playerFor(pad.id);
    _setPlaying(pad.id, true);
    try {
      if (_opened.add(pad.id)) {
        await player.open(pad.id);
      } else {
        await player.seek(Duration.zero);
      }
      await player.setLooping(pad.loop);
      player.play();
    } on Object {
      _opened.remove(pad.id);
      _setPlaying(pad.id, false);
      rethrow;
    }
  }

  Future<void> stop(String id) async {
    _setPlaying(id, false);
    await _players[id]?.pause();
  }

  Future<void> stopAll() async {
    for (final id in [...state.playing]) {
      await stop(id);
    }
  }

  /// Puts [tracks] not already there on the board, and opens it; how many
  /// were added.
  int add(List<QueueTrack> tracks) {
    final out = addPads(state.pads, tracks);
    state = state.copyWith(pads: out.pads, open: true);
    if (out.added > 0) _save();
    return out.added;
  }

  /// Takes pad [id] off the board at once, then stops and lets go of its
  /// player.
  Future<void> remove(String id) async {
    state = state.copyWith(
      pads: [
        for (final p in state.pads)
          if (p.id != id) p,
      ],
      playing: {...state.playing}..remove(id),
    );
    _save();
    _opened.remove(id);
    final sub = _subs.remove(id);
    final player = _players.remove(id);
    unawaited(sub?.cancel());
    await player?.pause();
    await player?.dispose();
  }

  Future<void> setLoop(String id, bool loop) async {
    state = state.copyWith(
      pads: [for (final p in state.pads) p.id == id ? p.copyWith(loop: loop) : p],
    );
    _save();
    await _players[id]?.setLooping(loop);
  }

  void move(int from, int to) {
    state = state.copyWith(pads: movePad(state.pads, from, to));
    _save();
  }

  void setLayout(BoardLayout layout) {
    state = state.copyWith(layout: layout);
    _save();
  }

  /// Takes every pad off the board.
  Future<void> clear() async {
    for (final id in [for (final p in state.pads) p.id]) {
      await remove(id);
    }
  }

  /// The board as saved in [set]: its pads, loops and grid.
  Future<void> load(AudioSetOut set) async {
    await clear();
    state = state.copyWith(
      pads: padsOfSet(set),
      layout: BoardLayout.fromJson(set.layout),
      open: true,
    );
    _save();
  }

  void setOpen(bool open) => state = state.copyWith(open: open, editing: open ? null : false);
  void setEditing(bool editing) => state = state.copyWith(editing: editing);

  /// Drags the board by [delta]; the window keeps it in view.
  void moveBy(Offset delta) => state = state.copyWith(offset: state.offset + delta);
}

final soundboardProvider = NotifierProvider<SoundboardController, BoardState>(
  SoundboardController.new,
);

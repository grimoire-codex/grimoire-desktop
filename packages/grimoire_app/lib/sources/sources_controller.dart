import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'source.dart';
import 'source_store.dart';

/// Where sources are saved. Tests override it with an in-memory store.
final sourceStoreProvider = Provider<SourceStore>((ref) => DeviceSourceStore());

/// The libraries in the switcher, and which one is open.
class SourcesState {
  const SourcesState(this.sources, this.activeId);

  final List<Source> sources;
  final String? activeId;

  Source? get active => activeId == null ? null : byId(activeId!);

  Source? byId(String id) {
    for (final s in sources) {
      if (s.id == id) return s;
    }
    return null;
  }
}

final sourcesProvider = AsyncNotifierProvider<SourcesController, SourcesState>(
  SourcesController.new,
);

class SourcesController extends AsyncNotifier<SourcesState> {
  SourceStore get _store => ref.read(sourceStoreProvider);

  SourcesState get _current => state.requireValue;

  @override
  Future<SourcesState> build() async {
    final saved = await _store.load();
    final active = saved.activeId ?? (saved.sources.isEmpty ? null : saved.sources.first.id);
    return SourcesState(saved.sources, active);
  }

  /// A fresh, random id for a new source.
  static String newId() {
    final random = Random.secure();
    return List.generate(12, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Adds [source] and opens it.
  Future<void> add(Source source) async {
    await _store.saveCredentials(source.id, source.credentials);
    await _save(SourcesState([..._current.sources, source], source.id));
  }

  Future<void> select(String id) async {
    if (_current.byId(id) == null || _current.activeId == id) return;
    await _save(SourcesState(_current.sources, id));
  }

  Future<void> rename(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _save(_replace(id, (s) => s.copyWith(name: trimmed)));
  }

  /// Removes a source and its saved credentials. The next one, if any, opens.
  Future<void> remove(String id) async {
    final rest = [
      for (final s in _current.sources)
        if (s.id != id) s,
    ];
    final active = _current.activeId == id
        ? (rest.isEmpty ? null : rest.first.id)
        : _current.activeId;
    await _store.deleteCredentials(id);
    await _save(SourcesState(rest, active));
  }

  /// Records new credentials for a source: after sign-in, a token refresh or
  /// sign-out. A sign-in also says who signed in, and whether as a guest.
  Future<void> updateCredentials(
    String id,
    Credentials credentials, {
    String? username,
    bool? guest,
    String? guestCampaign,
  }) async {
    final source = state.value?.byId(id);
    if (source == null) return;
    final listChanged =
        (username != null && username != source.username) ||
        (guest != null && (guest != source.guest || guestCampaign != source.guestCampaign));
    if (source.credentials == credentials && !listChanged) return;
    state = AsyncData(
      _replace(
        id,
        (s) => s.copyWith(
          credentials: credentials,
          username: username,
          guest: guest,
          guestCampaign: guestCampaign,
        ),
      ),
    );
    await _store.saveCredentials(id, credentials);
    if (listChanged) await _store.saveList(_current.sources, _current.activeId);
  }

  SourcesState _replace(String id, Source Function(Source) change) => SourcesState([
    for (final s in _current.sources) s.id == id ? change(s) : s,
  ], _current.activeId);

  Future<void> _save(SourcesState next) async {
    state = AsyncData(next);
    await _store.saveList(next.sources, next.activeId);
  }
}

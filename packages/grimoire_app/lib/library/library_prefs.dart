import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../sources/client_providers.dart';
import '../sources/current_user.dart';

/// Where browsing preferences are kept between runs: on this computer, as the
/// web keeps them in the browser, by library and user.
abstract class LibraryPrefsStore {
  Future<Map<String, Object?>> read(String key);
  Future<void> write(String key, Map<String, Object?> prefs);
}

class DeviceLibraryPrefsStore implements LibraryPrefsStore {
  DeviceLibraryPrefsStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<Map<String, Object?>> read(String key) async {
    final raw = await _prefs.getString(key);
    if (raw == null) return const {};
    try {
      return (jsonDecode(raw) as Map).cast<String, Object?>();
    } on Object {
      return const {};
    }
  }

  @override
  Future<void> write(String key, Map<String, Object?> prefs) =>
      _prefs.setString(key, jsonEncode(prefs));
}

class MemoryLibraryPrefsStore implements LibraryPrefsStore {
  final saved = <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>> read(String key) async => saved[key] ?? const {};

  @override
  Future<void> write(String key, Map<String, Object?> prefs) async => saved[key] = {...prefs};
}

final libraryPrefsStoreProvider = Provider<LibraryPrefsStore>((ref) => DeviceLibraryPrefsStore());

/// How a list of cards is drawn.
enum ViewMode {
  card('Cards'),
  compact('Compact'),
  list('List');

  const ViewMode(this.label);
  final String label;

  static ViewMode parse(Object? v) =>
      ViewMode.values.where((m) => m.name == v).firstOrNull ?? ViewMode.card;
}

/// The open library's browsing preferences: view modes, whether containers
/// are grouped, which strips are folded. Read once, written as they change.
class LibraryPrefs extends Notifier<Map<String, Object?>> {
  String? _key;
  bool _loaded = false;

  @override
  Map<String, Object?> build() {
    _loaded = false;
    final source = ref.watch(activeSourceIdProvider);
    final user = ref.watch(currentUserProvider.select((u) => u.value?.id));
    if (source == null) return const {};
    final key = 'library-prefs:$source:${user ?? 'local'}';
    _key = key;
    unawaited(_load(key));
    return const {};
  }

  Future<void> _load(String key) async {
    final store = ref.read(libraryPrefsStoreProvider);
    final saved = await store.read(key);
    if (!ref.mounted || _key != key) return;
    // Changes made while it was being read win, and are saved with the rest.
    final changed = state.isNotEmpty;
    state = {...saved, ...state};
    _loaded = true;
    if (changed) unawaited(store.write(key, state));
  }

  void set(String name, Object? value) {
    state = {...state, name: value};
    final key = _key;
    // Not before what was saved is here: this would take its place.
    if (key != null && _loaded) {
      unawaited(ref.read(libraryPrefsStoreProvider).write(key, state));
    }
  }
}

final libraryPrefsProvider = NotifierProvider<LibraryPrefs, Map<String, Object?>>(LibraryPrefs.new);

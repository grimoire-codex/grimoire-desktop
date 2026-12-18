import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'source.dart';

/// The saved list of sources and which one is open.
class SavedSources {
  const SavedSources(this.sources, this.activeId);

  final List<Source> sources;
  final String? activeId;
}

/// Persists sources: the list in preferences, each one's credentials in the Keychain.
abstract interface class SourceStore {
  Future<SavedSources> load();

  Future<void> saveList(List<Source> sources, String? activeId);

  Future<void> saveCredentials(String sourceId, Credentials credentials);

  Future<void> deleteCredentials(String sourceId);
}

class DeviceSourceStore implements SourceStore {
  DeviceSourceStore({SharedPreferencesAsync? prefs, FlutterSecureStorage? secure})
    : _prefs = prefs ?? SharedPreferencesAsync(),
      _secure =
          secure ??
          const FlutterSecureStorage(
            // The login keychain, which needs no keychain-sharing entitlement;
            // the data-protection keychain fails in unsigned development builds.
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );

  static const _listKey = 'sources.v1';
  static const _activeKey = 'sources.active';

  final SharedPreferencesAsync _prefs;
  final FlutterSecureStorage _secure;

  static String _credentialsKey(String id) => 'source.$id.credentials';

  @override
  Future<SavedSources> load() async {
    final raw = await _prefs.getString(_listKey);
    final sources = <Source>[];
    if (raw != null) {
      final decoded = _tryDecode(raw);
      if (decoded is List) {
        for (final entry in decoded) {
          final bare = Source.fromJson(entry);
          if (bare == null) continue;
          sources.add(bare.copyWith(credentials: await _readCredentials(bare.id)));
        }
      }
    }
    final active = await _prefs.getString(_activeKey);
    return SavedSources(sources, sources.any((s) => s.id == active) ? active : null);
  }

  @override
  Future<void> saveList(List<Source> sources, String? activeId) async {
    await _prefs.setString(_listKey, jsonEncode([for (final s in sources) s.toJson()]));
    if (activeId == null) {
      await _prefs.remove(_activeKey);
    } else {
      await _prefs.setString(_activeKey, activeId);
    }
  }

  @override
  Future<void> saveCredentials(String sourceId, Credentials credentials) async {
    if (!credentials.isSignedIn && !credentials.canRefresh) {
      return deleteCredentials(sourceId);
    }
    await _secure.write(key: _credentialsKey(sourceId), value: jsonEncode(credentials.toJson()));
  }

  @override
  Future<void> deleteCredentials(String sourceId) => _secure.delete(key: _credentialsKey(sourceId));

  Future<Credentials> _readCredentials(String id) async {
    try {
      final raw = await _secure.read(key: _credentialsKey(id));
      final decoded = raw == null ? null : _tryDecode(raw);
      return decoded is Map<String, Object?> ? Credentials.fromJson(decoded) : Credentials.none;
    } catch (_) {
      // A Keychain the app can't read (moved machine, denied prompt) means signing in again.
      return Credentials.none;
    }
  }

  static Object? _tryDecode(String raw) {
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }
}

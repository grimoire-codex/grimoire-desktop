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

  /// Saves [source]'s credentials, for the server it is at.
  Future<void> saveCredentials(Source source);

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
            // A backup restored to another phone signs in again there.
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
          );

  static const _listKey = 'sources.v1';
  static const _activeKey = 'sources.active';
  static const _serverKey = 'server';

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
          sources.add(bare.copyWith(credentials: await _readCredentials(bare)));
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
  Future<void> saveCredentials(Source source) async {
    final Source(:id, :credentials, :baseUrl) = source;
    if (!credentials.isSignedIn && !credentials.canRefresh) return deleteCredentials(id);
    await _secure.write(
      key: _credentialsKey(id),
      value: jsonEncode({...credentials.toJson(), _serverKey: '$baseUrl'}),
    );
  }

  @override
  Future<void> deleteCredentials(String sourceId) => _secure.delete(key: _credentialsKey(sourceId));

  /// Deletes credentials left by libraries no longer on the list. An iPhone
  /// keeps them when the app is deleted, though the list goes with it.
  Future<void> forgetStrays() async {
    final kept = {for (final s in (await load()).sources) _credentialsKey(s.id)};
    for (final key in [...(await _secure.readAll()).keys]) {
      if (key.startsWith('source.') && key.endsWith('.credentials') && !kept.contains(key)) {
        await _secure.delete(key: key);
      }
    }
  }

  Future<Credentials> _readCredentials(Source source) async {
    try {
      final raw = await _secure.read(key: _credentialsKey(source.id));
      final decoded = raw == null ? null : _tryDecode(raw);
      if (decoded is! Map<String, Object?>) return Credentials.none;
      // Only ever for the server they came from. Earlier builds didn't note it.
      final server = decoded[_serverKey];
      if (server != null && server != '${source.baseUrl}') return Credentials.none;
      return Credentials.fromJson(decoded);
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

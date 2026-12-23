import 'dart:convert';

import 'package:http/http.dart' as http;

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(Object detail, [int status = 400]) => _json({'detail': detail}, status);

/// The admin's catalogue and add-ons on the server: lookup lists, sidecar
/// files, Grimoire Codex DB, community add-ons and content packs.
class FakeCatalogue {
  var _seq = 0;

  /// Each lookup list's values (LookupOut JSON; genres add parent_id, dice add group).
  final lists = <String, List<Map<String, Object?>>>{
    'genres': [
      {'id': 'fantasy', 'name': 'Fantasy', 'parent_id': null, 'is_default': true, 'sort_order': 1},
      {'id': 'horror', 'name': 'Horror', 'parent_id': null, 'is_default': true, 'sort_order': 2},
      {
        'id': 'dark',
        'name': 'Dark fantasy',
        'parent_id': 'fantasy',
        'is_default': false,
        'sort_order': 0,
      },
    ],
    'system-families': [
      {'id': 'pbta', 'name': 'Powered by the Apocalypse', 'is_default': true, 'sort_order': 0},
    ],
    'parent-systems': [],
    'licenses': [
      {'id': 'ogl', 'name': 'OGL 1.0a', 'is_default': true, 'sort_order': 0},
    ],
    'dice-materials': [
      {'id': 'd20', 'name': 'd20', 'group': 'Dice', 'is_default': true, 'sort_order': 0},
      {'id': 'tarot', 'name': 'Tarot', 'group': 'Cards', 'is_default': false, 'sort_order': 1},
    ],
  };

  /// How many systems and books use each value, by id.
  final usage = <String, int>{'horror': 4};

  Map<String, Object?> sidecars = {
    'formats': <String>[],
    'covers': false,
    'overwrite_foreign': false,
  };
  bool libraryReadOnly = false;

  bool codexEnabled = true;
  Map<String, Object?> codex = {
    'url': 'https://db.grimoirecodex.org',
    'send_hashes': false,
    'sync_collection': false,
    'locked': <String>[],
  };
  bool codexReachable = true;

  static const defaultIndex =
      'https://raw.githubusercontent.com/grimoire-codex/community-add-ons/main/index.json';
  List<String> indexUrls = [defaultIndex];
  bool allowScripts = false;
  final credentials = <String, Map<String, Object?>>{};

  /// Installed add-ons by id (InstalledAddon JSON, less what is worked out).
  final installed = <String, Map<String, Object?>>{};

  /// What the sources offer (AvailableAddon JSON).
  final available = <Map<String, Object?>>[];
  List<Map<String, Object?>> refreshErrors = [];

  /// Add-on ids whose install fails, with why.
  final installFails = <String, String>{};

  final packs = <Map<String, Object?>>[];

  /// A pack that appears when the packs are read again.
  Map<String, Object?>? packOnDisk;

  static Map<String, Object?> addon(
    String id,
    String name, {
    String kind = 'metadata',
    String version = '1.0.0',
    bool script = false,
    List<String>? env,
    List<Map<String, Object?>> changelog = const [],
    String index = defaultIndex,
    List<String>? sources,
  }) => {
    'id': id,
    'name': name,
    'kind': kind,
    'target': 'system',
    'version': version,
    'description': 'Fills in details from $name.',
    'homepage': '',
    'author': 'someone',
    'author_url': '',
    'requires_script': script,
    'script_env': env,
    'script_sha256': script ? 'abc123' : '',
    'installed': false,
    'update_available': false,
    'changelog': changelog,
    'source_url': 'https://github.com/x/$id',
    'index_url': index,
    'available_in': [
      for (final s in sources ?? [index]) {'index_url': s, 'version': version},
    ],
  };

  Map<String, Object?> _installedOut(Map<String, Object?> a) {
    final listed = available.where((x) => x['id'] == a['id']).firstOrNull;
    final script = a['requires_script'] == true;
    final runnable = !script || (allowScripts && a['script_approved'] == true);
    return {
      ...a,
      'attribution': '',
      'source': 'index',
      'available_version': listed?['version'] ?? a['version'],
      'update_available': listed != null && listed['version'] != a['version'],
      'runnable': runnable,
      'blocked_reason': runnable
          ? ''
          : !allowScripts
          ? 'Add-on scripts are turned off.'
          : 'The script hasn\'t been approved.',
      'available_in': listed?['available_in'] ?? const [],
    };
  }

  http.Response? handle(http.Request r) {
    final path = r.url.path;
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();

    // Lookup lists.
    final list = RegExp(
      r'^/api/(genres|system-families|parent-systems|licenses|dice-materials)(?:/([^/]+))?$',
    ).firstMatch(path);
    if (list != null) {
      final name = list.group(1)!;
      final values = lists[name]!;
      final key = switch (name) {
        'system-families' => 'families',
        'parent-systems' => 'parent_systems',
        'dice-materials' => 'dice_materials',
        _ => name,
      };
      switch (r.method) {
        case 'GET':
          return _json({key: values});
        case 'POST':
          final b = body();
          final value = '${b['name'] ?? ''}'.trim();
          if (value.isEmpty) return _refused('name must not be blank', 422);
          if (values.any((v) => '${v['name']}'.toLowerCase() == value.toLowerCase())) {
            return _refused('"$value" already exists.', 409);
          }
          final row = {
            'id': 'n${++_seq}',
            'name': value,
            'is_default': false,
            'sort_order': values.length,
            if (name == 'genres') 'parent_id': b['parent_id'],
            if (name == 'dice-materials') 'group': b['group'] ?? 'Custom',
          };
          values.add(row);
          return _json(row);
        case 'DELETE':
          final id = list.group(2)!;
          final row = values.where((v) => v['id'] == id).firstOrNull;
          if (row == null) return _refused('Not found', 404);
          final used = usage[id] ?? 0;
          if (used > 0 && r.url.queryParameters['force'] != 'true') {
            return _refused({
              'message': '"${row['name']}" is in use',
              'name': row['name'],
              'usage_count': used,
            }, 409);
          }
          // As on the server, a genre goes with every genre under it.
          void drop(String id) {
            values.removeWhere((v) => v['id'] == id);
            for (final kid in [...values.where((v) => v['parent_id'] == id)]) {
              drop('${kid['id']}');
            }
          }

          drop(id);
          return _json({'status': 'ok', 'removed_usage': used});
      }
    }

    switch ((r.method, path)) {
      case ('GET', '/api/maintenance/sidecars/settings'):
        return _json(sidecars);
      case ('PUT', '/api/maintenance/sidecars/settings'):
        sidecars = body();
        return _json(sidecars);
      case ('POST', '/api/maintenance/sidecars/export'):
        final formats = (sidecars['formats']! as List).length;
        if (formats == 0) return _refused('No sidecar format is turned on.');
        return _json({
          'written': libraryReadOnly ? 0 : 10 * formats,
          'skipped_foreign': libraryReadOnly ? 0 : 2,
          'skipped_missing': 0,
          'skipped_linked': 0,
          'failed': 0,
          'covers': sidecars['covers'] == true && !libraryReadOnly ? 10 : 0,
          'read_only': libraryReadOnly,
          'errors': <String>[],
        });
      case ('GET', '/api/codex/status'):
        return _json({'enabled': codexEnabled, 'url': codex['url']});
      case ('GET', '/api/codex/settings'):
        return _json(codex);
      case ('PUT', '/api/codex/settings'):
        for (final MapEntry(:key, :value) in body().entries) {
          if (value == null) continue;
          if ((codex['locked']! as List).contains(key)) {
            return _refused('$key is set by the environment');
          }
          if (key == 'url' && !'$value'.startsWith('https://')) {
            return _refused('The Grimoire Codex DB address must start with https://');
          }
          codex[key] = value;
        }
        return _json(codex);
      case ('POST', '/api/codex/test'):
        if (!codexReachable) return _refused('Could not reach Grimoire Codex DB.', 502);
        return _json({
          'ok': true,
          'url': codex['url'],
          'account': {'name': 'gm', 'role': 'editor'},
        });
      case ('POST', '/api/codex/collection/sync'):
        return _json({
          'sent': {'books': 12, 'systems': 3},
          'books': 12,
          'systems': 3,
          'unknown': {
            'books': ['gone'],
            'systems': <String>[],
          },
        });
      case ('GET', '/api/addons'):
        return _json({
          'installed': [for (final a in installed.values) _installedOut(a)],
          'available': available,
          'index_urls': indexUrls,
          'default_index_url': defaultIndex,
          'trusted_index_urls': [defaultIndex],
          'source_contents': <String, Object?>{},
          'source_credentials': credentials,
          'allow_scripts': allowScripts,
        });
      case ('POST', '/api/addons/refresh'):
        return _json({'status': 'ok', 'count': available.length, 'errors': refreshErrors});
      case ('POST', '/api/addons/update-all'):
        final updated = <Map<String, Object?>>[];
        final failed = <Map<String, Object?>>[];
        for (final a in installed.values) {
          final listed = available.where((x) => x['id'] == a['id']).firstOrNull;
          if (listed == null || listed['version'] == a['version']) continue;
          if (installFails[a['id']] case final why?) {
            failed.add({'id': a['id'], 'error': why});
            continue;
          }
          updated.add({'id': a['id'], 'from': a['version'], 'to': listed['version']});
          a['version'] = listed['version'];
        }
        return _json({'status': 'ok', 'updated': updated, 'failed': failed});
      case ('PATCH', '/api/addons/settings'):
        final b = body();
        if (b['index_urls'] case final List urls) {
          for (final u in urls) {
            if (!'$u'.startsWith('https://')) {
              return _refused('Add-on sources must be https:// addresses.');
            }
          }
          indexUrls = urls.cast<String>();
        }
        if (b['allow_scripts'] case final bool on) allowScripts = on;
        return _json({'index_urls': indexUrls, 'allow_scripts': allowScripts});
      case ('PUT', '/api/addons/sources/credential'):
        final b = body();
        credentials['${b['url']}'] = {
          'header': b['header'] ?? 'Authorization',
          'env_locked': false,
          'unreadable': false,
        };
        return _json({'source_credentials': credentials});
      case ('DELETE', '/api/addons/sources/credential'):
        credentials.remove(r.url.queryParameters['url']);
        return _json({'source_credentials': credentials});
      case ('GET', '/api/content/packs'):
        return _json({'packs': packs});
      case ('POST', '/api/content/packs/reload'):
        if (packOnDisk case final p?) packs.add(p);
        packOnDisk = null;
        return _json({'packs': packs});
    }

    final install = RegExp(r'^/api/addons/([^/]+)/install$').firstMatch(path);
    if (install != null) {
      final id = install.group(1)!;
      final b = body();
      final listed = available
          .where(
            (x) =>
                x['id'] == id &&
                (b['index_url'] == null ||
                    x['index_url'] == b['index_url'] ||
                    (x['available_in'] as List? ?? const []).any(
                      (a) => (a as Map)['index_url'] == b['index_url'],
                    )),
          )
          .firstOrNull;
      // Not one of these: the character importers' own fake answers it.
      if (listed == null) return null;
      if (installFails[id] case final why?) return _refused(why);
      installed[id] = {
        ...listed,
        'enabled': installed[id]?['enabled'] ?? true,
        'script_approved': b['approve_script'] == true,
      };
      return _json({'status': 'ok'});
    }
    final one = RegExp(r'^/api/addons/([^/]+)$').firstMatch(path);
    if (one != null) {
      final a = installed[one.group(1)];
      if (a == null) return null;
      if (r.method == 'PATCH') {
        a['enabled'] = body()['enabled'] ?? a['enabled'];
      } else {
        installed.remove(one.group(1));
      }
      return _json({'status': 'ok'});
    }
    final pack = RegExp(r'^/api/rulesets/packs/([^/]+)$').firstMatch(path);
    if (pack != null && r.method == 'DELETE') {
      packs.removeWhere((p) => p['pack_id'] == pack.group(1));
      return _json({'status': 'deleted'});
    }
    return null;
  }
}

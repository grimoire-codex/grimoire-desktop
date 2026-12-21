import 'dart:convert';

import 'package:http/http.dart' as http;

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(String detail, [int status = 400]) => _json({'detail': detail}, status);

/// The admin's library tools on the server: the scan, the missing-file
/// cleanup, folder naming patterns and variant rules.
class FakeLibraryTools {
  /// The scan status as `/api/scan-status` gives it.
  Map<String, Object?> scan = {'running': false, 'phase': null};

  /// Rescans asked for, by their metadata mode.
  final rescans = <String>[];

  /// Whether the running scan's process has died, so a stop clears it.
  bool staleScan = false;

  /// Records whose files are gone, and every record, by collection.
  Map<String, int> missing = {'books': 0, 'maps': 0, 'tokens': 0, 'audio': 0, 'models': 0};
  Map<String, int> total = {'books': 10, 'maps': 4, 'tokens': 2, 'audio': 3, 'models': 0};
  bool libraryUnavailable = false;

  /// Naming patterns by folder.
  final patterns = <String, String>{};

  /// The folders that exist, for a pattern to go on.
  Set<String> folders = {'books', 'books/Mothership', 'books/Alien RPG'};

  /// The books each folder's preview lists (PreviewRow JSON, less what the
  /// pattern decides).
  final books = <String, List<Map<String, Object?>>>{};

  /// The patterns previewed, in order.
  final previewed = <String?>[];
  bool writable = true;

  List<Map<String, Object?>> variants = [];

  static const fields = ['system', 'publisher', 'title', 'version', 'year', '*'];

  http.Response? handle(http.Request r) {
    final path = r.url.path;
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();
    switch ((r.method, path)) {
      case ('GET', '/api/scan-status'):
        return _json(scan);
      case ('POST', '/api/rescan'):
        if (scan['running'] == true) return _json({'status': 'already_running'});
        rescans.add('${body()['metadata_mode']}');
        scan = {
          'running': true,
          'phase': 'scanning',
          'total_books': 10,
          'scanned_books': 0,
          'total_maps': 4,
          'scanned_maps': 0,
        };
        return _json({'status': 'scan_started'});
      case ('POST', '/api/cancel-scan'):
        if (scan['running'] != true) return _json({'status': 'not_running'});
        if (staleScan) {
          scan = {'running': false, 'phase': null};
          return _json({'status': 'cleared_stale'});
        }
        return _json({'status': 'stop_requested'});
      case ('GET', '/api/maintenance/cleanup-missing/preview'):
        return _json({
          'missing': missing,
          'total': total,
          'library_unavailable': libraryUnavailable,
        });
      case ('POST', '/api/maintenance/cleanup-missing'):
        if (libraryUnavailable) {
          return _refused('The library folder is missing or empty.', 409);
        }
        if (scan['running'] == true) return _refused('A library scan is running.', 409);
        final removed = {...missing, 'systems': 0};
        missing = {for (final k in missing.keys) k: 0};
        return _json({'removed': removed});
      case ('GET', '/api/naming/folders'):
        return _json({
          'rules': [
            for (final p in patterns.keys.toList()..sort())
              {
                'path': p,
                'pattern': patterns[p],
                'exists': folders.contains(p),
                'renderable': !patterns[p]!.contains('{*}'),
                'error': patterns[p]!.contains('{bad}') ? 'unknown field {bad}' : null,
              },
          ],
          'fields': fields,
          'read_fields': ['title', 'publisher', 'version', 'year'],
        });
      case ('PUT', '/api/naming/folders'):
        final b = body();
        final folder = '${b['path']}';
        final pattern = '${b['pattern']}'.trim();
        if (!(folder == 'books' || folder.startsWith('books/'))) {
          return _refused("Naming patterns apply to folders under 'books/'.");
        }
        if (!folders.contains(folder)) return _refused('That folder does not exist.', 404);
        if (!pattern.contains('{title}')) return _refused('A pattern needs {title}.');
        patterns[folder] = pattern;
        return _json({
          'path': folder,
          'pattern': pattern,
          'exists': true,
          'renderable': !pattern.contains('{*}'),
        });
      case ('DELETE', '/api/naming/folders'):
        if (patterns.remove(r.url.queryParameters['path']) == null) {
          return _refused('That folder has no naming pattern.', 404);
        }
        return _json({'status': 'ok'});
      case ('POST', '/api/naming/preview'):
        final b = body();
        final folder = '${b['path']}';
        final pattern = (b['pattern'] as String?) ?? patterns[folder];
        previewed.add(b['pattern'] as String?);
        if (pattern == null) return _refused('That folder has no naming pattern.', 404);
        if (pattern.contains('{bad}')) return _refused('Unknown field {bad} in the pattern.');
        final rows = books[folder] ?? const [];
        return _json({
          'path': folder,
          'pattern': pattern,
          'renderable': !pattern.contains('{*}'),
          'writable': writable,
          'total': rows.length,
          'truncated': false,
          'rows': [
            for (final row in rows)
              {
                ...row,
                if (pattern.contains('{*}') && row['rename_status'] == 'ok')
                  'rename_status': 'unavailable',
              },
          ],
        });
      case ('POST', '/api/naming/apply-titles'):
        final ids = (body()['ids'] as List).cast<String>();
        final folder = '${body()['path']}';
        for (final row in books[folder] ?? const <Map<String, Object?>>[]) {
          if (ids.contains(row['id'])) {
            row['title'] = (row['read'] as Map?)?['title'];
            row['title_status'] = 'same';
          }
        }
        return _json({'updated': ids, 'skipped': <Object?>[]});
      case ('POST', '/api/naming/rename'):
        final ids = (body()['ids'] as List).cast<String>();
        final folder = '${body()['path']}';
        final renamed = <Object?>[];
        for (final row in books[folder] ?? const <Map<String, Object?>>[]) {
          if (ids.contains(row['id'])) {
            renamed.add({'id': row['id'], 'from': row['filename'], 'to': row['proposed']});
            row['filename'] = row['proposed'];
            row['rename_status'] = 'same';
          }
        }
        return _json({
          'renamed': renamed,
          'skipped': [
            if (ids.contains('locked')) {'id': 'locked', 'reason': 'in use'},
          ],
        });
      case ('GET', '/api/naming/variant-rules'):
        return _json({'rules': variants});
      case ('PUT', '/api/naming/variant-rules'):
        final rules = (body()['rules'] as List).cast<Map<String, Object?>>();
        for (final rule in rules) {
          if ('${rule['value']}'.trim().isEmpty) return _refused('A rule needs text to match.');
          if (rule['collection'] == 'token' && rule['kind'] == 'gridless') {
            return _refused("'gridless' is not a kind of token.");
          }
        }
        variants = rules;
        return _json({'rules': variants});
    }
    return null;
  }
}

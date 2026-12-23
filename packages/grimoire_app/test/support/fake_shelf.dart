import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;

/// A system's shelf as the server keeps it, worked out from the test books:
/// each book's `category` (default `core`), its `folder` below the category
/// (default none), and `game_system_id` (none: on every system's shelf).
class FakeShelf {
  /// Folder tags by path inside the system's folder.
  final folderTags = <String, List<String>>{};

  /// Archives asked for, as their query.
  final archives = <Map<String, String>>[];

  /// Favorites (`book:<id>`), shared with the browse fake.
  Set<String> favorites = {};

  /// Who is asking, from the server fake.
  Map<String, Object?> me = const {};

  /// Re-reads asked for: `reindex <id> <dpi>` or `rescan <id>`.
  final bookJobs = <String>[];

  /// Book files downloaded, by id.
  final downloads = <String>[];

  /// Metadata saves, as `PATCH <path>` and the body sent.
  final edits = <(String, Map<String, Object?>)>[];

  /// Cover changes: `upload book <id>`, `remove system <id>`...
  final covers = <String>[];

  /// Systems a campaign uses, which the server refuses to delete.
  final usedSystems = <String>{};

  /// Version changes asked for: `describe <id> <kind> <label>`, `promote <new> <old>`...
  final versionJobs = <String>[];

  /// The other shelves each book is on: system id to category there.
  final bookLinks = <String, Map<String, String?>>{};

  /// Bulk saves: the path and the body.
  final bulk = <(String, Map<String, Object?>)>[];

  /// Items a bulk save refuses, with why.
  final bulkRefuse = <String, String>{};

  http.Response? handle(
    http.Request r,
    List<Map<String, Object?>> systems,
    List<Map<String, Object?>> books,
  ) {
    final path = r.url.path;
    final q = r.url.queryParameters;
    if (path == '/api/downloads/archive') {
      archives.add(q);
      return http.Response.bytes(
        utf8.encode('zip'),
        200,
        headers: {'content-type': 'application/zip'},
      );
    }
    final many = RegExp(r'^/api/(books|systems)/bulk(/tags)?$').firstMatch(path);
    if (many != null && r.method == 'POST') {
      final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
      bulk.add((path, b));
      final list = many.group(1) == 'books' ? books : systems;
      final updated = <String>[];
      final errors = <Map<String, Object?>>[];
      if (many.group(2) != null) {
        for (final id in (b['ids']! as List).cast<String>()) {
          final item = list.where((x) => x['id'] == id).firstOrNull;
          if (item == null) continue;
          item['tags'] = {...(item['tags'] as List? ?? const []), ...(b['tags']! as List)}.toList();
          updated.add(id);
        }
        return _json({'updated': updated, 'errors': errors, 'tags': {}});
      }
      for (final raw in (b['items']! as List).cast<Map>()) {
        final change = raw.cast<String, Object?>();
        final id = '${change['id']}';
        if (bulkRefuse[id] case final why?) {
          errors.add({'id': id, 'detail': why});
          continue;
        }
        list.where((x) => x['id'] == id).firstOrNull?.addAll({...change}..remove('id'));
        updated.add(id);
      }
      return _json({
        'updated': updated,
        'errors': errors,
        if (many.group(1) == 'books') 'moved': [],
      });
    }
    final dup = RegExp(r'^/api/duplicates/(describe|promote|unlink|items/book/(.+))$')
        .firstMatch(path);
    if (dup != null) {
      final b = r.body.isEmpty
          ? <String, Object?>{}
          : (jsonDecode(r.body) as Map).cast<String, Object?>();
      if (me['role'] != 'admin') return _json({'detail': 'Admin access required'}, 403);
      List<Map<String, Object?>> variantsOf(Map<String, Object?> book) => [
        for (final v in (book['variants'] as List?) ?? const []) (v as Map).cast<String, Object?>(),
      ];
      switch (dup.group(1)) {
        case 'describe':
          versionJobs.add('describe ${b['id']} ${b['kind']} ${b['label']}');
          for (final book in books) {
            final vs = variantsOf(book);
            for (final v in vs) {
              if (v['id'] == b['id']) {
                v
                  ..['kind'] = b['kind']
                  ..['label'] = b['label'];
              }
            }
            book['variants'] = vs;
          }
        case 'promote':
          versionJobs.add('promote ${b['new_parent_id']} ${b['old_parent_id']} ${b['kind']}');
        case 'unlink':
          versionJobs.add('unlink ${(b['ids']! as List).join(',')}');
          for (final book in books) {
            book['variants'] = [
              for (final v in variantsOf(book))
                if (!(b['ids']! as List).contains(v['id'])) v,
            ];
            book['variant_count'] = (book['variants']! as List).length;
          }
        default:
          final id = Uri.decodeComponent(dup.group(2)!);
          versionJobs.add('delete $id ${b['delete_file'] == true ? 'with file' : 'entry only'}');
          for (final book in books) {
            book['variants'] = [
              for (final v in variantsOf(book))
                if (v['id'] != id) v,
            ];
            book['variant_count'] = (book['variants']! as List).length;
          }
      }
      return _json({'status': 'ok'});
    }
    final links = RegExp(r'^/api/books/([^/]+)/systems(?:/([^/]+))?$').firstMatch(path);
    if (links != null) {
      final bookId = Uri.decodeComponent(links.group(1)!);
      final on = bookLinks.putIfAbsent(bookId, () => {});
      if (r.method != 'GET' && me['role'] == 'player') {
        return _json({'detail': 'GM or admin access required'}, 403);
      }
      final b = r.body.isEmpty
          ? <String, Object?>{}
          : (jsonDecode(r.body) as Map).cast<String, Object?>();
      final target = links.group(2) == null ? null : Uri.decodeComponent(links.group(2)!);
      switch (r.method) {
        case 'POST':
          on['${b['system_id']}'] = b['category'] as String?;
        case 'PATCH':
          on[target!] = b['category'] as String?;
        case 'DELETE':
          on.remove(target);
      }
      return _json([
        for (final e in on.entries)
          {
            'id': e.key,
            'name': systems.where((x) => x['id'] == e.key).firstOrNull?['name'] ?? e.key,
            'category': e.value,
            'game_type': 'ttrpg',
            'is_one_page': false,
          },
      ]);
    }
    final edit = RegExp(r'^/api/(books|systems)/([^/]+)(/cover)?$').firstMatch(path);
    if (edit != null && r.method != 'GET') {
      final kind = edit.group(1)!;
      final id = Uri.decodeComponent(edit.group(2)!);
      final list = kind == 'books' ? books : systems;
      final item = list.where((x) => x['id'] == id).firstOrNull;
      if (item == null) return _json({'detail': 'Not found'}, 404);
      if (edit.group(3) != null) {
        covers.add(
          '${r.method == 'DELETE' ? 'remove' : 'upload'} ${kind == 'books' ? 'book' : 'system'} $id',
        );
        if (kind == 'books') item['has_custom_cover'] = r.method != 'DELETE';
        if (kind == 'systems') item['has_cover'] = r.method != 'DELETE';
        return _json({'status': 'ok'});
      }
      if (r.method == 'DELETE' && kind == 'systems') {
        final holds =
            books.any((b) => b['game_system_id'] == id) || systems.any((x) => x['parent_id'] == id);
        if (holds) return _json({'detail': 'This system still holds books.'}, 409);
        if (usedSystems.contains(id)) {
          return _json({'detail': 'A campaign uses this system.'}, 409);
        }
        list.remove(item);
        return http.Response('', 204);
      }
      if (r.method == 'PATCH') {
        final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
        edits.add(('PATCH /api/$kind/$id', b));
        if (b.containsKey('access_level') && me['role'] != 'admin') {
          return _json({'detail': 'Only an admin can change who sees it.'}, 403);
        }
        item.addAll({
          ...b,
          if (b['access_level'] == 'inherit') 'access_level': null,
          if (kind == 'systems' && b.containsKey('name')) 'name_is_custom': true,
        });
        return _json(item);
      }
    }
    final job = RegExp(r'^/api/books/([^/]+)/(file|reindex|rescan)$').firstMatch(path);
    if (job != null) {
      final id = Uri.decodeComponent(job.group(1)!);
      // A book's versions are books too.
      final known = {
        for (final b in books) ...[
          b['id'],
          for (final v in (b['variants'] as List?) ?? const []) (v as Map)['id'],
        ],
      };
      if (!known.contains(id)) return _json({'detail': 'Not found'}, 404);
      switch ((r.method, job.group(2))) {
        case ('GET', 'file'):
          downloads.add(id);
          return http.Response.bytes(
            utf8.encode('%PDF'),
            200,
            headers: {'content-type': 'application/pdf'},
          );
        case ('POST', 'reindex'):
          bookJobs.add('reindex $id ${q['ocr_dpi'] ?? 'default'}');
          return _json({'status': 'queued', 'ocr_dpi': q['ocr_dpi']});
        case ('POST', 'rescan'):
          bookJobs.add('rescan $id');
          return _json({'status': 'queued'});
      }
    }
    final m = RegExp(r'^/api/systems/([^/]+)/(books|book-groups|book-facets|book-folders)$')
        .firstMatch(path);
    if (m == null) return null;
    final id = Uri.decodeComponent(m.group(1)!);
    final system = systems.where((s) => s['id'] == id).firstOrNull;
    if (system == null) return _json({'detail': 'Not found'}, 404);
    final shelf = [
      for (final b in books)
        if (b['game_system_id'] == null || b['game_system_id'] == id) b,
    ];
    switch ((r.method, m.group(2))) {
      case ('GET', 'book-facets'):
        return _json({
          'categories': {for (final b in shelf) _cat(b)}.toList(),
          'genres': {for (final b in shelf) ...(b['genres'] as List? ?? const [])}.toList(),
          'product_code_prefixes': {
            for (final b in shelf)
              if ('${b['product_code'] ?? ''}'.length >= 3) '${b['product_code']}'.substring(0, 3),
          }.toList(),
          'tags': {for (final b in shelf) ...(b['tags'] as List? ?? const [])}.toList(),
        });
      case ('GET', 'book-folders'):
        return _json({
          'folders': [
            for (final e in folderTags.entries) {'path': e.key, 'tags': e.value},
          ],
        });
      case ('PATCH', 'book-folders'):
        final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
        // As the server checks it: `{system_id}/{category}/{subfolder...}`.
        final at = '${b['path']}';
        if (!at.startsWith('$id/') || at.split('/').length < 3) {
          return _json({'detail': "path must be '{system_id}/{category}/{subfolder...}'"}, 400);
        }
        folderTags[at] = [for (final t in b['tags']! as List) '$t'];
        return _json({'path': b['path'], 'tags': b['tags']});
      case ('GET', 'book-groups'):
        final matched = _filter(shelf, q);
        final counts = <(String, String), int>{};
        for (final b in matched) {
          final key = (_cat(b), _folder(b));
          counts[key] = (counts[key] ?? 0) + 1;
        }
        return _json({
          'total': matched.length,
          'groups': [
            for (final e in counts.entries)
              {
                'category': e.key.$1,
                'path': e.key.$2,
                'count': e.value,
                'dir': [
                  'books',
                  system['name'],
                  _catDir(e.key.$1),
                  if (e.key.$2.isNotEmpty) e.key.$2,
                ].join('/'),
              },
          ],
        });
      case ('GET', 'books'):
        var matched = _sort(_filter(shelf, q), q['sort'] ?? 'title', q['order'] ?? 'asc');
        if (q.containsKey('category')) {
          matched = [
            for (final b in matched)
              if (_cat(b) == q['category'] && (q['folder'] == null || _folder(b) == q['folder'])) b,
          ];
        }
        final offset = int.parse(q['offset'] ?? '0');
        final limit = int.parse(q['limit'] ?? '100');
        return _json({
          'total': matched.length,
          'books': [for (final b in matched.skip(offset).take(limit)) _out(b, system)],
        });
    }
    return null;
  }

  static String _cat(Map<String, Object?> b) => '${b['category'] ?? 'core'}';
  static String _folder(Map<String, Object?> b) => '${b['folder'] ?? ''}';
  static String _catDir(String cat) => switch (cat) {
    'core' => 'Core Rulebooks',
    'adventure' => 'Adventures',
    _ => cat[0].toUpperCase() + cat.substring(1),
  };

  Map<String, Object?> _out(Map<String, Object?> b, Map<String, Object?> system) => {
    'filename': '${b['title']}.pdf',
    'relative_path': [
      'books',
      system['name'],
      _catDir(_cat(b)),
      if (_folder(b).isNotEmpty) _folder(b),
      '${b['title']}.pdf',
    ].join('/'),
    ...b,
  };

  List<Map<String, Object?>> _filter(List<Map<String, Object?>> books, Map<String, String> q) {
    final search = (q['q'] ?? '').toLowerCase();
    final tags = q['tags'] == null ? null : jsonDecode(q['tags']!);
    return [
      for (final b in books)
        if ((search.isEmpty || '${b['title']}'.toLowerCase().contains(search)) &&
            (q['genre'] == null || (b['genres'] as List? ?? const []).contains(q['genre'])) &&
            (q['product_code'] == null ||
                '${b['product_code'] ?? ''}'.startsWith(q['product_code']!)) &&
            (q['explicit'] == null || '${b['is_explicit'] == true}' == q['explicit']) &&
            (q['favorites'] != 'true' || favorites.contains('book:${b['id']}')) &&
            (q['added_since'] == null ||
                '${b['added_at'] ?? ''}'.compareTo(q['added_since']!.substring(0, 19)) >= 0) &&
            matchesTagQuery(tags, [for (final t in b['tags'] as List? ?? const []) '$t']))
          b,
    ];
  }

  List<Map<String, Object?>> _sort(List<Map<String, Object?>> books, String sort, String order) {
    final dir = order == 'desc' ? -1 : 1;
    final field = switch (sort) {
      'size' => 'file_size',
      _ => sort,
    };
    return [...books]..sort((a, b) {
      final va = a[field];
      final vb = b[field];
      if (field != 'title' && (va == null) != (vb == null)) return va == null ? 1 : -1;
      final c = va is num && vb is num ? va.compareTo(vb) : '${va ?? ''}'.compareTo('${vb ?? ''}');
      return c != 0 ? dir * c : '${a['title']}'.compareTo('${b['title']}');
    });
  }

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

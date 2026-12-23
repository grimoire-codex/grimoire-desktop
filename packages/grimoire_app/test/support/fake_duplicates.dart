import 'dart:convert';

import 'package:http/http.dart' as http;

/// Duplicate detection as the server keeps it: a scan's status, the groups it
/// found, each copy as the comparison describes it, and the dismissals. Every
/// write is kept in [calls] as `METHOD path body`.
class FakeDuplicates {
  /// What `scan-status` answers.
  Map<String, Object?> status = {'running': false};

  /// The groups (DuplicateGroupOut JSON).
  final groups = <Map<String, Object?>>[];

  /// Each copy (CompareItem JSON) by id.
  final items = <String, Map<String, Object?>>{};

  /// Fields a comparison may offer to copy.
  List<String> mergeable = ['publisher', 'year'];

  /// Dismissed sets (DismissalOut JSON).
  final dismissals = <Map<String, Object?>>[];

  /// Merges a batch refuses, by keeper, with the reason.
  final batchRefuse = <String, String>{};

  /// Copies a link refuses, with the reason.
  final linkRefuse = <String, String>{};

  /// Requests refused with a server error, by `METHOD path` prefix.
  final refuse = <String>{};

  final calls = <String>[];
  int statusPolls = 0;
  var _seq = 0;

  /// Adds a copy and returns its id.
  String copy(
    String id, {
    String? title,
    int size = 1000,
    int? pages,
    bool missing = false,
    String? hash,
    String publisher = '',
    int? year,
    Map<String, int> refs = const {},
    Map<String, Object?> extra = const {},
  }) {
    items[id] = {
      'id': id,
      'title': title ?? id,
      'filename': '$id.pdf',
      'relative_path': 'books/Test/$id.pdf',
      'file_size': size,
      'page_count': pages,
      'is_missing': missing,
      'content_hash': hash,
      'publisher': publisher,
      'year': year,
      'reference_counts': refs,
      ...extra,
    };
    return id;
  }

  /// Adds a group of copies [ids] (already added with [copy]).
  void group(
    String id,
    List<String> ids, {
    String type = 'book',
    String reason = 'Similar titles',
    List<String> reasons = const ['title'],
    double confidence = 0.8,
    String? suggested,
  }) => groups.add({
    'id': id,
    'resource_type': type,
    'confidence': confidence,
    'reason_text': reason,
    'reasons': reasons,
    'suggested_parent_id': suggested,
    'members': [for (final i in ids) items[i]],
  });

  Map<String, Object?> _mergeItem(String id) => {...items[id]!};

  Map<String, Object?> _result(String keep, List<String> merge, bool deleteFiles, bool dry) => {
    'dry_run': dry,
    'resource_type': 'book',
    'keep_id': keep,
    'merge_ids': merge,
    'suggested_keep_id': keep,
    'items': [
      for (final id in [keep, ...merge]) _mergeItem(id),
    ],
    'fields': [
      for (final id in merge)
        if ('${items[keep]?['publisher'] ?? ''}'.isEmpty &&
            '${items[id]?['publisher'] ?? ''}'.isNotEmpty)
          {'field': 'publisher', 'from_id': id, 'value': items[id]!['publisher']},
    ],
    'references': {
      'bookmarks': {
        'moved': merge.fold<int>(
          0,
          (n, id) => n + ((items[id]?['reference_counts'] as Map?)?['bookmarks'] as int? ?? 0),
        ),
      },
    },
    'files': [
      for (final id in merge)
        {'id': id, 'path': items[id]!['relative_path'], 'delete': deleteFiles},
    ],
  };

  void _drop(Iterable<String> gone) {
    final set = gone.toSet();
    groups.removeWhere((g) => (g['members']! as List).any((m) => set.contains((m as Map)['id'])));
    for (final id in set) {
      items.remove(id);
    }
  }

  http.Response? handle(http.Request r) {
    final path = r.url.path;
    if (!path.startsWith('/api/duplicates/')) return null;
    final name = path.substring('/api/duplicates/'.length);
    if (const {'describe', 'promote', 'unlink'}.contains(name) || name.startsWith('items/')) {
      return null; // A book's versions: the shelf fake keeps those.
    }
    if (r.method != 'GET') calls.add('${r.method} $path ${r.body}'.trim());
    if (refuse.any((p) => '${r.method} $path'.startsWith(p))) {
      return _json({'detail': 'Not now'}, 500);
    }
    Map<String, Object?> body() => (jsonDecode(r.body) as Map).cast<String, Object?>();
    switch ((r.method, name)) {
      case ('GET', 'scan-status'):
        statusPolls++;
        return _json(status);
      case ('POST', 'scan'):
        status = {'running': true, 'phase': 'hashing', 'scanned': 0, 'total': 4};
        return _json({'status': 'started'});
      case ('POST', 'cancel-scan'):
        status = {'running': false};
        return _json({'status': 'not_running'});
      case ('GET', 'groups'):
        return _json({'groups': groups, 'total': groups.length});
      case ('GET', 'compare'):
        final ids = r.url.queryParametersAll['ids'] ?? const [];
        final list = [for (final id in ids) items[id]];
        if (list.any((i) => i == null)) return _json({'detail': 'Not found'}, 404);
        String val(Map<String, Object?> i, String f) => '${i[f] ?? ''}';
        return _json({
          'resource_type': r.url.queryParameters['resource_type'],
          'items': list,
          'suggested_parent_id': ids.first,
          'page_count_min': list.fold<int>(
            1 << 30,
            (n, i) => (i!['page_count'] as int? ?? 0) < n ? (i['page_count'] as int? ?? 0) : n,
          ),
          'mergeable_fields': mergeable,
          'differences': [
            for (final f in ['title', 'publisher', 'year'])
              {
                'field': f,
                'same': list.map((i) => val(i!, f)).toSet().length == 1,
                'values': [for (final i in list) i![f]?.toString()],
              },
          ],
        });
      case ('POST', 'merge'):
        final b = body();
        final ids = [...(b['merge_ids']! as List).cast<String>()];
        final keep = (b['keep_id'] as String?) ?? ids.removeAt(0);
        final dry = b['dry_run'] == true;
        final result = _result(keep, ids, b['delete_files'] == true, dry);
        if (!dry) _drop(ids);
        return _json(result);
      case ('POST', 'merge-batch'):
        final b = body();
        final dry = b['dry_run'] == true;
        var merged = 0, failed = 0;
        final results = <Map<String, Object?>>[];
        for (final m in (b['merges']! as List).cast<Map>()) {
          final keep = m['keep_id'] as String;
          final ids = (m['merge_ids'] as List).cast<String>();
          final refused = batchRefuse[keep];
          if (refused != null) {
            failed++;
            results.add({'ok': false, 'keep_id': keep, 'detail': refused});
            continue;
          }
          merged++;
          results.add({
            'ok': true,
            'keep_id': keep,
            'result': _result(keep, ids, b['delete_files'] == true, dry),
          });
          if (!dry) _drop(ids);
        }
        return _json({'merged': merged, 'failed': failed, 'results': results});
      case ('POST', 'link'):
        final b = body();
        final children = (b['children']! as List).cast<Map>();
        final linked = <String>[];
        final errors = <Map<String, Object?>>[];
        for (final c in children) {
          final id = c['id'] as String;
          final why = linkRefuse[id];
          if (why != null) {
            errors.add({'id': id, 'detail': why});
          } else {
            linked.add(id);
          }
        }
        _drop(linked);
        return _json({'parent_id': b['parent_id'], 'linked': linked, 'errors': errors});
      case ('POST', 'merge-metadata'):
        final b = body();
        final source = items[b['source_id']]!, target = items[b['target_id']]!;
        for (final f in (b['fields']! as List).cast<String>()) {
          target[f] = source[f];
        }
        return _json({'updated': b['fields'], 'skipped': []});
      case ('POST', 'dismiss'):
        final b = body();
        final ids = (b['member_ids']! as List).cast<String>();
        final d = {
          'id': 'd${++_seq}',
          'resource_type': b['resource_type'],
          'member_ids': ids,
          'member_names': [for (final id in ids) items[id]?['title'] ?? ''],
          'note': b['note'] ?? '',
        };
        dismissals.add(d);
        groups.removeWhere(
          (g) => (g['members']! as List).every((m) => ids.contains((m as Map)['id'])),
        );
        return _json(d);
      case ('GET', 'dismissals'):
        return _json({'dismissals': dismissals});
    }
    final undo = RegExp(r'^dismissals/(.+)$').firstMatch(name);
    if (undo != null && r.method == 'DELETE') {
      dismissals.removeWhere((d) => d['id'] == undo.group(1));
      return _json({'status': 'ok'});
    }
    return _json({'detail': 'Not found'}, 404);
  }
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

import 'dart:convert';

import 'package:http/http.dart' as http;

/// A library collection on the fake server, maps by default: the gallery's
/// list, folder groups and folder tags, an item's details and edits, and its
/// files, following the real server's rules where the app depends on them.
/// Tokens add explicit tokens, hidden from who doesn't see them, and frames.
class FakeMaps {
  FakeMaps(this.png, {this.collection = 'maps', this.type = 'map'});

  /// `maps` or `tokens`, and one of them: `map`, `token`.
  final String collection;
  final String type;

  /// Whether the signed-in user is kept from explicit tokens.
  bool hideExplicit = false;

  /// Folders holding token-editor frames.
  final frameFolders = <String>{};

  /// The picture every map draws as; a screenshot can swap in a real one.
  List<int> png;

  /// Maps by id, each a MapDetailResponse-shaped map plus `added_at`.
  final maps = <String, Map<String, Object?>>{};

  /// Folder tags by folder path.
  final folderTags = <String, List<String>>{};

  /// List and groups requests, as `path?query`.
  final requests = <String>[];

  /// Archives asked for: (type, folder, format).
  final archives = <(String, String, String)>[];

  /// Maps whose picture fails to load.
  final broken = <String>{};

  var _seq = 0;

  /// Adds a map at [path] under the collection (`Tom Cartos/Caverns/cave.png`).
  Map<String, Object?> add(
    String path, {
    String? id,
    List<String> tags = const [],
    int size = 1000,
    bool thumbnail = true,
    bool missing = false,
    String addedAt = '2026-01-01T00:00:00Z',
    String mediaKind = 'image',
    int? pages,
    int? width = 1400,
    int? height = 1000,
    Map<String, Object?>? grid,
    String? sourceSystemId,
    List<Map<String, Object?>> variants = const [],
    bool explicit = false,
    bool video = false,
    Map<String, Object?> extra = const {},
  }) {
    final cut = path.lastIndexOf('/');
    final filename = path.substring(cut + 1);
    final m = <String, Object?>{
      'id': id ?? '$type${++_seq}',
      'filename': filename,
      'relative_path': '$collection/$path',
      'folder_path': cut == -1 ? '' : path.substring(0, cut),
      'folder_tags': <String>[],
      'source_system_id': sourceSystemId,
      'tags': [...tags],
      'map_type': 'battle',
      'file_size': size,
      'has_thumbnail': thumbnail,
      'is_missing': missing,
      'is_archive': RegExp(r'\.(zip|rar|7z)$').hasMatch(filename),
      'is_pdf': filename.endsWith('.pdf'),
      'page_count': pages,
      'pixel_width': width,
      'pixel_height': height,
      'dpi': 140,
      'grid': grid,
      'grid_width': null,
      'grid_height': null,
      'grid_px': null,
      'media_kind': mediaKind,
      'added_at': addedAt,
      'variants': variants,
      'variant_count': variants.isEmpty ? 0 : variants.length - 1,
      'is_explicit': explicit,
      'is_video': video,
      ...extra,
    };
    maps[m['id']! as String] = m;
    return m;
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  static String _folder(Map<String, Object?> m) => m['folder_path']! as String;

  List<String> _inherited(String folder) {
    final out = <String>[];
    final parts = folder.isEmpty ? <String>[] : folder.split('/');
    for (var i = parts.length; i > 0; i--) {
      out.addAll(folderTags[parts.take(i).join('/')] ?? const []);
    }
    return out;
  }

  /// The maps matching a list or groups request's filters.
  List<Map<String, Object?>> _matching(Map<String, String> q) {
    final text = (q['q'] ?? '').toLowerCase();
    final tags = q['tags'] == null
        ? const <String>[]
        : [for (final t in jsonDecode(q['tags']!) as List) '$t'.toLowerCase()];
    final since = q['added_since'] == null ? null : DateTime.parse(q['added_since']!);
    return [
      for (final m in maps.values)
        if (!(hideExplicit && m['is_explicit'] == true) &&
            (text.isEmpty || '${m['relative_path']}'.toLowerCase().contains(text)) &&
            tags.every(
              (t) => [
                ...(m['tags']! as List).cast<String>(),
                ..._inherited(_folder(m)),
              ].any((x) => x.toLowerCase() == t),
            ) &&
            (since == null || !DateTime.parse('${m['added_at']}').isBefore(since)))
          m,
    ];
  }

  Map<String, Object?> _row(Map<String, Object?> m) => {
    for (final k in [
      'id',
      'filename',
      'relative_path',
      'tags',
      'map_type',
      'file_size',
      'has_thumbnail',
      'is_missing',
      'is_archive',
      'variant_count',
      'added_at',
      'is_explicit',
      'is_video',
      ...audioFields,
    ])
      k: m[k],
  };

  /// What an audio list row also carries.
  static const audioFields = [
    'title',
    'artist',
    'album',
    'duration',
    'track_number',
    'disc_number',
    'has_artwork',
    'has_cover',
  ];

  /// Chapters by track id.
  final chapters = <String, List<Map<String, Object?>>>{};

  /// Answers `/api/maps…`, `/api/map-folders` and map archives; null for
  /// anything else, or a map it doesn't hold.
  http.Response? handle(http.Request r, String role) {
    final path = r.url.path;
    final q = r.url.queryParameters;
    final curate = role == 'gm' || role == 'admin';
    final api = '/api/$collection';
    if (path == api || path == '$api/groups') {
      if (role == 'guest') return _json({'detail': 'Not available to guests'}, 403);
      requests.add('${path.substring(5)}?${r.url.query}');
      final found = _matching(q);
      if (path == '$api/groups') {
        final counts = <String, int>{};
        for (final m in found) {
          counts[_folder(m)] = (counts[_folder(m)] ?? 0) + 1;
        }
        return _json({
          'total': found.length,
          'groups': [
            for (final e in counts.entries) {'path': e.key, 'count': e.value},
          ],
        });
      }
      final inFolder = q.containsKey('folder')
          ? [
              for (final m in found)
                if (_folder(m) == q['folder']) m,
            ]
          : found;
      final sort = q['sort'] ?? 'path';
      int compare(Map<String, Object?> a, Map<String, Object?> b) => switch (sort) {
        'size' => (a['file_size']! as int).compareTo(b['file_size']! as int),
        'added_at' => '${a['added_at']}'.compareTo('${b['added_at']}'),
        _ => '${a['filename']}'.toLowerCase().compareTo('${b['filename']}'.toLowerCase()),
      };
      inFolder.sort(q['order'] == 'desc' ? (a, b) => compare(b, a) : compare);
      final offset = int.parse(q['offset'] ?? '0');
      final limit = int.parse(q['limit'] ?? '100000');
      return _json({
        'total': inFolder.length,
        collection: [for (final m in inFolder.skip(offset).take(limit)) _row(m)],
      });
    }
    if (path == '/api/$type-folders') {
      if (r.method == 'PATCH') {
        if (!curate) return _json({'detail': 'GM or admin role required'}, 403);
        final b = jsonDecode(r.body) as Map<String, Object?>;
        folderTags[b['path']! as String] = (b['tags']! as List).cast<String>();
        return _json({'path': b['path'], 'tags': b['tags']});
      }
      return _json({
        'folders': [
          for (final e in folderTags.entries) {'path': e.key, 'tags': e.value},
        ],
        'frame_folders': [...frameFolders],
      });
    }
    if (path == '/api/tags' && q['in_use_by'] == type) {
      final counts = <String, int>{};
      for (final m in maps.values) {
        for (final t in {...(m['tags']! as List).cast<String>(), ..._inherited(_folder(m))}) {
          counts[t] = (counts[t] ?? 0) + 1;
        }
      }
      return _json({
        'tags': [
          for (final e in counts.entries)
            {'internal': e.key.toLowerCase(), 'display': e.key, 'category': '', 'count': e.value},
        ],
      });
    }
    if (path == '/api/downloads/archive' && q['type'] == '${type}_folder') {
      archives.add((q['type']!, q['folder']!, q['fmt']!));
      return http.Response.bytes(
        utf8.encode('archive ${q['folder']}'),
        200,
        headers: {'content-disposition': 'attachment; filename="${q['folder']}.zip"'},
      );
    }
    final one = RegExp('^$api/([^/]+)(/.*)?\$').firstMatch(path);
    final m = one == null ? null : maps[one.group(1)];
    if (m == null) return null;
    final id = m['id']! as String;
    switch ((r.method, one!.group(2) ?? '')) {
      case ('GET', ''):
        if (hideExplicit && m['is_explicit'] == true) {
          return _json({'detail': 'Explicit content is hidden'}, 403);
        }
        return _json({...m, 'folder_tags': folderTags[_folder(m)] ?? const <String>[]});
      case ('PATCH', ''):
        if (!curate) return _json({'detail': 'GM or admin role required'}, 403);
        final b = jsonDecode(r.body) as Map<String, Object?>;
        if (b['tags'] != null) m['tags'] = (b['tags']! as List).cast<String>();
        if (b['is_explicit'] != null) m['is_explicit'] = b['is_explicit'];
        Map<String, Object?>? warning;
        if (b.containsKey('grid_width')) {
          num? clear(Object? v) => v == 0 ? null : v as num?;
          final w = clear(b['grid_width']), h = clear(b['grid_height']), px = clear(b['grid_px']);
          m['grid_width'] = w;
          m['grid_height'] = h;
          m['grid_px'] = px;
          m['grid'] = w == null
              ? null
              : {'width': w, 'height': h, 'cell_px': px, 'source': 'manual'};
          final pw = m['pixel_width'] as int?, ph = m['pixel_height'] as int?;
          if (w != null && h != null && pw != null && ph != null) {
            final cx = pw / w, cy = ph / h;
            if ((cx - cy).abs() > 0.5) {
              warning = {
                'cell_x': cx,
                'cell_y': cy,
                'suggested_width': (pw / cy).round(),
                'suggested_height': h,
              };
            }
          }
        }
        return _json({'status': 'ok', 'grid_warning': warning});
      case ('GET', '/chapters'):
        return _json({'chapters': chapters[id] ?? const []});
      case ('GET', '/artwork'):
        if (m['has_artwork'] != true) return _json({'detail': 'No artwork'}, 404);
        return http.Response.bytes(png, 200, headers: {'content-type': 'image/png'});
      case ('POST', '/cover'):
        if (!curate) return _json({'detail': 'GM or admin role required'}, 403);
        m['has_cover'] = true;
        m['has_artwork'] = true;
        return _json({'cover_image': 'c.png'});
      case ('DELETE', '/cover'):
        if (!curate) return _json({'detail': 'GM or admin role required'}, 403);
        m['has_cover'] = false;
        return _json({'status': 'ok'});
      case ('GET', '/thumbnail'):
        if (m['has_thumbnail'] != true) return _json({'detail': 'No thumbnail'}, 404);
        return http.Response.bytes(png, 200, headers: {'content-type': 'image/png'});
      case ('GET', '/vtt/image'):
        return http.Response.bytes(png, 200, headers: {'content-type': 'image/png'});
      case ('GET', '/vtt/data'):
        return _json({
          'pixels_per_grid': 70,
          'grid_width': 20,
          'grid_height': 14,
          'wall_count': 30,
          'object_wall_count': 4,
          'portal_count': 3,
          'light_count': 2,
          'has_image': true,
        });
      case ('GET', '/export.uvtt'):
        return http.Response.bytes(utf8.encode('uvtt $id'), 200);
    }
    if (r.method == 'GET' &&
        ((one.group(2) ?? '').startsWith('/page/') ||
            (type == 'token' && one.group(2) == '/file'))) {
      if (broken.contains(id)) return _json({'detail': 'Could not render'}, 500);
      return http.Response.bytes(png, 200, headers: {'content-type': 'image/png'});
    }
    return null;
  }
}

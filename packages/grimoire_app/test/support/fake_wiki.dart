import 'dart:convert';

import 'package:http/http.dart' as http;

import 'fake_wiki_io.dart';

/// A campaign's notes wiki on the fake server, following the real one's
/// rules where the app depends on them: autosaves that refuse shared notes
/// (409) and text changed elsewhere (412), sharing only by the author, stub
/// notes for new `[[links]]`, per-user hiding, history and the trash.
class FakeWiki {
  /// Notes by campaign id. Each is a WikiPageDetailOut-shaped map; the
  /// `can_*`, `is_mine` keys are what this user is told.
  final pages = <String, List<Map<String, Object?>>>{};

  /// Earlier versions by note id, oldest first: (title, body, editor).
  final history = <String, List<({String id, String title, String body, String at})>>{};

  /// Deleted notes by campaign id.
  final trash = <String, List<Map<String, Object?>>>{};

  /// Notes this user hid.
  final hidden = <String>{};

  /// Library maps by id: their file names. One not listed is gone from the
  /// library, and a map page showing it says so.
  final maps = <String, String>{};

  /// Campaign images a map page may show, by file id: their names.
  final images = <String, String>{};

  /// Library maps this user may not see, on a page that shows one.
  final hiddenMaps = <String>{};

  /// Import, export and note templates.
  late final io = FakeWikiIo(
    (cid, title, body, parentId) =>
        _summary(add(cid, title, body: body, parentId: parentId, visibility: 'gm')),
  );

  var _seq = 0;
  var _clock = 0;

  String _now() =>
      '2027-01-01T00:${(_clock++ ~/ 60).toString().padLeft(2, '0')}:${(_clock % 60).toString().padLeft(2, '0')}';

  /// Adds a note to campaign [campaignId] as stored on the server.
  Map<String, Object?> add(
    String campaignId,
    String title, {
    String? id,
    String body = '',
    String visibility = 'group',
    String? parentId,
    String createdBy = 'u1',
    String? createdByName = 'gm',
    int sortOrder = 0,
    bool canEdit = true,
    bool canDelete = true,
    bool canClassify = true,
    bool isMine = true,
    String pageType = 'note',
    String? icon,
    String? mapId,
    String? mapFileId,
  }) {
    final page = <String, Object?>{
      'id': id ?? 'p${++_seq}',
      'campaign_id': campaignId,
      'title': title,
      'slug': _slug(title),
      'body': body,
      'visibility': visibility,
      'page_type': pageType,
      'parent_id': parentId,
      'icon': icon,
      'icon_color': null,
      'sort_order': sortOrder,
      'created_by_id': createdBy,
      'created_by_name': createdByName,
      'shared_user_ids': <String>[],
      'shared_write_user_ids': <String>[],
      'can_edit': canEdit,
      'can_delete': canDelete,
      'can_classify': canClassify,
      'is_mine': isMine,
      'updated_at': _now(),
      'map_id': mapId,
      'map_file_id': mapFileId,
      'pins': <Map<String, Object?>>[],
    };
    pages.putIfAbsent(campaignId, () => []).add(page);
    history[page['id']! as String] = [
      (id: 'r${++_seq}', title: title, body: body, at: page['updated_at']! as String),
    ];
    return page;
  }

  Map<String, Object?>? page(String id) =>
      [for (final list in pages.values) ...list].where((p) => p['id'] == id).firstOrNull;

  static String _slug(String title) {
    final s = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}_\s-]', unicode: true), '')
        .trim()
        .replaceAll(RegExp(r'[\s_-]+'), '-');
    return s.isEmpty ? 'untitled' : s;
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  Map<String, Object?> _summary(Map<String, Object?> p) => {
    for (final k in [
      'id',
      'title',
      'slug',
      'visibility',
      'page_type',
      'session_date',
      'parent_id',
      'icon',
      'icon_color',
      'sort_order',
      'updated_at',
    ])
      k: p[k],
  };

  Map<String, Object?> _listed(Map<String, Object?> p) => {
    ..._summary(p),
    'can_edit': p['can_edit'],
    'can_delete': p['can_delete'],
    'can_classify': p['can_classify'],
    'is_mine': p['is_mine'],
    'is_hidden': hidden.contains(p['id']),
  };

  /// Adds a pin to map page [page], as stored: `target` is a note id.
  Map<String, Object?> pin(
    Map<String, Object?> page, {
    required double x,
    required double y,
    String label = '',
    String? target,
    String visibility = 'page',
    String? icon,
  }) {
    final made = <String, Object?>{
      'id': 'pin${++_seq}',
      'x': x,
      'y': y,
      'label': label,
      'target_page_id': target,
      'icon': icon,
      'icon_color': null,
      'visibility': visibility,
      'sort_order': (page['pins']! as List).length,
    };
    (page['pins']! as List).add(made);
    return made;
  }

  Map<String, Object?>? _map(Map<String, Object?> p) {
    if (p['page_type'] != 'map') return null;
    Map<String, Object?> out(String source, [String? id, String? name]) => {
      'source': source,
      'id': id,
      'name': name,
      'has_thumbnail': false,
    };
    final mapId = p['map_id'] as String?;
    final fileId = p['map_file_id'] as String?;
    if (mapId == null && fileId == null) return out('none');
    if (mapId != null && maps.containsKey(mapId)) {
      return hiddenMaps.contains(mapId) ? out('hidden') : out('library', mapId, maps[mapId]);
    }
    if (fileId != null && images.containsKey(fileId)) return out('file', fileId, images[fileId]);
    return out('missing');
  }

  bool _pinShown(Map<String, Object?> pin, Map<String, Object?> campaign, String me) {
    if (pin['visibility'] == 'gm' && campaign['owner_id'] != me) return false;
    final target = pin['target_page_id'];
    return target == null || page(target as String) != null;
  }

  Map<String, Object?> _pinOut(Map<String, Object?> pin, bool canEdit) {
    final target = pin['target_page_id'] == null ? null : page(pin['target_page_id']! as String);
    return {
      ...pin,
      'target_title': target?['title'],
      'target_icon': target?['icon'],
      'target_icon_color': target?['icon_color'],
      'can_edit': canEdit,
    };
  }

  Map<String, Object?> _detail(
    String campaignId,
    Map<String, Object?> p,
    Map<String, Object?> campaign,
    String me,
  ) {
    final list = pages[campaignId]!;
    bool pinsHere(Map<String, Object?> src) => (src['pins']! as List)
        .cast<Map<String, Object?>>()
        .any((x) => x['target_page_id'] == p['id'] && x['visibility'] != 'gm');
    final links = RegExp(r'\[\[([^\]|]+)(?:\|[^\]]*)?\]\]');
    return {
      ...p,
      'is_hidden': hidden.contains(p['id']),
      'backlinks': [
        for (final src in list)
          if (src['id'] != p['id'] &&
              links
                  .allMatches('${src['body']}')
                  .any((m) => _slug(m[1]!.split(':#').first) == p['slug']))
            {..._summary(src), 'via_pin': pinsHere(src)}
          else if (src['id'] != p['id'] && pinsHere(src))
            {..._summary(src), 'via_pin': true},
      ],
      'map': _map(p),
      'pins': [
        for (final x in (p['pins']! as List).cast<Map<String, Object?>>())
          if (_pinShown(x, campaign, me)) _pinOut(x, p['can_edit'] == true),
      ],
    };
  }

  /// New `[[Titles]]` in [body] that name no note become empty notes.
  void _stubs(String campaignId, String body, String visibility, String me) {
    final list = pages[campaignId]!;
    for (final m in RegExp(r'\[\[([^\]|]+)(?:\|[^\]]*)?\]\]').allMatches(body)) {
      final target = m[1]!.trim();
      if (RegExp(r'^(book|map|token|audio|model|file|image):').hasMatch(target)) continue;
      if (target.contains(':id-')) continue;
      final title = target.split(':#').first.trim();
      if (list.any((p) => p['slug'] == _slug(title))) continue;
      add(campaignId, title, visibility: visibility, createdBy: me);
    }
  }

  void _record(Map<String, Object?> p) {
    final h = history.putIfAbsent(p['id']! as String, () => []);
    h.add((id: 'r${++_seq}', title: p['title']! as String, body: p['body']! as String, at: _now()));
  }

  /// Answers a `/api/campaigns/{id}/wiki…` request; null for other paths.
  http.Response? handle(http.Request r, Map<String, Object?> campaign, String rest, String me) {
    if (rest != 'wiki' && !rest.startsWith('wiki/')) return null;
    final cid = campaign['id']! as String;
    final list = pages.putIfAbsent(cid, () => []);
    final group = campaign['is_gm_campaign'] == true;
    Map<String, Object?> body() =>
        r.body.isEmpty ? {} : (jsonDecode(r.body) as Map).cast<String, Object?>();
    final sub = rest == 'wiki' ? '' : rest.substring(5);
    final ioReply = io.handle(r, campaign, sub, me);
    if (ioReply != null) return ioReply;

    switch ((r.method, sub)) {
      case ('GET', ''):
        final q = r.url.queryParameters;
        final shown =
            [
              for (final p in list)
                if ((q['mine'] != 'true' || p['is_mine'] == true) &&
                    (q['include_hidden'] == 'true' || !hidden.contains(p['id'])))
                  p,
            ]..sort((a, b) {
              final s = (a['sort_order']! as int).compareTo(b['sort_order']! as int);
              return s != 0
                  ? s
                  : '${a['title']}'.toLowerCase().compareTo('${b['title']}'.toLowerCase());
            });
        return _json([for (final p in shown) _listed(p)]);
      case ('POST', ''):
        final b = body();
        final auto = b['autosave'] == true;
        final title = (b['title'] as String? ?? '').trim();
        if (RegExp(r'[|\[\]\n]').hasMatch(title)) {
          return _json({'detail': "A page title can't contain |, [, ] or a line break"}, 400);
        }
        final p = add(
          cid,
          title.isEmpty ? 'Untitled' : title,
          body: b['body'] as String? ?? '',
          visibility: !group || auto ? 'gm' : (b['visibility'] as String? ?? 'gm'),
          parentId: (b['parent_id'] as String?)?.isEmpty ?? true ? null : b['parent_id'] as String?,
          createdBy: me,
          pageType: b['page_type'] as String? ?? 'note',
          icon: (b['icon'] as String?)?.isEmpty ?? true ? null : b['icon'] as String?,
          mapId: b['map_id'] as String?,
          mapFileId: b['map_file_id'] as String?,
        );
        p['icon_color'] = (b['icon_color'] as String?)?.isEmpty ?? true ? null : b['icon_color'];
        if (p['visibility'] == 'members') {
          final writes = [...(b['shared_write_user_ids'] as List? ?? const [])];
          p['shared_user_ids'] = {...?(b['shared_user_ids'] as List?), ...writes}.toList();
          p['shared_write_user_ids'] = writes;
        }
        if (!auto) _stubs(cid, p['body']! as String, p['visibility']! as String, me);
        return _json(_summary(p), 201);
      case ('GET', 'titles'):
        return _json([
          for (final p in list)
            {
              'id': p['id'],
              'title': p['title'],
              'slug': p['slug'],
              'ambiguous':
                  list.where((o) => _slug('${o['title']}') == _slug('${p['title']}')).length > 1,
              'parent_title': list.where((o) => o['id'] == p['parent_id']).firstOrNull?['title'],
              'headings': [
                for (final m in RegExp(
                  r'^(#{1,6})\s+(.+)$',
                  multiLine: true,
                ).allMatches('${p['body']}'))
                  {'text': m[2]!.trim(), 'level': m[1]!.length},
              ],
            },
        ]);
      case ('PUT', 'reorder'):
        final ids = (body()['ordered_ids']! as List).cast<String>();
        for (var i = 0; i < ids.length; i++) {
          list.where((p) => p['id'] == ids[i]).firstOrNull?['sort_order'] = i;
        }
        return _json({'ok': true});
      case ('GET', 'trash'):
        return _json(trash[cid] ?? const []);
      case ('GET', 'search'):
        final q = (r.url.queryParameters['q'] ?? '').toLowerCase();
        return _json({
          'query': q,
          'results': [
            for (final p in list)
              if ('${p['title']} ${p['body']}'.toLowerCase().contains(q))
                {..._summary(p), 'snippet': ''},
          ],
        });
    }

    final trashed = RegExp(r'^trash/([^/]+)(/restore)?$').firstMatch(sub);
    if (trashed != null) {
      final bin = trash.putIfAbsent(cid, () => []);
      final item = bin.where((t) => t['id'] == trashed.group(1)).firstOrNull;
      if (item == null) return _json({'detail': 'Not in the trash'}, 404);
      bin.remove(item);
      if (trashed.group(2) == null) return http.Response('', 204);
      final page = (item['_page']! as Map).cast<String, Object?>();
      list.add(page);
      return _json(_summary(page));
    }

    final m = RegExp(r'^([^/]+)(?:/(.*))?$').firstMatch(sub)!;
    final p = list.where((x) => x['id'] == m.group(1)).firstOrNull;
    if (p == null) return _json({'detail': 'Page not found'}, 404);
    final pid = p['id']! as String;
    switch ((r.method, m.group(2) ?? '')) {
      case ('GET', ''):
        return _json(_detail(cid, p, campaign, me));
      case ('PATCH', ''):
        if (p['can_edit'] != true) {
          return _json({'detail': 'Not authorised to edit this page'}, 403);
        }
        final b = body();
        if (b['autosave'] == true &&
            group &&
            (p['visibility'] != 'gm' || (b['visibility'] ?? 'gm') != 'gm')) {
          return _json({'detail': 'A page other people can see is not autosaved'}, 409);
        }
        if (b['base_body'] != null && b['base_body'] != p['body']) {
          return _json({'detail': 'This page was changed somewhere else'}, 412);
        }
        final before = (p['title'], p['body']);
        if (b['title'] != null) {
          final t = (b['title']! as String).trim();
          if (RegExp(r'[|\[\]\n]').hasMatch(t)) {
            return _json({'detail': "A page title can't contain |, [, ] or a line break"}, 400);
          }
          p['title'] = t.isEmpty ? 'Untitled' : t;
          p['slug'] = _slug(p['title']! as String);
        }
        if (b['body'] != null) p['body'] = b['body'];
        if (b['visibility'] != null && b['visibility'] != p['visibility'] && group) {
          if (p['can_classify'] != true) {
            return _json({'detail': "Only the page's author can change its visibility"}, 403);
          }
          p['visibility'] = b['visibility'];
        }
        if (b['parent_id'] != null) {
          p['parent_id'] = (b['parent_id']! as String).isEmpty ? null : b['parent_id'];
        }
        for (final k in ['icon', 'icon_color']) {
          if (b[k] != null) p[k] = (b[k]! as String).isEmpty ? null : b[k];
        }
        if (p['page_type'] == 'map') {
          // Choosing one source of picture clears the other.
          if ((b['map_id'] as String? ?? '').isNotEmpty) {
            p['map_id'] = b['map_id'];
            p['map_file_id'] = null;
          } else if ((b['map_file_id'] as String? ?? '').isNotEmpty) {
            p['map_file_id'] = b['map_file_id'];
            p['map_id'] = null;
          }
        }
        if (b['shared_user_ids'] != null || b['shared_write_user_ids'] != null) {
          final writes = [
            ...(b['shared_write_user_ids'] as List? ?? p['shared_write_user_ids']! as List),
          ];
          p['shared_user_ids'] = {
            ...(b['shared_user_ids'] as List? ?? p['shared_user_ids']! as List),
            ...writes,
          }.toList();
          p['shared_write_user_ids'] = writes;
        }
        if (p['visibility'] != 'members') {
          p['shared_user_ids'] = <String>[];
          p['shared_write_user_ids'] = <String>[];
        }
        p['updated_at'] = _now();
        if (before != (p['title'], p['body'])) _record(p);
        if (b['autosave'] != true) {
          _stubs(cid, p['body']! as String, p['visibility']! as String, me);
        }
        return _json(_summary(p));
      case ('DELETE', ''):
        if (p['can_delete'] != true) {
          return _json({'detail': 'Not authorised to delete this page'}, 403);
        }
        list.remove(p);
        for (final kid in list) {
          if (kid['parent_id'] == pid) kid['parent_id'] = p['parent_id'];
          // Pins to a public note are unlinked; to any other, they go too.
          final pins = (kid['pins']! as List).cast<Map<String, Object?>>();
          if (p['visibility'] == 'group') {
            for (final x in pins) {
              if (x['target_page_id'] == pid) x['target_page_id'] = null;
            }
          } else {
            pins.removeWhere((x) => x['target_page_id'] == pid);
          }
        }
        trash.putIfAbsent(cid, () => []).add({
          'id': pid,
          'title': p['title'],
          'page_type': p['page_type'],
          'visibility': p['visibility'],
          'icon': p['icon'],
          'icon_color': p['icon_color'],
          'created_by_name': p['created_by_name'],
          'deleted_by_name': 'gm',
          'deleted_at': _now(),
          'expires_at': '2027-02-01T00:00:00',
          'can_restore': true,
          'can_purge': true,
          '_page': p,
        });
        return http.Response('', 204);
      case ('POST', 'hide'):
        if (!group) return _json({'detail': 'Personal campaigns do not support hidden pages'}, 409);
        hidden.add(pid);
        return _json({'ok': true, 'hidden': true});
      case ('DELETE', 'hide'):
        hidden.remove(pid);
        return _json({'ok': true, 'hidden': false});
      case ('GET', 'history'):
        final h = history[pid] ?? [];
        return _json({
          'page_id': pid,
          'can_restore': p['can_edit'],
          'revisions': [
            for (var i = h.length - 1; i >= 0; i--)
              {
                'id': h[i].id,
                'title': h[i].title,
                'edited_by_name': 'gm',
                'created_at': h[i].at,
                'updated_at': h[i].at,
                'is_current': i == h.length - 1,
              },
          ],
        });
    }
    final pinPath = RegExp(r'^pins(?:/([^/]+))?$').firstMatch(m.group(2) ?? '');
    if (pinPath != null) return _pins(r, p, campaign, me, pinPath.group(1), body());
    final rev = RegExp(r'^history/([^/]+)(/restore)?$').firstMatch(m.group(2) ?? '');
    if (rev != null) {
      final h = history[pid] ?? [];
      final v = h.where((x) => x.id == rev.group(1)).firstOrNull;
      if (v == null) return _json({'detail': 'Version not found'}, 404);
      if (rev.group(2) == null) {
        return _json({
          'id': v.id,
          'page_id': pid,
          'title': v.title,
          'body': v.body,
          'edited_by_name': 'gm',
          'created_at': v.at,
          'updated_at': v.at,
        });
      }
      p['title'] = v.title;
      p['body'] = v.body;
      p['updated_at'] = _now();
      _record(p);
      return _json(_summary(p));
    }
    return _json({'detail': 'Not found'}, 404);
  }

  /// The pin routes, with the server's rules: only someone who may edit a map
  /// page changes its pins, only the GM makes one GM-only, and a pin someone
  /// can't see is "not found" to them.
  http.Response _pins(
    http.Request r,
    Map<String, Object?> p,
    Map<String, Object?> campaign,
    String me,
    String? pinId,
    Map<String, Object?> b,
  ) {
    if (p['page_type'] != 'map') return _json({'detail': 'Only a map page has pins'}, 400);
    if (p['can_edit'] != true) return _json({'detail': 'Not authorised to edit this page'}, 403);
    final cid = campaign['id']! as String;
    final list = (p['pins']! as List).cast<Map<String, Object?>>();
    String? visibility(Object? v) {
      if (v == null) return null;
      if (v == 'gm' && campaign['owner_id'] != me) return 'forbidden';
      return v as String;
    }

    // A title names a note this user can see, or makes an empty one.
    String? resolve(Object? id, Object? title, String vis) {
      if (id is String && id.isNotEmpty) return id;
      final t = (title as String? ?? '').trim();
      if (t.isEmpty) return null;
      final existing = pages[cid]!
          .where((o) => o['slug'] == _slug(t) && o['id'] != p['id'])
          .firstOrNull;
      if (existing != null) return existing['id']! as String;
      return add(
            cid,
            t,
            visibility: vis == 'gm' ? 'gm' : p['visibility']! as String,
            createdBy: me,
          )['id']
          as String;
    }

    if (pinId == null && r.method == 'POST') {
      final vis = visibility(b['visibility'] ?? 'page')!;
      if (vis == 'forbidden') return _json({'detail': 'Only the GM can make a pin GM-only'}, 403);
      final made = pin(
        p,
        x: (b['x']! as num).toDouble(),
        y: (b['y']! as num).toDouble(),
        label: (b['label'] as String? ?? '').trim(),
        target: resolve(b['target_page_id'], b['target_title'], vis),
        visibility: vis,
        icon: (b['icon'] as String? ?? '').isEmpty ? null : b['icon'] as String?,
      );
      made['icon_color'] = (b['icon_color'] as String? ?? '').isEmpty ? null : b['icon_color'];
      return _json(_pinOut(made, true));
    }
    final x = list.where((o) => o['id'] == pinId).firstOrNull;
    if (x == null || !_pinShown(x, campaign, me)) return _json({'detail': 'Pin not found'}, 404);
    if (r.method == 'DELETE') {
      list.remove(x);
      return http.Response('', 204);
    }
    for (final k in ['x', 'y']) {
      if (b[k] != null) x[k] = (b[k]! as num).toDouble();
    }
    if (b['label'] != null) x['label'] = (b['label']! as String).trim();
    for (final k in ['icon', 'icon_color']) {
      if (b[k] != null) x[k] = (b[k]! as String).isEmpty ? null : b[k];
    }
    if (b['visibility'] != null && b['visibility'] != x['visibility']) {
      final vis = visibility(b['visibility']);
      if (vis == 'forbidden') return _json({'detail': 'Only the GM can make a pin GM-only'}, 403);
      x['visibility'] = vis;
    }
    if ((b['target_title'] as String? ?? '').trim().isNotEmpty) {
      x['target_page_id'] = resolve(null, b['target_title'], x['visibility']! as String);
    } else if (b['target_page_id'] != null) {
      x['target_page_id'] = (b['target_page_id']! as String).isEmpty ? null : b['target_page_id'];
    }
    return _json(_pinOut(x, true));
  }
}

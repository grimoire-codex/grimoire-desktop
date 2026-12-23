import 'dart:convert';

import 'package:http/http.dart' as http;

/// One part of a multipart request: its name, file name (null for a form
/// field) and text.
typedef Part = ({String name, String? filename, String text});

/// The parts of multipart request [r].
List<Part> multipartParts(http.Request r) {
  final type = r.headers['content-type'] ?? '';
  final boundary = RegExp(r'boundary=(.+)$').firstMatch(type)?.group(1);
  if (boundary == null) return const [];
  final body = utf8.decode(r.bodyBytes, allowMalformed: true);
  final out = <Part>[];
  for (final chunk in body.split('--$boundary')) {
    final at = chunk.indexOf('\r\n\r\n');
    if (at == -1) continue;
    final head = chunk.substring(0, at);
    var text = chunk.substring(at + 4);
    if (text.endsWith('\r\n')) text = text.substring(0, text.length - 2);
    final name = RegExp(r'name="([^"]*)"').firstMatch(head)?.group(1);
    if (name == null) continue;
    out.add((
      name: name,
      filename: RegExp(r'filename="([^"]*)"').firstMatch(head)?.group(1),
      text: text,
    ));
  }
  return out;
}

/// The wiki's import, export and note templates on the fake server: enough
/// of the real rules for the app's screens. Pages are made through [addPage],
/// so they land in the fake wiki's own list.
class FakeWikiIo {
  FakeWikiIo(this.addPage);

  /// Makes a note: campaign, title, body, parent id; answers its summary.
  final Map<String, Object?> Function(String cid, String title, String body, String? parentId)
  addPage;

  /// Formats asked of export, in order.
  final exports = <String>[];

  /// Imports received: each file's path (or name) and text, in order.
  final imports = <List<({String path, String text})>>[];

  /// When set, an import is refused with this.
  String? importError;

  /// Templates by campaign id, as the server keeps them.
  final templates = <String, List<Map<String, Object?>>>{};

  /// Whether the server offers the community catalogue.
  bool downloads = true;

  /// The catalogue's folders, as `browse` answers them.
  List<Map<String, Object?>> catalogue = [];

  /// When set, browsing the catalogue fails with a 502 saying this.
  String? catalogueError;

  /// Catalogue downloads asked for: template id and catalogue.
  final downloaded = <({String id, String? indexUrl})>[];

  /// Browse requests that skipped the server's cached catalogue.
  var refreshes = 0;

  String campaignSystem = '';
  var _seq = 0;

  static const authored = '__authored__';

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  /// Adds a template to campaign [cid] as stored on the server.
  Map<String, Object?> addTemplate(
    String cid,
    String name, {
    String body = '',
    String category = '',
    String description = '',
    String system = authored,
    Map<String, String> defaults = const {},
  }) {
    final t = <String, Object?>{
      'id': 't${++_seq}',
      'name': name,
      'system': system,
      'category': category,
      'description': description,
      'source_id': null,
      'body': body,
      'defaults': {
        'title': '',
        'icon': '',
        'icon_color': '',
        'visibility': 'gm',
        'page_type': 'note',
        ...defaults,
      },
    };
    templates.putIfAbsent(cid, () => []).add(t);
    return t;
  }

  Map<String, Object?> _summary(Map<String, Object?> t) => {
    for (final k in ['id', 'name', 'system', 'category', 'description', 'source_id']) k: t[k],
  };

  Map<String, Object?> _detail(Map<String, Object?> t) => {
    ..._summary(t),
    'body': t['body'],
    'defaults': t['defaults'],
  };

  /// Answers `/api/campaigns/{id}/wiki/{sub}` for import, export and
  /// templates; null for anything else.
  http.Response? handle(http.Request r, Map<String, Object?> campaign, String sub, String me) {
    final cid = campaign['id']! as String;
    final owner = campaign['owner_id'] == me;
    if (r.method == 'GET' && sub == 'export') {
      final format = r.url.queryParameters['format'] ?? 'md';
      exports.add(format);
      final ext = switch (format) {
        'json' => 'json',
        'mdfile' => 'md',
        _ => 'zip',
      };
      return http.Response.bytes(
        utf8.encode('export:$format'),
        200,
        headers: {'content-disposition': 'attachment; filename="the-keep-wiki.$ext"'},
      );
    }
    if (r.method == 'POST' && sub == 'import') {
      if (!owner) return _json({'detail': 'Only the campaign owner can do that'}, 403);
      return _import(r, cid);
    }
    if (sub != 'templates' && !sub.startsWith('templates/')) return null;
    if (!owner) return _json({'detail': 'Only the campaign owner can do that'}, 403);
    final list = templates.putIfAbsent(cid, () => []);
    final rest = sub == 'templates' ? '' : sub.substring('templates/'.length);
    Map<String, Object?> body() =>
        r.body.isEmpty ? {} : (jsonDecode(r.body) as Map).cast<String, Object?>();

    switch ((r.method, rest)) {
      case ('GET', ''):
        const suggested = ['Characters', 'Locations', 'Quests', 'Sessions', 'General'];
        final used = {for (final t in list) '${t['category']}'.trim()}..remove('');
        return _json({
          'templates': [for (final t in list) _summary(t)],
          'campaign_system': campaignSystem,
          'downloads_enabled': downloads,
          'categories': ({...suggested, ...used}.toList()..sort()),
          'authored_system': authored,
        });
      case ('POST', ''):
        final b = body();
        if ('${b['name'] ?? ''}'.trim().isEmpty) {
          return _json({
            'detail': [
              {'msg': 'Value error, name cannot be empty'},
            ],
          }, 422);
        }
        final t = addTemplate(
          cid,
          '${b['name']}'.trim(),
          body: b['body'] as String? ?? '',
          category: '${b['category'] ?? ''}'.trim(),
          description: '${b['description'] ?? ''}'.trim(),
          defaults: {
            for (final e in ((b['defaults'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}',
          },
        );
        return _json(_detail(t), 201);
      case ('GET', 'browse'):
        if (!downloads) {
          return _json({'detail': 'Downloading note templates is disabled on this server'}, 403);
        }
        if (r.url.queryParameters['refresh'] == 'true') refreshes++;
        if (catalogueError != null) return _json({'detail': catalogueError}, 502);
        return _json({
          'folders': catalogue,
          'downloaded_ids': [
            for (final t in list)
              if (t['source_id'] != null) t['source_id'],
          ],
          'campaign_system': campaignSystem,
          'index_url': '',
          'is_custom_url': false,
          'generated': '',
        });
      case ('POST', 'upload'):
        final file = multipartParts(r).where((p) => p.name == 'file').firstOrNull;
        if (file == null) return _json({'detail': 'No file'}, 400);
        final name = file.filename ?? 'template.md';
        if (!RegExp(r'\.(md|markdown|txt|zip)$').hasMatch(name)) {
          return _json({'detail': 'Upload a Markdown (.md) file or a template .zip'}, 400);
        }
        final t = addTemplate(
          cid,
          name.replaceAll(RegExp(r'\.\w+$'), ''),
          body: file.text,
          system: '',
        );
        return _json(_detail(t), 201);
    }

    final download = RegExp(r'^download/(.+)$').firstMatch(rest);
    if (download != null && r.method == 'POST') {
      final id = download.group(1)!;
      final indexUrl = r.url.queryParameters['index_url'];
      downloaded.add((id: id, indexUrl: indexUrl));
      final entry = [
        for (final f in catalogue) ...(f['templates']! as List).cast<Map<String, Object?>>(),
      ].where((e) => e['id'] == id).firstOrNull;
      if (entry == null) return _json({'detail': 'That template is not in the catalogue'}, 404);
      final t = addTemplate(
        cid,
        '${entry['name']}',
        body: '## ${entry['name']}\n',
        category: '${entry['category'] ?? ''}',
        description: '${entry['description'] ?? ''}',
        system: '${entry['system'] ?? ''}',
      );
      t['source_id'] = id;
      return _json(_detail(t), 201);
    }

    final m = RegExp(r'^([^/]+)(?:/(export))?$').firstMatch(rest);
    final t = m == null ? null : list.where((x) => x['id'] == m.group(1)).firstOrNull;
    if (t == null) return _json({'detail': 'Template not found'}, 404);
    if (m!.group(2) == 'export') {
      if (r.method != 'GET') return null;
      final slug = '${t['name']}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      return http.Response.bytes(
        [80, 75, 3, 4],
        200,
        headers: {'content-disposition': 'attachment; filename="$slug.zip"'},
      );
    }
    switch (r.method) {
      case 'GET':
        return _json(_detail(t));
      case 'PATCH':
        final b = body();
        if (b['name'] != null) {
          if ('${b['name']}'.trim().isEmpty) return _json({'detail': 'Name cannot be empty'}, 400);
          t['name'] = '${b['name']}'.trim();
        }
        for (final k in ['category', 'description']) {
          if (b[k] != null) t[k] = '${b[k]}'.trim();
        }
        if (b['body'] != null) t['body'] = b['body'];
        if (b['defaults'] != null) {
          t['defaults'] = {
            ...(t['defaults']! as Map).cast<String, Object?>(),
            ...(b['defaults']! as Map).cast<String, Object?>(),
          };
        }
        return _json(_detail(t));
      case 'DELETE':
        list.remove(t);
        return http.Response('', 204);
    }
    return null;
  }

  /// Makes a note per Markdown file, and one per folder the files sit in.
  http.Response _import(http.Request r, String cid) {
    final parts = multipartParts(r);
    final single = parts.where((p) => p.name == 'file').firstOrNull;
    final paths = [
      for (final p in parts)
        if (p.name == 'paths') p.text,
    ];
    final files = [
      for (final (i, p) in parts.where((p) => p.name == 'files').indexed)
        (path: i < paths.length ? paths[i] : p.filename ?? '', text: p.text),
      if (single != null) (path: single.filename ?? '', text: single.text),
    ];
    imports.add(files);
    if (importError != null) return _json({'detail': importError}, 400);
    if (files.isEmpty) return _json({'detail': 'No file uploaded'}, 400);
    final made = <Map<String, Object?>>[];
    final folders = <String, String>{};
    String? folderPage(String dir) {
      if (dir.isEmpty) return null;
      final known = folders[dir];
      if (known != null) return known;
      final at = dir.lastIndexOf('/');
      final parent = folderPage(at == -1 ? '' : dir.substring(0, at));
      final page = addPage(cid, dir.substring(at + 1), '', parent);
      made.add(page);
      return folders[dir] = page['id']! as String;
    }

    for (final f in files) {
      final at = f.path.lastIndexOf('/');
      final stem = f.path.substring(at + 1).replaceAll(RegExp(r'\.\w+$'), '');
      final title = RegExp(r'^---\ntitle: (.+)\n').firstMatch(f.text)?.group(1) ?? stem;
      final text = f.text.replaceFirst(RegExp(r'^---\n[\s\S]*?\n---\n\n?'), '');
      made.add(addPage(cid, title, text, folderPage(at == -1 ? '' : f.path.substring(0, at))));
    }
    return _json({'imported': made.length, 'format': 'markdown', 'pages': made}, 201);
  }
}

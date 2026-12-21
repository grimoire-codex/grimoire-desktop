import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

const _summary = {
  'id': 't1',
  'name': 'NPC',
  'system': '__authored__',
  'category': 'Characters',
  'description': '',
};

const _detail = {
  ..._summary,
  'body': '## Who\n',
  'defaults': {
    'title': 'New NPC',
    'icon': 'user',
    'icon_color': '#c9a227',
    'visibility': 'group',
    'page_type': 'note',
  },
};

void main() {
  group('client', () {
    late List<http.Request> sent;
    late GrimoireClient client;

    setUp(() {
      sent = [];
      client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          final path = r.url.path;
          if (path.endsWith('/wiki/export')) {
            return http.Response.bytes(
              [80, 75],
              200,
              headers: {'content-disposition': 'attachment; filename="the-keep-wiki.zip"'},
            );
          }
          if (path.endsWith('/export')) {
            return http.Response.bytes(
              [80, 75],
              200,
              headers: {'content-disposition': 'attachment; filename="npc.zip"'},
            );
          }
          if (path.endsWith('/wiki/import')) {
            return _json({'imported': 2, 'format': 'markdown', 'pages': []}, 201);
          }
          if (path.endsWith('/templates') && r.method == 'GET') {
            return _json({
              'templates': [_summary],
              'campaign_system': 'Cairn',
              'downloads_enabled': true,
              'categories': ['Characters', 'General'],
              'authored_system': '__authored__',
            });
          }
          if (path.endsWith('/templates/browse')) {
            return _json({
              'folders': [],
              'downloaded_ids': [],
              'campaign_system': 'Cairn',
              'index_url': '',
              'is_custom_url': false,
              'generated': '',
            });
          }
          if (r.method == 'DELETE') return http.Response('', 204);
          return _json(_detail, r.method == 'POST' ? 201 : 200);
        }),
      );
    });

    String line(http.Request r) =>
        '${r.method} ${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}';

    test('export asks for a format and keeps the file name', () async {
      final file = await client.exportWiki('c1', 'mdfile');
      expect(line(sent.single), 'GET /api/campaigns/c1/wiki/export?format=mdfile');
      expect(file.filename, 'the-keep-wiki.zip');
      expect(file.bytes, [80, 75]);
    });

    test('a file import is one multipart file', () async {
      final result = await client.importWiki(
        'c1',
        const Upload([35], filename: 'notes.md', contentType: 'text/markdown'),
      );
      expect(result.imported, 2);
      final body = utf8.decode(sent.single.bodyBytes);
      expect(body, contains('name="file"; filename="notes.md"'));
    });

    test('a folder import sends every file with its path, in one request', () async {
      await client.importWikiFolder('c1', [
        (path: 'Vault/Places/Waterdeep.md', bytes: utf8.encode('# W')),
        (path: 'Vault/Index.md', bytes: utf8.encode('# I')),
      ]);
      final r = sent.single;
      expect(line(r), 'POST /api/campaigns/c1/wiki/import');
      expect(r.headers['content-type'], startsWith('multipart/form-data'));
      final body = utf8.decode(r.bodyBytes);
      expect(body, contains('name="files"; filename="Waterdeep.md"'));
      expect(body, contains('name="files"; filename="Index.md"'));
      // Each path a field of its own: a form field part carries no file name.
      expect(
        RegExp(r'name="paths"\r\n').allMatches(body).length,
        2,
        reason: 'paths are fields, one per file',
      );
      expect(
        body.indexOf('Vault/Places/Waterdeep.md'),
        lessThan(body.indexOf('Vault/Index.md')),
        reason: 'paths follow the files order',
      );
    });

    test('templates: list, read, write, upload, export, browse and download', () async {
      final list = await client.wikiTemplates('c1');
      expect(list.templates.single.name, 'NPC');
      expect(list.authoredSystem, '__authored__');
      final one = await client.wikiTemplate('c1', 't1');
      expect(one.defaults.title, 'New NPC');
      await client.createWikiTemplate(
        'c1',
        const WikiTemplateInput(name: 'Shop', body: 'Stock', category: 'Locations'),
      );
      expect(jsonDecode(sent.last.body), {
        'name': 'Shop',
        'body': 'Stock',
        'category': 'Locations',
        'description': '',
      });
      await client.updateWikiTemplate('c1', 't1', const WikiTemplateUpdate(name: 'Villain'));
      expect(jsonDecode(sent.last.body), {'name': 'Villain'});
      await client.uploadWikiTemplate(
        'c1',
        const Upload([35], filename: 'npc.md', contentType: 'text/markdown'),
      );
      final zip = await client.exportWikiTemplate('c1', 't1');
      expect(zip.filename, 'npc.zip');
      await client.browseWikiTemplates('c1');
      await client.browseWikiTemplates('c1', refresh: true);
      await client.downloadWikiTemplate('c1', 'tavern');
      await client.downloadWikiTemplate('c1', 'tavern', indexUrl: 'https://x.example/i.json');
      await client.deleteWikiTemplate('c1', 't1');
      expect(
        [for (final r in sent) line(r)],
        [
          'GET /api/campaigns/c1/wiki/templates',
          'GET /api/campaigns/c1/wiki/templates/t1',
          'POST /api/campaigns/c1/wiki/templates',
          'PATCH /api/campaigns/c1/wiki/templates/t1',
          'POST /api/campaigns/c1/wiki/templates/upload',
          'GET /api/campaigns/c1/wiki/templates/t1/export',
          'GET /api/campaigns/c1/wiki/templates/browse',
          'GET /api/campaigns/c1/wiki/templates/browse?refresh=true',
          'POST /api/campaigns/c1/wiki/templates/download/tavern',
          'POST /api/campaigns/c1/wiki/templates/download/tavern?index_url=https%3A%2F%2Fx.example%2Fi.json',
          'DELETE /api/campaigns/c1/wiki/templates/t1',
        ],
      );
    });
  });

  group('helpers', () {
    test('a folder import takes Markdown and text, never a dot folder', () {
      expect(isImportableNotePath('Vault/Places/Waterdeep.md'), isTrue);
      expect(isImportableNotePath('Vault/notes.MARKDOWN'), isTrue);
      expect(isImportableNotePath(r'Vault\Lore\old.txt'), isTrue);
      expect(isImportableNotePath('Vault/.obsidian/templates/npc.md'), isFalse);
      expect(isImportableNotePath('Vault/.hidden.md'), isFalse);
      expect(isImportableNotePath('Vault/map.png'), isFalse);
      expect(isImportableNotePath('Vault/app.json'), isFalse);
    });

    test('a template starts a note with its defaults and text', () {
      final t = WikiTemplateDetailOut.fromJson(_detail);
      final start = templateStart(t, parentId: 'p1');
      expect(start.fields.title, 'New NPC');
      expect(start.fields.body, '## Who\n');
      expect(start.fields.icon, 'user');
      expect(start.fields.iconColor, '#c9a227');
      expect(start.fields.visibility, 'group');
      expect(start.fields.parentId, 'p1');
      expect(start.pageType, 'note');
      // A personal campaign keeps every note the GM's own.
      expect(templateStart(t, group: false).fields.visibility, 'gm');
      // No starting title: the template's name.
      final bare = WikiTemplateDetailOut.fromJson({
        ..._detail,
        'defaults': {
          'title': ' ',
          'icon': '',
          'icon_color': '',
          'visibility': '',
          'page_type': 'map',
        },
      });
      final s = templateStart(bare);
      expect(s.fields.title, 'NPC');
      expect(s.fields.visibility, 'gm');
      expect(s.pageType, 'map');
    });

    test('templates group by category, an empty one under General', () {
      WikiTemplateSummaryOut t(String id, String category) =>
          WikiTemplateSummaryOut(id: id, name: id, category: category);
      final groups = templatesByCategory([
        t('a', 'Locations'),
        t('b', ''),
        t('c', 'Locations'),
        t('d', 'General'),
      ]);
      expect(groups.keys, ['Locations', 'General']);
      expect([for (final x in groups['Locations']!) x.id], ['a', 'c']);
      expect([for (final x in groups['General']!) x.id], ['b', 'd']);
    });

    test('a template says who it is from', () {
      const mine = WikiTemplateSummaryOut(id: 'a', system: '__authored__');
      const cairn = WikiTemplateSummaryOut(id: 'b', system: 'Cairn');
      expect(templateOrigin(mine, '__authored__'), 'Created by you');
      expect(templateOrigin(cairn, '__authored__'), 'Cairn');
      expect(templateOrigin(mine, ''), '__authored__');
    });

    test('the catalogue opens at the campaign system, and names its sources', () {
      final folders = [
        CatalogueFolderOut.fromJson({
          'path': '',
          'name': 'Generic',
          'templates': [
            {'id': 'g', 'system': ''},
          ],
        }),
        CatalogueFolderOut.fromJson({
          'path': 'cairn',
          'name': 'Cairn',
          'templates': [
            {'id': 'c', 'system': 'Cairn'},
          ],
        }),
      ];
      expect(catalogueFolderFor(folders, 'Cairn'), 'cairn');
      expect(catalogueFolderFor(folders, 'Mothership'), isNull);
      expect(catalogueFolderFor(folders, ''), isNull);
      final t = CatalogueTemplateOut.fromJson({
        'id': 'c',
        'available_in': [
          {'index_url': 'https://a.example/index.json', 'version': '1'},
          {'index_url': '', 'version': '1'},
          {'version': '2'},
          {'index_url': 'https://b.example/x/index.json', 'version': '2'},
        ],
      });
      expect(catalogueSources(t), [
        'https://a.example/index.json',
        'https://b.example/x/index.json',
      ]);
      expect(catalogueName('https://b.example/x/index.json'), 'b.example');
      expect(catalogueName('not a url'), 'not a url');
    });
  });
}

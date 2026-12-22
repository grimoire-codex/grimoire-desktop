import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

GenreOut genre(String id, String name, {String? parent, int order = 0}) => GenreOut.fromJson({
  'id': id,
  'name': name,
  'parent_id': parent,
  'is_default': false,
  'sort_order': order,
});

void main() {
  test('genres in tree order, children under their parents', () {
    final tree = genreTree([
      genre('h', 'Horror', order: 2),
      genre('f', 'Fantasy', order: 1),
      genre('d', 'Dark fantasy', parent: 'f'),
      genre('c', 'Cosmic horror', parent: 'h'),
      genre('a', 'Arcane fantasy', parent: 'f'),
      genre('g', 'Gothic', parent: 'd'),
    ]);
    expect(
      [for (final n in tree) '${'-' * n.depth}${n.genre.name}'],
      ['Fantasy', '-Arcane fantasy', '-Dark fantasy', '--Gothic', 'Horror', '-Cosmic horror'],
    );
    // One whose parent is gone is not shown: nothing leads to it.
    expect(genreTree([genre('x', 'X', parent: 'gone')]), isEmpty);
  });

  test('a value still in use is told apart from other refusals', () {
    final used = GrimoireException(
      'in use',
      statusCode: 409,
      detail: {'name': 'Horror', 'usage_count': 4},
    );
    expect(inUse(used), (name: 'Horror', count: 4));
    expect(inUse(const GrimoireException('nope', statusCode: 400)), isNull);
    expect(
      inUse(
        const GrimoireException('bad', statusCode: 400, detail: {'name': 'X', 'usage_count': 2}),
      ),
      isNull,
    );
  });

  test('sidecars: formats, and what an export did', () {
    expect(sidecarFormats.keys, ['opf', 'nfo', 'json', 'yaml']);
    expect(sameFormats(['opf', 'nfo'], ['nfo', 'opf']), isTrue);
    expect(sameFormats(['opf'], ['opf', 'nfo']), isFalse);
    final r = SidecarExportResponse.fromJson({
      'written': 12,
      'covers': 1,
      'skipped_foreign': 2,
      'skipped_missing': 0,
      'skipped_linked': 0,
      'failed': 1,
      'read_only': false,
      'errors': <String>[],
    });
    expect(
      exportSummary(r),
      'Wrote 12 sidecar files. 1 cover. 2 skipped (not written by Grimoire). 1 failed.',
    );
  });

  test('add-on sources: named, vouched for, and what they hold', () {
    expect(
      sourceName(
        'https://raw.githubusercontent.com/grimoire-codex/community-add-ons/main/index.json',
      ),
      'grimoire-codex/community-add-ons',
    );
    expect(
      sourceName('https://raw.githubusercontent.com/me/my-add-ons/refs/heads/dev/index.yaml'),
      'me/my-add-ons (dev)',
    );
    expect(sourceName('https://github.com/me/repo/raw/beta/index.json'), 'me/repo (beta)');
    expect(sourceName('https://addons.example.org/index.json'), 'addons.example.org');
    expect(sourceName('not a url'), 'not a url');
    expect(
      isTrustedSource('https://a.example/index.json/', ['https://a.example/index.json']),
      isTrue,
    );
    expect(
      isTrustedSource('https://b.example/index.json', ['https://a.example/index.json']),
      isFalse,
    );
    expect(isTrustedSource('https://a.example', null), isFalse);
    final data = AddonListResponse.fromJson({
      'installed': <Object?>[],
      'available': <Object?>[],
      'default_index_url': 'https://d.example/index.json',
      'allow_scripts': false,
      'source_contents': {
        'https://listed.example/index.json': ['character-sheets'],
      },
    });
    expect(sourceContents('https://listed.example/index.json', data), ['character-sheets']);
    expect(sourceContents('https://d.example/index.json', data), [
      'plugins',
      'themes',
      'templates',
    ]);
    expect(sourceContents('https://x.example/themes/index.json', data), ['themes']);
    expect(sourceContents('https://x.example/index.json', data), ['plugins', 'themes']);
    expect(isImporter('character-importer'), isTrue);
    expect(isImporter('metadata'), isFalse);
    expect(scriptEnvText(null), contains('doesn\'t list'));
    expect(scriptEnvText([]), 'It reads no environment variables.');
    expect(scriptEnvText(['A', 'B']), 'It can read these environment variables: A, B');
    expect(
      addonSources([
        {'index_url': 'https://a', 'version': '1'},
        {'index_url': ''},
        {'version': '2'},
      ]),
      ['https://a'],
    );
  });

  test('a validator\'s refusal is said in its own words', () async {
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://grimoire.example'),
      httpClient: MockClient(
        (r) async => _json({
          'detail': [
            {
              'loc': ['body', 'index_urls'],
              'msg': "Value error, index URL 'ftp://x' must be an http(s) URL",
            },
          ],
        }, 422),
      ),
    );
    await expectLater(
      client.saveAddonSettings(const AddonSettingsUpdate(indexUrls: ['ftp://x'])),
      throwsA(
        isA<GrimoireException>().having(
          (e) => e.message,
          'message',
          "index URL 'ftp://x' must be an http(s) URL",
        ),
      ),
    );
  });

  test('updating every add-on says what was updated, and what failed', () {
    UpdateAllResponse r(List<Object?> updated, List<Object?> failed) =>
        UpdateAllResponse.fromJson({'status': 'ok', 'updated': updated, 'failed': failed});
    expect(updateAllSummary(r([], [])), 'Everything is already up to date.');
    expect(
      updateAllSummary(
        r(
          [
            {'id': 'a', 'from': '1', 'to': '2'},
            {'id': 'b', 'from': '1', 'to': '2'},
          ],
          [
            {'id': 'c', 'error': 'checksum mismatch'},
          ],
        ),
      ),
      'Updated 2 add-ons. c: checksum mismatch',
    );
    expect(
      updateAllSummary(
        r([], [
          {'id': 'c', 'error': 'offline'},
        ]),
      ),
      'c: offline',
    );
  });

  test('client: lookup lists, sidecars, Codex, add-ons and content packs', () async {
    final sent = <(String, String, Object?)>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://grimoire.example'),
      httpClient: MockClient((r) async {
        sent.add((
          r.method,
          '${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}',
          r.body.isEmpty ? null : jsonDecode(r.body),
        ));
        final p = r.url.path;
        if (p == '/api/genres' && r.method == 'GET') {
          return _json({
            'genres': [
              {'id': 'g', 'name': 'Horror', 'is_default': true, 'sort_order': 0},
            ],
          });
        }
        if (p == '/api/genres') {
          return _json({'id': 'n', 'name': 'Weird', 'is_default': false, 'sort_order': 9});
        }
        if (p == '/api/system-families') {
          return _json({
            'families': [
              {'id': 'f', 'name': 'PbtA', 'is_default': false, 'sort_order': 0},
            ],
          });
        }
        if (p == '/api/parent-systems') return _json({'parent_systems': <Object?>[]});
        if (p == '/api/licenses' && r.method == 'GET') return _json({'licenses': <Object?>[]});
        if (p == '/api/dice-materials' && r.method == 'GET') {
          return _json({
            'dice_materials': [
              {'id': 'd', 'name': 'd20', 'group': 'Dice', 'is_default': true, 'sort_order': 0},
            ],
          });
        }
        if (p == '/api/dice-materials') {
          return _json({
            'id': 'n',
            'name': 'Tarot',
            'group': 'Cards',
            'is_default': false,
            'sort_order': 9,
          });
        }
        if (r.method == 'DELETE' && p.startsWith('/api/genres/')) {
          return _json({'status': 'ok', 'removed_usage': 3});
        }
        if (p.contains('sidecars/settings')) {
          return _json({
            'formats': ['opf'],
            'covers': true,
            'overwrite_foreign': false,
          });
        }
        if (p.contains('sidecars/export')) {
          return _json({
            'written': 1,
            'skipped_foreign': 0,
            'skipped_missing': 0,
            'failed': 0,
            'covers': 0,
            'read_only': false,
            'errors': <String>[],
          });
        }
        if (p == '/api/codex/status') return _json({'enabled': true, 'url': 'https://db.example'});
        if (p == '/api/codex/settings') {
          return _json({
            'url': 'https://db.example',
            'send_hashes': false,
            'sync_collection': true,
            'locked': <String>[],
          });
        }
        if (p == '/api/codex/test') {
          return _json({
            'ok': true,
            'url': 'https://db.example',
            'account': {'name': 'gm', 'role': 'editor'},
          });
        }
        if (p == '/api/codex/collection/sync') {
          return _json({
            'sent': {'books': 2, 'systems': 1},
            'books': 2,
            'systems': 1,
            'unknown': {'books': <String>[], 'systems': <String>[]},
          });
        }
        if (p == '/api/addons') {
          return _json({
            'installed': <Object?>[],
            'available': <Object?>[],
            'default_index_url': 'https://d/index.json',
            'allow_scripts': false,
          });
        }
        if (p == '/api/addons/refresh') {
          return _json({'status': 'ok', 'count': 3, 'errors': <Object?>[]});
        }
        if (p == '/api/addons/update-all') {
          return _json({'status': 'ok', 'updated': <Object?>[], 'failed': <Object?>[]});
        }
        if (p.startsWith('/api/addons/sources/credential')) {
          return _json({'source_credentials': <String, Object?>{}});
        }
        if (p.startsWith('/api/content/packs')) {
          return _json({
            'packs': [
              {
                'pack_id': 'srd',
                'name': 'SRD',
                'version': '1',
                'schema_id': 'dnd5e',
                'entry_count': 400,
              },
            ],
          });
        }
        return _json({'status': 'ok'});
      }),
    );
    expect((await client.genres()).single.name, 'Horror');
    await client.addGenre('Weird', parentId: 'g');
    expect((await client.lookupValues('system-families')).single.name, 'PbtA');
    expect(await client.lookupValues('parent-systems'), isEmpty);
    expect(await client.lookupValues('licenses'), isEmpty);
    await client.addLookupValue('licenses', 'OGL');
    expect((await client.diceMaterials()).single.group, 'Dice');
    await client.addDiceMaterial('Tarot', 'Cards');
    expect((await client.removeLookupValue('genres', 'g', force: true)).removedUsage, 3);
    expect((await client.sidecarSettings()).formats, ['opf']);
    await client.saveSidecarSettings(const SidecarSettings(formats: ['opf', 'nfo'], covers: true));
    expect((await client.exportSidecars()).written, 1);
    expect((await client.codexStatus()).enabled, isTrue);
    expect((await client.codexSettings()).syncCollection, isTrue);
    await client.saveCodexSettings(const CodexSettingsUpdate(sendHashes: true));
    expect((await client.testCodex()).account?.role, 'editor');
    expect((await client.syncCodexCollection()).books, 2);
    expect((await client.addons()).allowScripts, isFalse);
    expect((await client.refreshAddons()).count, 3);
    await client.updateAllAddons();
    await client.saveAddonSettings(const AddonSettingsUpdate(allowScripts: true));
    await client.installAddon('dtrpg', approveScript: true, indexUrl: 'https://d/index.json');
    await client.installAddon('plain');
    await client.setAddonEnabled('dtrpg', false);
    await client.removeAddon('dtrpg');
    await client.setSourceCredential('https://private/index.json', 'tok', header: 'PRIVATE-TOKEN');
    await client.clearSourceCredential('https://private/index.json');
    expect((await client.contentPacks()).single.entryCount, 400);
    await client.reloadContentPacks();
    await client.uninstallContentPack('srd');
    expect(sent.map((s) => '${s.$1} ${s.$2}'), [
      'GET /api/genres',
      'POST /api/genres',
      'GET /api/system-families',
      'GET /api/parent-systems',
      'GET /api/licenses',
      'POST /api/licenses',
      'GET /api/dice-materials',
      'POST /api/dice-materials',
      'DELETE /api/genres/g?force=true',
      'GET /api/maintenance/sidecars/settings',
      'PUT /api/maintenance/sidecars/settings',
      'POST /api/maintenance/sidecars/export',
      'GET /api/codex/status',
      'GET /api/codex/settings',
      'PUT /api/codex/settings',
      'POST /api/codex/test',
      'POST /api/codex/collection/sync',
      'GET /api/addons',
      'POST /api/addons/refresh',
      'POST /api/addons/update-all',
      'PATCH /api/addons/settings',
      'POST /api/addons/dtrpg/install',
      'POST /api/addons/plain/install',
      'PATCH /api/addons/dtrpg',
      'DELETE /api/addons/dtrpg',
      'PUT /api/addons/sources/credential',
      'DELETE /api/addons/sources/credential?url=https%3A%2F%2Fprivate%2Findex.json',
      'GET /api/content/packs',
      'POST /api/content/packs/reload',
      'DELETE /api/rulesets/packs/srd',
    ]);
    Object? body(String call) => sent.firstWhere((s) => '${s.$1} ${s.$2}' == call).$3;
    expect(body('POST /api/genres'), {'name': 'Weird', 'parent_id': 'g'});
    expect(body('POST /api/licenses'), {'name': 'OGL'});
    expect(body('POST /api/dice-materials'), {'name': 'Tarot', 'group': 'Cards'});
    expect(body('PUT /api/maintenance/sidecars/settings'), {
      'covers': true,
      'formats': ['opf', 'nfo'],
      'overwrite_foreign': false,
    });
    expect(body('PUT /api/codex/settings'), {'send_hashes': true});
    expect(body('PATCH /api/addons/settings'), {'allow_scripts': true});
    expect(body('POST /api/addons/dtrpg/install'), {
      'approve_script': true,
      'index_url': 'https://d/index.json',
    });
    expect(body('POST /api/addons/plain/install'), {'approve_script': false});
    expect(body('PATCH /api/addons/dtrpg'), {'enabled': false});
    expect(body('PUT /api/addons/sources/credential'), {
      'url': 'https://private/index.json',
      'token': 'tok',
      'header': 'PRIVATE-TOKEN',
    });
  });
}

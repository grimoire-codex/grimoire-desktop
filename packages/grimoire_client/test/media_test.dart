import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

MapDetailResponse _map(Map<String, Object?> extra) => MapDetailResponse.fromJson({
  'id': 'm1',
  'filename': 'keep.png',
  'relative_path': 'maps/Keep/keep.png',
  'folder_path': 'Keep',
  'folder_tags': [],
  'tags': [],
  'is_missing': false,
  'is_archive': false,
  'is_pdf': false,
  ...extra,
});

void main() {
  group('filter', () {
    test('sends what is set, and only lists take an order', () {
      expect(const MediaFilter().toQuery(), {'sort': 'name', 'order': 'asc'});
      final f = MediaFilter(
        query: ' cave ',
        tags: const {'Dungeon', 'Night'},
        addedSince: DateTime.utc(2026, 12, 14),
        sort: 'size',
        order: 'desc',
      );
      final q = f.toQuery();
      expect(q['q'], 'cave');
      expect(jsonDecode(q['tags']!), unorderedEquals(['Dungeon', 'Night']));
      expect(q['added_since'], '2026-12-14T00:00:00.000Z');
      expect(q['sort'], 'size');
      expect(f.toQuery(sorted: false).containsKey('sort'), isFalse);
      expect(f.isFiltered, isTrue);
      expect(const MediaFilter(sort: 'size').isFiltered, isFalse);
    });

    test('compares by value, tags in any order', () {
      expect(const MediaFilter(tags: {'a', 'b'}), const MediaFilter(tags: {'b', 'a'}));
      expect(const MediaFilter(), isNot(const MediaFilter(order: 'desc')));
      final f = const MediaFilter(query: 'x').copyWith(addedSince: () => DateTime(2026));
      expect(f.addedSince, DateTime(2026));
      expect(f.copyWith(addedSince: () => null).addedSince, isNull);
      expect(f.copyWith(sort: 'size').query, 'x');
    });
  });

  group('folders', () {
    const groups = [
      FolderGroup(path: '', count: 2),
      FolderGroup(path: 'Tom Cartos/Caverns', count: 5),
      FolderGroup(path: 'Tom Cartos', count: 1),
      FolderGroup(path: 'Tom Cartos/Caverns/Deep', count: 3),
      FolderGroup(path: 'books/D&D 5e/Maps', count: 4),
      FolderGroup(path: 'alpha', count: 7),
    ];

    test('the collection: its own items, and folders by name with every depth counted', () {
      final level = galleryLevel(groups, '');
      expect(level.own, 2);
      expect([for (final f in level.folders) f.name], ['alpha', 'books', 'Tom Cartos']);
      final tom = level.folders.last;
      expect(tom.path, 'Tom Cartos');
      expect(tom.count, 9);
      expect([for (final g in tom.groups) g.label], ['', 'Caverns', 'Caverns/Deep']);
      expect(
        [for (final g in tom.groups) g.path],
        ['Tom Cartos', 'Tom Cartos/Caverns', 'Tom Cartos/Caverns/Deep'],
      );
    });

    test('a folder: its own items and the folders inside it', () {
      final level = galleryLevel(groups, 'Tom Cartos');
      expect(level.own, 1);
      expect(level.folders.single.name, 'Caverns');
      expect(level.folders.single.count, 8);
      expect([for (final g in level.folders.single.groups) g.label], ['', 'Deep']);
      final deep = galleryLevel(groups, 'Tom Cartos/Caverns/Deep');
      expect(deep.own, 3);
      expect(deep.folders, isEmpty);
      // A name that only starts the same is another folder.
      expect(galleryLevel(groups, 'alp').folders, isEmpty);
    });

    test('a trail, and tags passed down from every folder above', () {
      expect(folderTrail(''), isEmpty);
      expect(folderTrail('A/B/C'), [
        (name: 'A', path: 'A'),
        (name: 'B', path: 'A/B'),
        (name: 'C', path: 'A/B/C'),
      ]);
      expect(
        inheritedFolderTags('A/B', {
          'A': ['Cave', 'Night'],
          'A/B': ['Water', 'cave'],
          'B': ['Other'],
        }),
        ['Water', 'cave', 'Night'],
      );
    });
  });

  test('sizes and numbers read plainly', () {
    expect(formatFileSize(null), '');
    expect(formatFileSize(512), '512 B');
    expect(formatFileSize(3500), '3.4 KB');
    expect(formatFileSize(12 * 1024 * 1024), '12 MB');
    expect(formatFileSize(1288490189), '1.2 GB');
    expect(plainNumber(140), '140');
    expect(plainNumber(70.0), '70');
    expect(plainNumber(70.456), '70.46');
  });

  group('maps', () {
    test('how each kind of map is shown', () {
      expect(mapKind(_map({})), MapKind.image);
      expect(mapKind(_map({'is_pdf': true})), MapKind.pdf);
      expect(mapKind(_map({'media_kind': 'video'})), MapKind.video);
      expect(mapKind(_map({'media_kind': 'vtt'})), MapKind.vtt);
      expect(mapKind(_map({'is_archive': true, 'is_pdf': true})), MapKind.archive);
    });

    test('grid wording and the not-square warning', () {
      expect(gridSourceLabel('dpi'), 'Derived from DPI');
      expect(gridSourceLabel('manual'), 'Set manually');
      expect(gridWarningText(null), isNull);
      expect(gridWarningText({'cell_x': 'x'}), isNull);
      expect(
        gridWarningText({
          'cell_x': 70,
          'cell_y': 52.5,
          'suggested_width': 20,
          'suggested_height': 15,
        }),
        'These dimensions imply cells of 70 × 52.5 px, which are not square. '
        'If that is not intended, the image suggests 20 × 15 cells.',
      );
    });

    test('versions are named by kind and label, the main one first', () {
      final options = versionOptions(
        id: 'v2',
        filename: 'keep-night.png',
        mainId: 'm1',
        mainFilename: 'keep.png',
        variants: const [
          VariantEntry(id: 'm1', kind: '', filename: 'keep.png'),
          VariantEntry(id: 'v2', kind: 'gridless', label: 'night', filename: 'keep-night.png'),
          VariantEntry(id: 'v3', kind: 'version', filename: 'keep-v3.png'),
          VariantEntry(id: 'v4', kind: 'universal-vtt', label: 'keep.uvtt', filename: 'keep.uvtt'),
        ],
      );
      expect([for (final o in options) o.id], ['m1', 'v2', 'v3', 'v4']);
      expect(
        [for (final o in options) versionName(o)],
        ['Main version', 'Gridless · night', 'keep-v3.png', 'Universal VTT'],
      );
      expect(
        [for (final o in options) versionFilename(o)],
        ['keep.png', 'keep-night.png', '', 'keep.uvtt'],
      );
      expect(versionOptions(id: 'x', filename: 'x.png', variants: const []), isEmpty);
    });

    test('a Universal VTT download is offered for a picture map without one', () {
      expect(canExportUvtt(_map({})), isTrue);
      expect(canExportUvtt(_map({'media_kind': 'vtt'})), isTrue);
      expect(canExportUvtt(_map({'is_pdf': true})), isFalse);
      expect(
        canExportUvtt(
          _map({
            'variants': [
              {'id': 'u', 'kind': 'universal-vtt', 'filename': 'k.uvtt'},
            ],
          }),
        ),
        isFalse,
      );
    });
  });

  group('client', () {
    test('lists, groups, folders, a map and its edits', () async {
      final sent = <http.Request>[];
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          final path = r.url.path;
          if (path == '/api/maps') return _json({'total': 0, 'maps': []});
          if (path == '/api/maps/groups') return _json({'total': 3, 'groups': []});
          if (path == '/api/map-folders') return _json({'folders': []});
          if (path == '/api/tags') return _json({'tags': []});
          if (path == '/api/maps/m1/vtt/data') return _json({'wall_count': 3});
          if (r.method == 'PATCH' && path == '/api/maps/m1') {
            final body = jsonDecode(r.body) as Map;
            return _json({
              'status': 'ok',
              'grid_warning': body['grid_width'] == 7 ? {'cell_x': 1, 'cell_y': 2} : null,
            });
          }
          if (r.method == 'PATCH') return _json({'path': 'A', 'tags': []});
          if (path.endsWith('/page/2') || path.endsWith('/vtt/image')) {
            return http.Response.bytes([1, 2], 200);
          }
          return _json(_map({}).toJson());
        }),
      );
      const filter = MediaFilter(query: 'cave', sort: 'size', order: 'desc');
      await client.maps(filter, folder: '', limit: 60, offset: 120);
      await client.mapGroups(filter);
      await client.mapFolders();
      await client.setMapFolderTags('A/B', ['Cave']);
      expect((await client.map('m1')).filename, 'keep.png');
      expect(await client.updateMap('m1', const MapUpdate(tags: ['x'])), isNull);
      expect(
        await client.updateMap('m1', const MapUpdate(gridWidth: 7, gridHeight: 0, gridPx: 0)),
        {'cell_x': 1, 'cell_y': 2},
      );
      expect(await client.mapPage('m1', 2, width: 3000), [1, 2]);
      expect(await client.mapVttImage('m1'), [1, 2]);
      expect((await client.mapVttData('m1')).wallCount, 3);
      await client.tagsInUse('map');
      expect(
        [
          for (final r in sent)
            '${r.method} ${r.url.path}${r.url.hasQuery ? '?${Uri.decodeQueryComponent(r.url.query)}' : ''}',
        ],
        [
          // An empty folder is the collection's root.
          'GET /api/maps?q=cave&sort=size&order=desc&folder&limit=60&offset=120',
          'GET /api/maps/groups?q=cave',
          'GET /api/map-folders',
          'PATCH /api/map-folders',
          'GET /api/maps/m1',
          'PATCH /api/maps/m1',
          'PATCH /api/maps/m1',
          'GET /api/maps/m1/page/2?width=3000',
          'GET /api/maps/m1/vtt/image',
          'GET /api/maps/m1/vtt/data',
          'GET /api/tags?in_use_by=map',
        ],
      );
      expect(jsonDecode(sent[3].body), {
        'path': 'A/B',
        'tags': ['Cave'],
      });
      expect(jsonDecode(sent[5].body), {
        'tags': ['x'],
      });
      // A grid field sent as 0 is sent, so the server drops the override.
      expect(jsonDecode(sent[6].body), {'grid_width': 7, 'grid_height': 0, 'grid_px': 0});
    });

    test('tokens: lists, groups, folders with frames, a token and its edits', () async {
      final sent = <http.Request>[];
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          final path = r.url.path;
          if (path == '/api/tokens') {
            return _json({
              'total': 1,
              'tokens': [
                {
                  'id': 't1',
                  'filename': 'orc.png',
                  'relative_path': 'tokens/Monsters/orc.png',
                  'tags': [],
                  'is_explicit': true,
                  'is_missing': false,
                  'is_archive': false,
                  'is_video': true,
                },
              ],
            });
          }
          if (path == '/api/tokens/groups') return _json({'total': 1, 'groups': []});
          if (path == '/api/token-folders' && r.method == 'GET') {
            return _json({
              'folders': [
                {
                  'path': 'Monsters',
                  'tags': ['Foes'],
                },
              ],
              'frame_folders': ['Frames'],
            });
          }
          if (r.method == 'PATCH') return _json({'status': 'ok', 'path': 'x', 'tags': []});
          if (path.endsWith('/file')) return http.Response.bytes([7], 200);
          return _json({
            'id': 't1',
            'filename': 'orc.png',
            'relative_path': 'tokens/Monsters/orc.png',
            'folder_path': 'Monsters',
            'folder_tags': ['Foes'],
            'tags': [],
            'is_explicit': true,
            'is_missing': false,
            'is_archive': false,
            'pixel_width': 280,
            'pixel_height': 280,
          });
        }),
      );
      final page = await client.tokens(const MediaFilter(), folder: 'Monsters', limit: 60);
      expect(page.tokens.single.isExplicit, isTrue);
      expect(page.tokens.single.isVideo, isTrue);
      await client.tokenGroups(const MediaFilter(query: 'orc'));
      final folders = await client.tokenFolders();
      expect(folders.frameFolders, ['Frames']);
      expect(folders.folders.single.tags, ['Foes']);
      await client.setTokenFolderTags('Monsters', ['Foes', 'Big']);
      final t = await client.token('t1');
      expect([t.folderPath, t.pixelWidth], ['Monsters', 280]);
      await client.updateToken('t1', const TokenUpdate(isExplicit: false));
      expect(await client.tokenImage('t1'), [7]);
      expect(
        [
          for (final r in sent)
            '${r.method} ${r.url.path}${r.url.hasQuery ? '?${Uri.decodeQueryComponent(r.url.query)}' : ''}',
        ],
        [
          'GET /api/tokens?sort=name&order=asc&folder=Monsters&limit=60&offset=0',
          'GET /api/tokens/groups?q=orc',
          'GET /api/token-folders',
          'PATCH /api/token-folders',
          'GET /api/tokens/t1',
          'PATCH /api/tokens/t1',
          'GET /api/tokens/t1/file',
        ],
      );
      expect(jsonDecode(sent[3].body), {
        'path': 'Monsters',
        'tags': ['Foes', 'Big'],
      });
      expect(jsonDecode(sent[5].body), {'is_explicit': false});
    });

    test('a streamed download names its file, survives a refresh, and reports a refusal', () async {
      final seen = <String>[];
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'old', refreshToken: 'r'),
        httpClient: MockClient.streaming((r, body) async {
          if (r.url.path == '/api/auth/refresh') {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'token': 'new',
                    'user': {'id': 'u'},
                  }),
                ),
              ),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          seen.add('${r.url.path}?${r.url.query} ${r.headers['Authorization']}');
          if (r.headers['Authorization'] != 'Bearer new') {
            return http.StreamedResponse(Stream.value(utf8.encode('{"detail":"expired"}')), 401);
          }
          if (r.url.path.endsWith('/missing/file')) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"detail":"File missing"}')),
              404,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.StreamedResponse(
            Stream.fromIterable([
              [1, 2],
              [3],
            ]),
            200,
            contentLength: 3,
            headers: {'content-disposition': 'attachment; filename="Tom Cartos.zip"'},
          );
        }),
      );
      final zip = await client.streamFolderArchive('map_folder', 'Tom Cartos');
      expect(zip.filename, 'Tom Cartos.zip');
      expect(zip.length, 3);
      expect(await zip.bytes.expand((b) => b).toList(), [1, 2, 3]);
      await (await client.streamMediaFile('map', 'm1')).bytes.drain<void>();
      await (await client.streamMapUvtt('m1')).bytes.drain<void>();
      await expectLater(
        client.streamMediaFile('map', 'missing'),
        throwsA(
          isA<GrimoireException>()
              .having((e) => e.statusCode, 'status', 404)
              .having((e) => e.message, 'message', 'File missing'),
        ),
      );
      expect(seen, [
        '/api/downloads/archive?type=map_folder&folder=Tom+Cartos&fmt=zip Bearer old',
        '/api/downloads/archive?type=map_folder&folder=Tom+Cartos&fmt=zip Bearer new',
        '/api/maps/m1/file? Bearer new',
        '/api/maps/m1/export.uvtt? Bearer new',
        '/api/maps/missing/file? Bearer new',
      ]);
    });
  });
}

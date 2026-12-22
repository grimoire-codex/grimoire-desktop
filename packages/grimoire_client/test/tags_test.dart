import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('favorites as described, and a tag: pages, folders, rename, delete, archives', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add(
          '${r.method} ${Uri.decodeFull(r.url.toString().replaceFirst('https://g.example', ''))} ${r.body}'
              .trim(),
        );
        final Object body = switch (r.url.path) {
          '/api/favorites' => {
            'favorites': [
              {'item_type': 'book', 'item_id': 'b'},
            ],
            'items': [
              {'item_type': 'book', 'item_id': 'b', 'title': 'B'},
              'not a map',
            ],
          },
          '/api/tags/sci-fi/items' => {
            'internal': 'sci-fi',
            'display': 'Sci-fi',
            'category': 'shared',
            'counts': {'book': 2},
            'folders': [
              {'key': 'k', 'path': 'maps/Space', 'count': 1, 'resource_type': 'map'},
            ],
            'items': [],
            'total': 2,
          },
          '/api/tags/sci-fi/folder-items' => {'items': [], 'total': 0},
          '/api/tags/sci-fi' when r.method == 'PATCH' => {
            'display': 'Science',
            'internal': 'science',
          },
          _ => {},
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    expect((await client.favoriteItems()).single['title'], 'B');
    final d = await client.tagItems('sci-fi', limit: 0);
    expect(d.counts['book'], 2);
    expect(d.folders.single.resourceType, 'map');
    await client.tagItems('sci-fi', resourceType: 'book', offset: 60);
    await client.tagFolderItems('sci-fi', 'map', 'maps/Space');
    expect((await client.renameTag('sci-fi', 'Science')).internal, 'science');
    await client.deleteTag('science');
    await client.streamTagArchive(
      'tag_folder',
      'sci-fi',
      resourceType: 'map',
      folder: 'maps/Space',
    );
    expect(sent, [
      'GET /api/favorites',
      'GET /api/tags/sci-fi/items?limit=0&offset=0',
      'GET /api/tags/sci-fi/items?resource_type=book&limit=60&offset=60',
      'GET /api/tags/sci-fi/folder-items?resource_type=map&folder=maps/Space&limit=60&offset=0',
      'PATCH /api/tags/sci-fi {"display":"Science"}',
      'DELETE /api/tags/science',
      'GET /api/downloads/archive?type=tag_folder&tag=sci-fi&resource_type=map&folder=maps/Space&fmt=zip',
    ]);
  });
}

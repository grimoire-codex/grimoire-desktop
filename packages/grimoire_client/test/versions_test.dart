import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('version and shelf-link calls: what is sent', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add('${r.method} ${r.url.path} ${r.body}'.trim());
        final Object body = r.url.path.contains('/systems')
            ? [
                {'id': 's2', 'name': 'Alien', 'category': 'adventure', 'game_type': 'ttrpg'},
              ]
            : {'status': 'ok'};
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    await client.describeVersion('book', 'v1', 'spreads', 'v2');
    await client.promoteVersion('book', newMainId: 'v1', oldMainId: 'm', kind: 'single-page');
    await client.unlinkVersions('book', ['v1']);
    await client.deleteVersion('book', 'v1', deleteFile: true);
    expect((await client.bookSystems('b')).single.category, 'adventure');
    await client.addBookSystem('b', 's2');
    await client.addBookSystem('b', 's2', category: 'adventure');
    await client.setBookSystemCategory('b', 's2', null);
    await client.removeBookSystem('b', 's2');
    expect(sent, [
      'POST /api/duplicates/describe {"resource_type":"book","id":"v1","kind":"spreads","label":"v2"}',
      'POST /api/duplicates/promote {"resource_type":"book","new_parent_id":"v1","old_parent_id":"m","kind":"single-page","label":""}',
      'POST /api/duplicates/unlink {"resource_type":"book","ids":["v1"]}',
      'DELETE /api/duplicates/items/book/v1 {"delete_file":true}',
      'GET /api/books/b/systems',
      'POST /api/books/b/systems {"system_id":"s2"}',
      'POST /api/books/b/systems {"system_id":"s2","category":"adventure"}',
      'PATCH /api/books/b/systems/s2 {"category":null}',
      'DELETE /api/books/b/systems/s2',
    ]);
  });
}

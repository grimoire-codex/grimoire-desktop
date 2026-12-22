import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('bulk tags and bulk saves: what is sent, what comes back', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add('${r.method} ${r.url.path} ${r.body}');
        return http.Response(
          jsonEncode({
            'updated': ['a'],
            'errors': [
              {'id': 'b', 'detail': 'Read-only'},
            ],
            'tags': {},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final tagged = await client.bulkAddTags('systems', ['a', 'b'], ['x']);
    expect(tagged.updated, ['a']);
    expect(tagged.errors.single.detail, 'Read-only');
    final saved = await client.bulkUpdate('books', [
      {'id': 'a', 'year': 2018},
    ]);
    expect(saved.errors.single.id, 'b');
    expect(sent, [
      'POST /api/systems/bulk/tags {"ids":["a","b"],"tags":["x"]}',
      'POST /api/books/bulk {"items":[{"id":"a","year":2018}]}',
    ]);
  });
}

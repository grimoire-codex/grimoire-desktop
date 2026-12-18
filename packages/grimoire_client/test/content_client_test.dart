import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

void main() {
  late List<http.Request> sent;
  late GrimoireClient client;

  setUp(() {
    sent = [];
    client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        sent.add(r);
        if (r.url.path.endsWith('/resolve')) {
          return _json({
            'entries': {
              'fireball': {
                'entry_id': 'fireball',
                'name': 'Fireball',
                'data': {'level': 3},
              },
              'gone': {'entry_id': 'gone', 'name': 'gone', 'missing': true},
            },
          });
        }
        return _json({
          'entries': [
            {
              'entry_id': 'fireball',
              'source': 'srd',
              'name': 'Fireball',
              'content_type': 'spell',
              'data': {'level': 3, 'school': 'Evocation'},
              'display': 'Level 3 evocation',
            },
          ],
          'total': 1,
          'page': 2,
          'page_size': 50,
          'filters_available': {
            'level': [
              {'value': 3, 'count': 1},
            ],
          },
          'filters_without_parent': {'school': true},
        });
      }),
    );
  });

  test('browsing sends search, page and bracketed filters, and drops empty ones', () async {
    final page = await client.browseContent(
      'dnd 5e',
      'spell',
      search: '  fire ',
      page: 2,
      filters: {'level': '3', 'school': ''},
    );
    final url = sent.single.url;
    expect(url.path, '/api/content/dnd%205e/spell');
    expect(url.queryParameters, {'search': 'fire', 'page': '2', 'filter[level]': '3'});
    expect(page.entries.single.display, 'Level 3 evocation');
    expect(page.entries.single.data, {'level': 3, 'school': 'Evocation'});
    expect(page.filtersAvailable!['level']!.single.value, 3);
    expect(page.filtersWithoutParent, {'school': true});
  });

  test('an empty search is left out, so the type sorts by its default', () async {
    await client.browseContent('dnd', 'spell');
    expect(sent.single.url.queryParameters, {'page': '1'});
  });

  test('resolving asks for every id at once and marks what is missing', () async {
    final resolved = await client.resolveContent('dnd', ['fireball', 'gone']);
    expect(sent.single.url.queryParameters, {'ids': 'fireball,gone'});
    expect(resolved.entries['fireball']!.data, {'level': 3});
    expect(resolved.entries['gone']!.missing, isTrue);
  });
}

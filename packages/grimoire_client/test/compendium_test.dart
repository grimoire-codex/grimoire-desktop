import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('compendium calls: summary, a filtered page, an entry, search, links', () async {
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
          '/api/systems/s1/compendium/search' => {
            'results': [
              {'content_type': 'spell', 'entry_id': 'f', 'name': 'Fireball', 'type_label': 'Spell'},
            ],
          },
          '/api/systems/s1/compendium/spell' => {
            'content_type': {'name': 'spell', 'label': 'Spell'},
            'entries': [],
            'filters_available': {
              'school': [
                {'value': 'Evocation', 'count': 2},
              ],
            },
            'total': 0,
            'page': 2,
            'page_size': 50,
          },
          '/api/systems/s1/compendium/spell/fireball' => {
            'entry_id': 'fireball',
            'name': 'Fireball',
            'content_type': 'spell',
            'type_definition': {'name': 'spell'},
          },
          _ => {'system_id': 's1', 'can_edit': true},
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    final summary = await client.compendium('s1');
    expect(summary.canEdit, isTrue);
    expect(summary.contentTypes, isNull, reason: 'the view reads a missing list as empty');
    final page = await client.compendiumBrowse(
      's1',
      'spell',
      search: ' fire ',
      page: 2,
      filters: {'school': 'Evocation', 'level': ''},
    );
    expect(page.filtersAvailable!['school']!.single.count, 2);
    expect(
      (await client.compendiumEntry('s1', 'spell', 'fireball', origin: 'pack:srd')).name,
      'Fireball',
    );
    expect((await client.compendiumSearch('s1', 'fire')).single.typeLabel, 'Spell');
    await client.setCompendiumLinks('s1', packIds: ['srd']);
    await client.setCompendiumLinks('s1', sheetIds: ['dnd5e']);
    expect(sent, [
      'GET /api/systems/s1/compendium',
      'GET /api/systems/s1/compendium/spell?search=fire&page=2&page_size=50&filter[school]=Evocation',
      'GET /api/systems/s1/compendium/spell/fireball?origin=pack:srd',
      'GET /api/systems/s1/compendium/search?q=fire&limit=50',
      'PUT /api/systems/s1/compendium/links {"pack_ids":["srd"]}',
      'PUT /api/systems/s1/compendium/links {"sheet_ids":["dnd5e"]}',
    ]);
  });
}

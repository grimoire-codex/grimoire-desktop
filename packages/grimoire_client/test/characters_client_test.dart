import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _detail = {
  'id': 'c1',
  'name': 'Ilse',
  'schema_ref': 'cairn',
  'data': {'hp': 3},
  'computed': {'slots_used': 2},
  'validators': [
    {'rule': 'hp > 0', 'message': 'Down', 'severity': 'error', 'field': null},
  ],
  'editable': true,
  'owned': true,
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('an update sends only what was given', () async {
    late http.Request sent;
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        sent = r;
        return _json(_detail);
      }),
    );
    final detail = await client.updateCharacter('c1', data: {'hp': 2}, unset: ['hp_max']);
    expect(sent.method, 'PUT');
    expect(sent.url.path, '/api/characters/c1');
    expect(jsonDecode(sent.body), {
      'data': {'hp': 2},
      'unset': ['hp_max'],
    });
    expect(detail.computed, {'slots_used': 2});
    expect(detail.validators!.single.message, 'Down');

    await client.updateCharacter('c1', campaignId: '');
    expect(jsonDecode(sent.body), {'campaign_id': ''}, reason: 'empty leaves the campaign');
  });

  test('create names the sheet and leaves unset options out', () async {
    late http.Request sent;
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient((r) async {
        sent = r;
        return _json(_detail);
      }),
    );
    await client.createCharacter('cairn', name: 'Ilse');
    expect(jsonDecode(sent.body), {'schema_ref': 'cairn', 'name': 'Ilse'});
  });

  test('a portrait uploads as a multipart file, and survives a token refresh', () async {
    final seen = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'old', refreshToken: 'r'),
      httpClient: MockClient((r) async {
        if (r.url.path == '/api/auth/refresh') {
          return _json({
            'token': 'new',
            'user': {'id': 'u', 'username': 'gm'},
          });
        }
        seen.add('${r.headers['Authorization']} ${r.headers['content-type']?.split(';').first}');
        if (r.headers['Authorization'] != 'Bearer new') return _json({'detail': 'expired'}, 401);
        final body = latin1.decode(r.bodyBytes); // the part is binary
        expect(body, contains('filename="me.png"'));
        expect(body, contains('content-type: image/png'));
        expect(body, contains('name="file"'));
        return _json({'portrait_path': 'c1.png', 'portrait_version': 7});
      }),
    );
    final result = await client.uploadCharacterPortrait(
      'c1',
      const Upload([137, 80, 78, 71], filename: 'me.png', contentType: 'image/png'),
    );
    expect(result.portraitVersion, 7);
    expect(seen, ['Bearer old multipart/form-data', 'Bearer new multipart/form-data']);
  });

  test('the sheet document comes back as JSON', () async {
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 'a'),
      httpClient: MockClient(
        (_) async => _json({
          'id': 's',
          'schema_id': 'cairn',
          'name': 'Cairn',
          'document': {
            'fields': {
              'hp': {'type': 'number'},
            },
            'layout_ast': [
              {
                'tag': 'g-field',
                'attrs': {'name': 'hp'},
                'children': [],
              },
            ],
          },
        }),
      ),
    );
    final schema = await client.characterSchema('cairn');
    expect((schema.document!['layout_ast']! as List).single, containsPair('tag', 'g-field'));
  });
}

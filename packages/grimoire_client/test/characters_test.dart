import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

const _character = {'id': 'c1', 'name': 'Ash', 'schema_ref': 'dnd5e'};

ImporterSummary _importer(
  String id, {
  bool url = false,
  List<Map<String, Object?>> inputs = const [],
  bool sheetInstalled = true,
  String scope = 'server',
}) => ImporterSummary.fromJson({
  'id': id,
  'name': id,
  'sheet': 'pf2e',
  'sheet_name': 'Pathfinder 2e',
  'sheet_installed': sheetInstalled,
  'extensions': ['.json'],
  'accepts_files': true,
  'accepts_url': url,
  'inputs': inputs,
  'scope': scope,
});

void main() {
  group('client', () {
    late List<http.Request> sent;
    late GrimoireClient client;
    late http.Response Function(http.Request) answer;

    setUp(() {
      sent = [];
      answer = (_) => _json(_character);
      client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          return answer(r);
        }),
      );
    });

    test('campaigns reads the bare list and asks for archived ones only when told', () async {
      answer = (_) => _json([
        {'id': 'k1', 'name': 'Tomb', 'invitation_status': null},
        {'id': 'k2', 'name': 'Isle', 'invitation_status': 'invited'},
      ]);
      final list = await client.campaigns();
      expect(list.map((c) => c.name), ['Tomb', 'Isle']);
      expect(sent.last.url.path, '/api/campaigns');
      expect(sent.last.url.queryParameters, isEmpty);
      await client.campaigns(includeArchived: true);
      expect(sent.last.url.queryParameters, {'include_archived': 'true'});
    });

    test('transfer posts the recipient', () async {
      final detail = await client.transferCharacter('c 1', 'u2');
      expect(detail.name, 'Ash');
      expect(sent.last.method, 'POST');
      expect(sent.last.url.path, '/api/characters/c%201/transfer');
      expect(jsonDecode(sent.last.body), {'user_id': 'u2'});
    });

    test('a Grimoire import wraps the payload', () async {
      await client.importCharacter({'schema_id': 'dnd5e'});
      expect(sent.last.url.path, '/api/characters/import');
      expect(jsonDecode(sent.last.body), {
        'payload': {'schema_id': 'dnd5e'},
        'import_entries': true,
      });
    });

    test('an external import sends only what is given', () async {
      answer = (_) => _json({
        ..._character,
        'importer_id': 'pb',
        'importer_name': 'Pathbuilder',
        'unmatched': ['Weird Feat'],
      });
      final made = await client.importExternalCharacter(url: 'https://pathbuilder2e.com/x');
      expect(made.importerName, 'Pathbuilder');
      expect(made.unmatched, ['Weird Feat']);
      expect(jsonDecode(sent.last.body), {'url': 'https://pathbuilder2e.com/x'});

      await client.importExternalCharacter(
        text: '{}',
        filename: 'a.json',
        importerId: 'pb',
        campaignId: 'k1',
        inputs: {'key': 'secret'},
      );
      expect(jsonDecode(sent.last.body), {
        'text': '{}',
        'filename': 'a.json',
        'importer_id': 'pb',
        'campaign_id': 'k1',
        'inputs': {'key': 'secret'},
      });
    });

    test('importers: list, install for yourself, remove, install for everyone', () async {
      answer = (r) => switch (r.url.path) {
        '/api/characters/importers' => _json({
          'importers': [
            {'id': 'pb', 'name': 'Pathbuilder', 'sheet': 'pf2e', 'accepts_url': true},
          ],
          'available': [
            {'id': 'fs', 'name': 'Forge Steel', 'install_as': 'user'},
          ],
          'downloads_enabled': true,
        }),
        _ => _json({'id': 'fs', 'name': 'Forge Steel', 'version': '1.0'}),
      };
      final listing = await client.characterImporters();
      expect(listing.importers.single.acceptsUrl, isTrue);
      expect(listing.available!.single.installAs, 'user');

      final installed = await client.installCharacterImporter('fs');
      expect(installed.version, '1.0');
      expect(sent.last.url.path, '/api/characters/importers/fs/install');

      await client.removeCharacterImporter('fs');
      expect(sent.last.method, 'DELETE');
      expect(sent.last.url.path, '/api/characters/importers/fs');

      await client.installAddon('fs', indexUrl: 'https://repo.example/index.json');
      expect(sent.last.url.path, '/api/addons/fs/install');
      expect(jsonDecode(sent.last.body), {
        'approve_script': false,
        'index_url': 'https://repo.example/index.json',
      });
    });

    test('an error whose detail is an object keeps it, and its message reads', () async {
      answer = (_) => _json({
        'detail': {
          'message': 'Pathbuilder: fill in API key',
          'importer_id': 'pb',
          'needs_input': ['key'],
        },
      }, 400);
      try {
        await client.importExternalCharacter(url: 'https://x.example');
        fail('should throw');
      } on GrimoireException catch (e) {
        expect(e.message, 'Pathbuilder: fill in API key');
        expect(e.detail?['importer_id'], 'pb');
        final needed = neededInputs(e)!;
        expect(needed.importerId, 'pb');
        expect(needed.keys, ['key']);
      }
    });

    test('a plain error has no detail and asks for nothing', () async {
      answer = (_) => _json({'detail': 'No installed importer recognises this file'}, 400);
      try {
        await client.importExternalCharacter(text: 'x', filename: 'x.txt');
        fail('should throw');
      } on GrimoireException catch (e) {
        expect(e.message, 'No installed importer recognises this file');
        expect(e.detail, isNull);
        expect(neededInputs(e), isNull);
      }
    });
  });

  group('status', () {
    test('labels, with anything unknown reading as active', () {
      expect(characterStatuses, ['active', 'retired', 'dead']);
      expect(statusLabel('dead'), 'Dead');
      expect(statusLabel('retired'), 'Retired');
      expect(statusLabel(null), 'Active');
      expect(statusLabel('vanished'), 'Active');
      expect(isActiveStatus(null), isTrue);
      expect(isActiveStatus(''), isTrue);
      expect(isActiveStatus('dead'), isFalse);
    });
  });

  group('campaigns', () {
    final tomb = CampaignOut.fromJson({'id': 'k1', 'name': 'Tomb'});
    final isle = CampaignOut.fromJson({'id': 'k2', 'name': 'Isle', 'invitation_status': 'invited'});
    final joined = CampaignOut.fromJson({
      'id': 'k3',
      'name': 'Keep',
      'invitation_status': 'accepted',
    });

    test('invitations not yet answered are left out', () {
      expect(placeableCampaigns([tomb, isle, joined]).map((c) => c.id), ['k1', 'k3']);
    });

    test("the character's own campaign is offered even when the list leaves it out", () {
      expect(campaignOptions([tomb], currentId: 'k1', currentName: 'Tomb'), [
        (id: 'k1', name: 'Tomb'),
      ]);
      expect(campaignOptions([tomb], currentId: 'old', currentName: 'Archived'), [
        (id: 'k1', name: 'Tomb'),
        (id: 'old', name: 'Archived'),
      ]);
      expect(campaignOptions([], currentId: 'old'), [(id: 'old', name: '…')]);
      expect(campaignOptions([tomb], currentId: ''), [(id: 'k1', name: 'Tomb')]);
    });
  });

  group('safeLink', () {
    test('only absolute http(s) links', () {
      expect(safeLink(' https://pathbuilder2e.com/ '), 'https://pathbuilder2e.com/');
      expect(safeLink('http://x.example/a'), 'http://x.example/a');
      expect(safeLink('javascript:alert(1)'), isNull);
      expect(safeLink('ftp://x.example'), isNull);
      expect(safeLink('/relative'), isNull);
      expect(safeLink(''), isNull);
      expect(safeLink(null), isNull);
      expect(safeLink(42), isNull);
    });
  });

  group('reading an import', () {
    final pb = _importer('pb', url: true);
    final fs = _importer('fs');

    test('a Grimoire export names its schema', () {
      expect(isGrimoireExport({'schema_id': 'dnd5e'}), isTrue);
      expect(isGrimoireExport({'schema_id': 3}), isFalse);
      expect(isGrimoireExport([1]), isFalse);
      expect(isGrimoireExport(null), isFalse);
    });

    test('which files go to Grimoire', () {
      final export = {'schema_id': 'dnd5e'};
      final other = {'build': {}};
      // Chosen outright, even for a file that is not one.
      expect(readsAsGrimoire(importGrimoire, [pb], other), isTrue);
      // Automatic: by the file's shape.
      expect(readsAsGrimoire(importAuto, [pb], export), isTrue);
      expect(readsAsGrimoire(importAuto, [pb], other), isFalse);
      // Nothing else could read it.
      expect(readsAsGrimoire(importAuto, [], other), isTrue);
      // Still loading the list: go by the file.
      expect(readsAsGrimoire(importAuto, null, other), isFalse);
      // An importer chosen reads it, whatever it looks like.
      expect(readsAsGrimoire('pb', [pb], export), isFalse);
    });

    test('links are offered when the chosen importer, or any on automatic, takes them', () {
      expect(acceptsLinks(importAuto, [pb, fs]), isTrue);
      expect(acceptsLinks(importAuto, [fs]), isFalse);
      expect(acceptsLinks('fs', [pb, fs]), isFalse);
      expect(acceptsLinks('pb', [pb, fs]), isTrue);
      expect(acceptsLinks(importGrimoire, [pb]), isTrue);
    });

    test('only the inputs the importer declares are sent, trimmed and filled in', () {
      final keyed = _importer(
        'pb',
        inputs: [
          {'key': 'key', 'label': 'API key', 'secret': true},
          {'key': 'region', 'label': 'Region'},
        ],
      );
      expect(importInputs('pb', [keyed], {'key': ' abc ', 'region': '  ', 'other': 'x'}), {
        'key': 'abc',
      });
      expect(importInputs('missing', [keyed], {'key': 'abc'}), isEmpty);
    });

    test("an importer's summary line", () {
      expect(
        importerSummary(_importer('pb', url: true)),
        '.json · links · builds on Pathfinder 2e',
      );
      expect(
        importerSummary(_importer('fs', sheetInstalled: false, scope: 'user')),
        '.json · installs the pf2e sheet on first use · installed for you',
      );
    });
  });
}

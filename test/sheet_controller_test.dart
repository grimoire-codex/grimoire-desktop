import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/characters/sheet_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A server holding one Cairn character, merging PUTs the way Grimoire does
/// (per top-level key, `unset` removes), and recording each body.
class _Server {
  _Server() : document = _load('cairn')['document']! as Json;

  static Json _load(String id) =>
      jsonDecode(File('test/fixtures/sheets/$id.json').readAsStringSync()) as Json;

  final Json document;
  Json data = {'hp': 3};
  final puts = <Json>[];

  /// Answers to hold back or fail, consumed in order by PUTs.
  final pending = <FutureOr<http.Response> Function()>[];

  Json get detail => {
    'id': 'c1',
    'name': 'Ilse',
    'schema_ref': 'cairn',
    'schema_name': 'Cairn',
    'data': data,
    'editable': true,
    'owned': true,
  };

  Future<http.Response> handle(http.Request r) async {
    if (r.url.path == '/api/characters/schemas/cairn') {
      return _json({'schema_id': 'cairn', 'document': document});
    }
    if (r.method == 'PUT') {
      final body = jsonDecode(r.body) as Json;
      puts.add(body);
      if (pending.isNotEmpty) {
        final answer = await pending.removeAt(0)();
        if (answer.statusCode != 200) return answer;
      }
      data = {...data, ...?(body['data'] as Json?)};
      for (final k in (body['unset'] as List?) ?? const []) {
        data.remove(k);
      }
      return _json(detail);
    }
    return _json(detail);
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

void main() {
  late _Server server;
  late SheetController c;

  setUp(() {
    server = _Server();
    c = SheetController(
      client: GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 't'),
        httpClient: MockClient(server.handle),
      ),
      characterId: 'c1',
    );
  });

  test('loads the character and its sheet, and works it out', () async {
    await c.load();
    expect(c.detail!.name, 'Ilse');
    expect(c.fields, contains('strength'));
    expect(c.sheet.context['hp'], 3);
    expect(c.sheet.context['strength'], 10, reason: "the sheet's default");
  });

  test('edits inside the pause go out as one per-key patch', () {
    fakeAsync((async) {
      c.load();
      async.flushMicrotasks();
      c.set('strength', 12);
      async.elapse(const Duration(milliseconds: 300));
      c.set('dexterity', 9);
      c.set('strength', 14);
      expect(c.saveState, SaveState.pending);
      async.elapse(const Duration(milliseconds: 599));
      expect(server.puts, isEmpty);
      async.elapse(const Duration(milliseconds: 2));
      async.flushMicrotasks();
      expect(server.puts, [
        {
          'data': {'strength': 14, 'dexterity': 9},
        },
      ]);
      expect(c.saveState, SaveState.saved);
    });
  });

  test('a reset unsets the field so default_from takes over', () {
    fakeAsync((async) {
      c.load();
      async.flushMicrotasks();
      c.reset('hp');
      expect(c.sheet.context['hp'], isNot(3));
      async.elapse(const Duration(seconds: 1));
      expect(server.puts.single, {
        'unset': ['hp'],
      });
      expect(server.data.containsKey('hp'), isFalse);
    });
  });

  test('edits made while a save is out are kept and go next', () {
    fakeAsync((async) {
      final gate = Completer<http.Response>();
      server.pending.add(() => gate.future);
      c.load();
      async.flushMicrotasks();
      c.set('strength', 12);
      async.elapse(const Duration(milliseconds: 700));
      expect(c.saveState, SaveState.saving);
      c.set('willpower', 7);
      gate.complete(http.Response('{}', 200));
      async.flushMicrotasks();
      expect(c.data['willpower'], 7, reason: "the server's answer didn't wipe the newer edit");
      async.elapse(const Duration(seconds: 1));
      expect(server.puts.map((p) => (p['data']! as Json).keys.toList()), [
        ['strength'],
        ['willpower'],
      ]);
      expect(c.saveState, SaveState.saved);
    });
  });

  test('a save that fails offline is retried with the same edits', () {
    fakeAsync((async) {
      server.pending.add(() => throw http.ClientException('offline'));
      c.load();
      async.flushMicrotasks();
      c.set('strength', 12);
      async.elapse(const Duration(milliseconds: 700));
      expect(c.saveState, SaveState.retrying);
      expect(c.saveError, contains("Can't reach"));
      async.elapse(const Duration(seconds: 3));
      expect(server.puts, hasLength(2));
      expect(server.data['strength'], 12);
      expect(c.saveState, SaveState.saved);
    });
  });

  test('a refused save is reported, not retried', () {
    fakeAsync((async) {
      server.pending.add(() => http.Response('{"detail":"Not yours"}', 403));
      c.load();
      async.flushMicrotasks();
      c.set('strength', 12);
      async.elapse(const Duration(seconds: 5));
      expect(c.saveState, SaveState.failed);
      expect(c.saveError, 'Not yours');
      expect(server.puts, hasLength(1));
    });
  });

  test('overrides are sent whole', () {
    fakeAsync((async) {
      c.load();
      async.flushMicrotasks();
      c.setOverride('slots_used', 4);
      c.setOverride('armor_note', 'Plate');
      c.clearOverride('slots_used');
      async.elapse(const Duration(seconds: 1));
      expect(server.puts.single, {
        'data': {
          '_overrides': {'armor_note': 'Plate'},
        },
      });
      expect(c.isOverridden('armor_note'), isTrue);
    });
  });

  test('list edits store the rows as typed, not the derived view', () {
    fakeAsync((async) {
      c.load();
      async.flushMicrotasks();
      c.addRow('inventory');
      c.setCell('inventory', 0, 'name', 'Rope');
      c.addRow('inventory');
      c.moveRow('inventory', 1, -1);
      c.removeRow('inventory', 0);
      async.elapse(const Duration(seconds: 1));
      final rows = (server.puts.single['data']! as Json)['inventory']! as List;
      expect(rows, hasLength(1));
      expect((rows.single as Json)['name'], 'Rope');
      expect((rows.single as Json)['slots'], 1, reason: "the column's default");
    });
  });

  test('closing the sheet sends what is left', () {
    fakeAsync((async) {
      c.load();
      async.flushMicrotasks();
      c.set('strength', 15);
      c.dispose();
      async.flushMicrotasks();
      expect(server.data['strength'], 15);
    });
  });

  test("closing the sheet mid-typing still runs and sends the field's on_change", () {
    fakeAsync((async) {
      final fields = server.document['fields']! as Json;
      fields['strength'] = {
        ...fields['strength']! as Json,
        'on_change': [
          {'set': 'gold', 'to': 'strength * 2'},
        ],
      };
      c.load();
      async.flushMicrotasks();
      c.set('strength', 15);
      async.elapse(const Duration(milliseconds: 100)); // still inside the pause
      c.dispose();
      async.flushMicrotasks();
      expect(server.data['strength'], 15);
      expect(server.data['gold'], 30);
    });
  });
}

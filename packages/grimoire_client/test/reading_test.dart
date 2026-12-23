import 'dart:convert';
import 'dart:io';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _noWait = [Duration.zero, Duration.zero, Duration.zero];

GrimoireClient _client(MockClientHandler handler) => GrimoireClient(
  baseUrl: Uri.parse('https://grimoire.example'),
  credentials: const Credentials(apiKey: 'grim_x'),
  httpClient: MockClient(handler),
  busyDelays: _noWait,
);

http.Response _busy() => http.Response(
  '{"detail": "The server is busy rendering pages; try again shortly"}',
  503,
  headers: {'content-type': 'application/json', 'retry-after': '0'},
);

void main() {
  group('the wait for a busy server', () {
    const backoff = Duration(seconds: 2);

    test('is the longer of Retry-After and the backoff', () {
      expect(busyRetryDelay('1', backoff), backoff);
      expect(busyRetryDelay('5', backoff), const Duration(seconds: 5));
    });

    test('is the backoff without a usable header', () {
      expect(busyRetryDelay(null, backoff), backoff);
      expect(busyRetryDelay('soon', backoff), backoff);
    });

    test('is capped', () {
      expect(busyRetryDelay('86400', backoff), const Duration(seconds: 30));
    });
  });

  group('a page the server is too busy to render', () {
    test('is asked for again until it renders', () async {
      var calls = 0;
      final client = _client((_) async => ++calls < 3 ? _busy() : http.Response.bytes([7], 200));
      expect(await client.pageImage('b1', 3), [7]);
      expect(calls, 3);
    });

    test('fails once every retry is spent', () async {
      var calls = 0;
      final client = _client((_) async {
        calls++;
        return _busy();
      });
      await expectLater(
        client.pageImage('b1', 3),
        throwsA(isA<GrimoireException>().having((e) => e.statusCode, 'status', 503)),
      );
      expect(calls, _noWait.length + 1);
    });

    test('other errors are not retried', () async {
      var calls = 0;
      final client = _client((_) async {
        calls++;
        return http.Response('{"detail": "Failed to render page"}', 500);
      });
      await expectLater(client.pageImage('b1', 3), throwsA(isA<GrimoireException>()));
      expect(calls, 1);
    });
  });

  test('bookmarks are listed, added, renamed and deleted', () async {
    final sent = <List<Object?>>[];
    final client = _client((r) async {
      sent.add([r.method, '${r.url}'.substring(24), r.body.isEmpty ? null : jsonDecode(r.body)]);
      final mark = {'id': 'k1', 'book_id': 'b/1', 'page_number': 12, 'label': 'Panic table'};
      final body = r.method == 'GET' ? [mark] : mark;
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    final marks = await client.bookmarks('b/1');
    expect(marks.single.pageNumber, 12);
    expect(marks.single.label, 'Panic table');
    await client.addBookmark('b/1', 12);
    await client.addBookmark('b/1', 13, label: 'Stress');
    await client.renameBookmark('k1', 'Panic');
    await client.deleteBookmark('k1');
    expect(sent, [
      ['GET', '/api/bookmarks?book_id=b%2F1', null],
      [
        'POST',
        '/api/bookmarks',
        {'book_id': 'b/1', 'page_number': 12},
      ],
      [
        'POST',
        '/api/bookmarks',
        {'book_id': 'b/1', 'page_number': 13, 'label': 'Stress'},
      ],
      [
        'PATCH',
        '/api/bookmarks/k1',
        {'label': 'Panic'},
      ],
      ['DELETE', '/api/bookmarks/k1', null],
    ]);
  });

  test('says after each request whether the server was reached', () async {
    var status = 200;
    var type = 'application/json';
    final reached = <bool>[];
    final client = _client((r) async {
      if (status == 0) throw http.ClientException('Connection refused');
      return http.Response('{}', status, headers: {'content-type': type});
    })..onReached = reached.add;
    await client.health();
    status = 404;
    await expectLater(client.health(), throwsA(isA<GrimoireException>()));
    // Grimoire's own answer about a site it couldn't reach, then a proxy's
    // about Grimoire.
    status = 502;
    await expectLater(client.health(), throwsA(isA<GrimoireException>()));
    type = 'text/html';
    await expectLater(client.health(), throwsA(isA<GrimoireException>()));
    status = 0;
    await expectLater(client.health(), throwsA(isA<GrimoireException>()));
    await expectLater(client.streamBookFile('b'), throwsA(isA<GrimoireException>()));
    expect(reached, [true, true, true, false, false, false]);
  });

  test('https to a server that only speaks http is a failure to reach it', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen(
      (socket) => socket.listen((_) {
        socket.write('HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n');
        socket.close();
      }, onError: (_) {}),
    );
    final reached = <bool>[];
    final client = GrimoireClient(baseUrl: Uri.parse('https://127.0.0.1:${server.port}'))
      ..onReached = reached.add;
    addTearDown(client.close);
    await expectLater(
      client.health(),
      throwsA(
        isA<GrimoireException>().having((e) => (e.isNetwork, e.untrusted), '', (true, false)),
      ),
    );
    expect(reached, [false]);
  });

  test('a certificate that is not trusted says so', () async {
    final client = _client(
      (_) => throw const HandshakeException(
        'Handshake error in client',
        OSError('CERTIFICATE_VERIFY_FAILED: self signed certificate', 1),
      ),
    );
    await expectLater(
      client.health(),
      throwsA(isA<GrimoireException>().having((e) => e.untrusted, 'untrusted', isTrue)),
    );
  });
}

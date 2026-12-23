import 'dart:async';
import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _user = {'id': 'u1', 'username': 'gm', 'role': 'admin'};

http.Response _json(Object body, {int status = 200, Map<String, String>? headers}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json', ...?headers},
);

String _setCookie(String refresh) =>
    'grimoire_session=abc; Path=/; HttpOnly, '
    'grimoire_refresh=$refresh; expires=Wed, 21 Oct 2026 07:28:00 GMT; Max-Age=2592000; '
    'Path=/api/auth; SameSite=strict; HttpOnly';

GrimoireClient _client(
  MockClientHandler handler, {
  Credentials credentials = Credentials.none,
  List<Credentials>? changes,
  String base = 'https://grimoire.example',
}) => GrimoireClient(
  baseUrl: Uri.parse(base),
  credentials: credentials,
  httpClient: MockClient(handler),
  userAgent: 'GrimoireDesktop/test',
  onCredentialsChanged: changes?.add,
);

void main() {
  group('sign-in', () {
    test('login keeps the access token and the refresh cookie', () async {
      final changes = <Credentials>[];
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json(
          {'token': 'access-1', 'user': _user},
          headers: {'set-cookie': _setCookie('refresh-1')},
        );
      }, changes: changes);

      final login = await client.login('gm', 'secret');

      expect(sent.url.toString(), 'https://grimoire.example/api/auth/login');
      expect(jsonDecode(sent.body), {'username': 'gm', 'password': 'secret'});
      expect(sent.headers['User-Agent'], 'GrimoireDesktop/test');
      expect(sent.headers.containsKey('Authorization'), isFalse);
      expect(login.user.username, 'gm');
      expect(client.credentials.accessToken, 'access-1');
      expect(client.credentials.refreshToken, 'refresh-1');
      expect(changes, [client.credentials]);
    });

    test('setup posts to the first-run endpoint', () async {
      late Uri url;
      final client = _client((request) async {
        url = request.url;
        return _json({'token': 't', 'user': _user});
      });
      await client.setup('admin', 'longpassword');
      expect(url.path, '/api/auth/setup');
      expect(client.credentials.accessToken, 't');
      expect(client.credentials.refreshToken, isNull);
    });

    test('a failed login reports the server detail', () async {
      final client = _client(
        (_) async => _json({'detail': 'Invalid username or password'}, status: 401),
      );
      await expectLater(
        client.login('gm', 'wrong'),
        throwsA(
          isA<GrimoireException>()
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)
              .having((e) => e.message, 'message', 'Invalid username or password'),
        ),
      );
      expect(client.credentials.isSignedIn, isFalse);
    });

    test('an API key goes in X-API-Key, never as a bearer token', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json({'id': 'u1', 'username': 'gm'});
      });
      client.useApiKey('  grim_key  ');
      final me = await client.me();
      expect(sent.headers['X-API-Key'], 'grim_key');
      expect(sent.headers.containsKey('Authorization'), isFalse);
      expect(me.username, 'gm');
      expect(client.credentials.usesApiKey, isTrue);
    });
  });

  group('refresh', () {
    const signedIn = Credentials(accessToken: 'old', refreshToken: 'r-old');

    test('a 401 refreshes once with the cookie, then retries', () async {
      final changes = <Credentials>[];
      final calls = <String>[];
      final client = _client(
        (request) async {
          calls.add('${request.url.path} ${request.headers['Authorization'] ?? ''}');
          if (request.url.path == '/api/auth/refresh') {
            expect(request.headers['Cookie'], 'grimoire_refresh=r-old');
            return _json(
              {'token': 'new', 'user': _user},
              headers: {'set-cookie': _setCookie('r-new')},
            );
          }
          if (request.headers['Authorization'] == 'Bearer new') return _json(_user);
          return _json({'detail': 'Token expired'}, status: 401);
        },
        credentials: signedIn,
        changes: changes,
      );

      final me = await client.me();

      expect(me.username, 'gm');
      expect(calls, ['/api/auth/me Bearer old', '/api/auth/refresh ', '/api/auth/me Bearer new']);
      expect(client.credentials, const Credentials(accessToken: 'new', refreshToken: 'r-new'));
      expect(changes, hasLength(1));
    });

    test('parallel 401s share one refresh, so the rotated token is never replayed', () async {
      var refreshes = 0;
      final gate = Completer<void>();
      final client = _client((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshes++;
          await gate.future;
          return _json(
            {'token': 'new', 'user': _user},
            headers: {'set-cookie': _setCookie('r-new')},
          );
        }
        if (request.headers['Authorization'] == 'Bearer new') return _json(_user);
        return _json({'detail': 'expired'}, status: 401);
      }, credentials: signedIn);

      final all = Future.wait([client.me(), client.me(), client.me()]);
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      final results = await all;

      expect(refreshes, 1);
      expect(results.map((r) => r.username), everyElement('gm'));
    });

    test('a 401 that lands after a refresh finished retries without refreshing again', () async {
      var refreshes = 0;
      final slow = Completer<void>();
      final client = _client((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshes++;
          return _json({'token': 'new', 'user': _user});
        }
        final fresh = request.headers['Authorization'] == 'Bearer new';
        if (request.url.path == '/api/search') {
          if (fresh) return _json({'query': 'x', 'total': 0, 'results': []});
          await slow.future;
        } else if (fresh) {
          return _json(_user);
        }
        return _json({'detail': 'expired'}, status: 401);
      }, credentials: signedIn);

      // Both go out with the old token; the search's 401 only arrives after
      // me() has refreshed, and must retry with the new token rather than
      // replay the rotated-away refresh token.
      final searching = client.search('x');
      await client.me();
      expect(refreshes, 1);
      slow.complete();
      expect((await searching).query, 'x');
      expect(refreshes, 1);
    });

    test('a rejected refresh signs out and reports 401', () async {
      final changes = <Credentials>[];
      final client = _client(
        (request) async {
          return _json({'detail': 'Invalid or expired refresh token'}, status: 401);
        },
        credentials: signedIn,
        changes: changes,
      );

      await expectLater(
        client.me(),
        throwsA(isA<GrimoireException>().having((e) => e.isUnauthorized, 'unauthorized', isTrue)),
      );
      expect(client.credentials, Credentials.none);
      expect(changes, [Credentials.none]);
    });

    test('a server that is restarting does not sign anyone out', () async {
      for (final (status, type, unreachable) in [
        (500, 'application/json', false),
        (502, 'text/html', true),
      ]) {
        final client = _client((request) async {
          if (request.url.path == '/api/auth/refresh') {
            return http.Response('{}', status, headers: {'content-type': type});
          }
          return _json({'detail': 'expired'}, status: 401);
        }, credentials: signedIn);
        await expectLater(
          client.me(),
          throwsA(
            isA<GrimoireException>().having((e) => (e.statusCode, e.isUnreachable), 'why', (
              status,
              unreachable,
            )),
          ),
        );
        expect(client.credentials, signedIn);
      }
    });

    test('being offline during a refresh keeps the credentials', () async {
      final client = _client((request) async {
        if (request.url.path == '/api/auth/refresh') {
          throw http.ClientException('Connection refused');
        }
        return _json({'detail': 'expired'}, status: 401);
      }, credentials: signedIn);

      await expectLater(
        client.me(),
        throwsA(isA<GrimoireException>().having((e) => e.isNetwork, 'isNetwork', isTrue)),
      );
      expect(client.credentials, signedIn);
    });

    test('an API key is never refreshed', () async {
      var calls = 0;
      final client = _client((request) async {
        calls++;
        return _json({'detail': 'Invalid API key'}, status: 401);
      }, credentials: const Credentials(apiKey: 'k', refreshToken: 'stale'));
      await expectLater(client.me(), throwsA(isA<GrimoireException>()));
      expect(calls, 1);
      expect(client.credentials, Credentials.none);
    });

    test('a rejected token with nothing to refresh it signs out', () async {
      final changes = <Credentials>[];
      final client = _client(
        (_) async => _json({'detail': 'Token expired'}, status: 401),
        credentials: const Credentials(accessToken: 'stale'),
        changes: changes,
      );
      await expectLater(client.me(), throwsA(isA<GrimoireException>()));
      expect(changes, [Credentials.none]);
    });

    test('a late 401 for credentials since replaced keeps the new ones', () async {
      final gate = Completer<void>();
      final client = _client((request) async {
        if (request.url.path == '/api/auth/login') {
          return _json({'token': 'fresh', 'user': _user});
        }
        await gate.future;
        return _json({'detail': 'expired'}, status: 401);
      }, credentials: const Credentials(accessToken: 'stale'));

      final late = client.me();
      await Future<void>.delayed(Duration.zero);
      await client.login('gm', 'pw');
      gate.complete();
      await expectLater(late, throwsA(isA<GrimoireException>()));
      expect(client.credentials.accessToken, 'fresh');
    });

    test('a 403 leaves the credentials alone', () async {
      final client = _client(
        (_) async => _json({'detail': 'Forbidden'}, status: 403),
        credentials: const Credentials(accessToken: 'a', refreshToken: 'r'),
      );
      await expectLater(client.me(), throwsA(isA<GrimoireException>()));
      expect(client.credentials.accessToken, 'a');
    });
  });

  group('logout', () {
    test('revokes with the refresh cookie and forgets the credentials', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json({'ok': true});
      }, credentials: const Credentials(accessToken: 'a', refreshToken: 'r'));
      await client.logout();
      expect(sent.url.path, '/api/auth/logout');
      expect(sent.headers['Cookie'], 'grimoire_refresh=r');
      expect(client.credentials, Credentials.none);
    });

    test('still signs out locally when the server is unreachable', () async {
      final client = _client(
        (_) async => throw http.ClientException('offline'),
        credentials: const Credentials(accessToken: 'a', refreshToken: 'r'),
      );
      await client.logout();
      expect(client.credentials.isSignedIn, isFalse);
    });
  });

  group('requests', () {
    test('a server under a sub-path keeps it, and null query values are dropped', () async {
      late Uri url;
      final client = _client((request) async {
        url = request.url;
        return _json({'books': [], 'total': 0});
      }, base: 'https://example.org/grimoire');
      await client.systemBooks('sys 1', limit: 20, category: 'Core');
      expect(url.path, '/grimoire/api/systems/sys%201/books');
      expect(url.queryParameters, {'limit': '20', 'offset': '0', 'category': 'Core'});
    });

    test('systems parses a JSON list', () async {
      final client = _client(
        (_) async => _json([
          {'id': 's1', 'name': 'Mothership', 'book_count': 4},
          'not a system',
        ]),
      );
      final systems = await client.systems();
      expect(systems.single.name, 'Mothership');
      expect(systems.single.bookCount, 4);
    });

    test('page images come back as bytes with the width', () async {
      late Uri url;
      final client = _client((request) async {
        url = request.url;
        return http.Response.bytes([1, 2, 3], 200);
      }, credentials: const Credentials(accessToken: 'a'));
      final bytes = await client.pageImage('b1', 3, width: 800);
      expect(bytes, [1, 2, 3]);
      expect(url.path, '/api/books/b1/page/3');
      expect(url.queryParameters, {'width': '800'});
    });

    test('a non-JSON answer says it may not be a Grimoire server', () async {
      final client = _client((_) async => http.Response('<html>hi</html>', 200));
      await expectLater(
        client.health(),
        throwsA(isA<GrimoireException>().having((e) => e.message, 'message', contains('Grimoire'))),
      );
    });

    test('validation errors report their first message', () async {
      final client = _client(
        (_) async => _json({
          'detail': [
            {
              'loc': ['query', 'q'],
              'msg': 'Field required',
            },
          ],
        }, status: 422),
      );
      await expectLater(
        client.search(''),
        throwsA(isA<GrimoireException>().having((e) => e.message, 'message', 'Field required')),
      );
    });

    test('a proxy error page falls back to the status line', () async {
      final client = _client((_) async => http.Response('<h1>Bad Gateway</h1>', 502));
      await expectLater(
        client.health(),
        throwsA(isA<GrimoireException>().having((e) => e.statusCode, 'status', 502)),
      );
    });

    test('a timeout is reported as unreachable', () async {
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://slow.example'),
        httpClient: MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(
        client.health(),
        throwsA(isA<GrimoireException>().having((e) => e.isNetwork, 'isNetwork', isTrue)),
      );
    });
  });
}

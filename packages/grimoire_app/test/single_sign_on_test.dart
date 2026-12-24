import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/connect/single_sign_on.dart';
import 'package:grimoire_app/widgets/open_url.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fakes.dart';

/// Comes back from the browser with [answer] and the sign-in's own state.
SignInBrowser browser(Map<String, String> answer) => (signIn) async {
  final state = signIn.page(Uri.parse('grimoire://oauth')).queryParameters['state']!;
  return Uri(scheme: 'grimoire', host: 'oauth', queryParameters: {'state': state, ...answer});
};

void main() {
  Future<void> connect(WidgetTester tester, String address) async {
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), address);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  group('the sign-in form', () {
    testWidgets('signs in through the browser', (tester) async {
      useDesktopWindow(tester);
      final store = MemorySourceStore();
      final server = FakeGrimoire(passwordAuth: false, appSignIn: true);
      await tester.pumpWidget(
        testApp(
          store: store,
          servers: {'sso.example': server},
          extra: [
            signInBrowserProvider.overrideWithValue(browser({'code': 'code-1'})),
          ],
        ),
      );
      await connect(tester, 'sso.example');
      expect(find.byKey(const Key('username')), findsNothing);
      expect(find.byKey(const Key('api-key')), findsNothing);
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pumpAndSettle();
      expect(store.sources.single.username, 'gm');
      expect(
        store.credentials[store.sources.single.id],
        const Credentials(accessToken: 'token-1', refreshToken: 'refresh-1'),
      );
    });

    testWidgets('says why it failed, and offers the other ways in', (tester) async {
      useDesktopWindow(tester);
      final store = MemorySourceStore();
      final server = FakeGrimoire(passwordAuth: false, appSignIn: true);
      var blocked = false;
      var answer = {'error': 'sign-in was cancelled or refused at the identity provider'};
      await tester.pumpWidget(
        testApp(
          store: store,
          servers: {'sso.example': server},
          extra: [
            signInBrowserProvider.overrideWithValue(
              (signIn) => blocked ? throw const SocketException('no') : browser(answer)(signIn),
            ),
          ],
        ),
      );
      await connect(tester, 'sso.example');
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pumpAndSettle();
      expect(
        find.text('Sign-in was cancelled or refused at the identity provider.'),
        findsOneWidget,
      );
      answer = {'code': 'stale'};
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pumpAndSettle();
      expect(find.text('This sign-in has expired'), findsOneWidget);
      // Someone else's answer.
      answer = {'code': 'code-1', 'state': 'theirs'};
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pumpAndSettle();
      expect(find.textContaining("didn't finish"), findsOneWidget);
      expect(store.sources, isEmpty);

      blocked = true;
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't start the sign-in"), findsOneWidget);

      await tester.tap(find.byKey(const Key('switch-api-key')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('api-key')), findsOneWidget);
      await tester.tap(find.byKey(const Key('switch-api-key')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('api-key')), findsNothing);
    });

    testWidgets('waits for the browser, and can stop waiting', (tester) async {
      useDesktopWindow(tester);
      await tester.pumpWidget(
        testApp(
          store: MemorySourceStore(),
          servers: {'sso.example': FakeGrimoire(appSignIn: true)},
          extra: [
            signInBrowserProvider.overrideWithValue((signIn) async {
              await signIn.cancelled;
              return null;
            }),
          ],
        ),
      );
      await connect(tester, 'sso.example');
      // Beside the password, where the server has both.
      expect(find.byKey(const Key('username')), findsOneWidget);
      await tester.tap(find.byKey(const Key('single-sign-on')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Finish signing in in your browser.'), findsOneWidget);
      expect(find.byKey(const Key('username')), findsNothing);
      await tester.tap(find.byKey(const Key('cancel-single-sign-on')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('username')), findsOneWidget);
    });
  });

  group('on this computer', () {
    late List<http.Request> sent;
    late GrimoireClient client;

    setUp(() {
      HttpOverrides.global = null; // Real connections, to this computer only.
      sent = [];
      client = GrimoireClient(
        baseUrl: Uri.parse('https://home.example/grimoire'),
        httpClient: MockClient((r) async {
          sent.add(r);
          return http.Response(
            jsonEncode({
              'token': 't',
              'user': {'id': 'u', 'username': 'gm', 'role': 'gm'},
            }),
            200,
            headers: {'content-type': 'application/json', 'set-cookie': 'grimoire_refresh=r'},
          );
        }),
      );
    });

    Future<(int, String)> get(Uri url) async {
      final http = HttpClient();
      final response = await (await http.getUrl(url)).close();
      final body = await utf8.decodeStream(response);
      http.close();
      return (response.statusCode, body);
    }

    test('the browser comes back to the app, and only its own answer counts', () async {
      late Uri page;
      final login = await SingleSignOn(client).run(
        (signIn) => signInAtLoopback(
          signIn,
          open: (url) async {
            page = url;
            final back = Uri.parse(url.queryParameters['redirect_uri']!);
            Uri answer(Map<String, String> q) => back.replace(queryParameters: q);
            unawaited(() async {
              expect((await get(answer({'code': 'x', 'state': 'theirs'}))).$1, 404);
              expect((await get(back.replace(path: '/favicon.ico'))).$1, 404);
              final (status, body) = await get(
                answer({'code': 'c', 'state': url.queryParameters['state']!}),
              );
              expect(status, 200);
              expect(body, contains('go back to Grimoire'));
            }());
            return true;
          },
        ),
      );
      expect(login!.user.username, 'gm');
      expect(client.credentials, const Credentials(accessToken: 't', refreshToken: 'r'));
      expect(page.path, '/grimoire/api/auth/openid/login');
      expect(page.queryParameters['redirect_uri'], matches(r'^http://127\.0\.0\.1:\d{4,5}/oauth$'));
      final token = jsonDecode(sent.single.body) as Map;
      expect(token['code'], 'c');
      expect(token['code_verifier'], matches(r'^[A-Za-z0-9_-]{43}$'));
      expect(
        page.queryParameters['code_challenge'],
        base64Url
            .encode(sha256.convert(ascii.encode(token['code_verifier'] as String)).bytes)
            .replaceAll('=', ''),
      );
      // Nothing listens there any more.
      await expectLater(
        get(Uri.parse(page.queryParameters['redirect_uri']!)),
        throwsA(isA<SocketException>()),
      );
    });

    test('giving up, waiting too long and no browser all end it', () async {
      final signIn = SingleSignOn(client);
      final waiting = signIn.run((s) => signInAtLoopback(s, open: (_) async => true));
      signIn.cancel();
      expect(await waiting, isNull);
      expect(
        await SingleSignOn(client)
            .run((s) => signInAtLoopback(s, open: (_) async => true, patience: Duration.zero)),
        isNull,
      );
      await expectLater(
        SingleSignOn(client).run((s) => signInAtLoopback(s, open: (_) async => false)),
        throwsA(isA<GrimoireException>()),
      );
      expect(sent, isEmpty);
    });
  });

  test('only web pages, calendars and letters are opened', () async {
    final opened = <Uri>[];
    Future<bool> open(Uri url) async {
      opened.add(url);
      return true;
    }

    for (final link in [
      'file://host/share/tool.exe',
      'file:///Applications/Calculator.app',
      'ms-msdt:/id',
      'javascript:alert(1)',
      'https:',
      '/etc/passwd',
      'http://[bad',
      '',
      null,
    ]) {
      expect(await openLink(open, link), isFalse, reason: '$link');
    }
    expect(opened, isEmpty);
    for (final link in [' https://a.example/x ', 'mailto:?subject=Hi', 'webcal://a.example/c']) {
      expect(await openLink(open, link), isTrue, reason: link);
    }
    expect(opened, hasLength(3));
  });
}

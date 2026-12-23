import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/open_url.dart';

/// One sign-in through a server's identity provider, in the browser.
///
/// The browser comes back with a one-time code. It is only good together with
/// the verifier, which never leaves the app, so a program that catches the
/// code can't use it (PKCE, RFC 7636).
class SingleSignOn {
  SingleSignOn(this.client);

  final GrimoireClient client;

  final String _state = _random();
  final String _verifier = _random();
  final _cancelled = Completer<void>();

  static String _random() {
    final random = Random.secure();
    return _base64(List.generate(32, (_) => random.nextInt(256)));
  }

  static String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  /// The page to open, for a browser that is to come back to [returnTo].
  Uri page(Uri returnTo) => client.appSignInPage(
    returnTo: returnTo,
    state: _state,
    challenge: _base64(sha256.convert(ascii.encode(_verifier)).bytes),
  );

  /// Whether the browser came back to [address] from this very sign-in.
  bool isAnswer(Uri address) => address.queryParameters['state'] == _state;

  /// Completes when the person gives up waiting.
  Future<void> get cancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  /// Signs in: opens the browser with [open], waits for it to come back, and
  /// trades the code in. Null when the person gave up.
  Future<LoginResponse?> run(SignInBrowser open) async {
    final address = await open(this);
    if (address == null || _cancelled.isCompleted) return null;
    if (!isAnswer(address)) throw const GrimoireException("The sign-in didn't finish. Try again.");
    final code = address.queryParameters['code'];
    if (code == null) {
      final said = address.queryParameters['error'] ?? '';
      throw GrimoireException(said.isEmpty ? "The sign-in didn't finish. Try again." : _said(said));
    }
    return client.appSignIn(code, _verifier);
  }

  /// The server's reason, as a sentence.
  static String _said(String text) =>
      '${text[0].toUpperCase()}${text.substring(1)}${text.endsWith('.') ? '' : '.'}';
}

/// Opens a sign-in's page in the browser and waits for the address it comes
/// back to. Null when the person gave up.
typedef SignInBrowser = Future<Uri?> Function(SingleSignOn signIn);

/// How this device signs in through the browser. A computer listens for the
/// browser itself; the phone app hands this to the system.
final signInBrowserProvider = Provider<SignInBrowser>(
  (ref) =>
      (signIn) => signInAtLoopback(signIn, open: ref.read(openUrlProvider)),
);

const _done = '''
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Grimoire</title>
<style>
  body { background: #14110f; color: #e8e0d5; font: 18px/1.5 Georgia, serif;
         display: grid; place-content: center; min-height: 90vh; text-align: center }
</style>
<p>You can close this page and go back to Grimoire.</p>
</html>
''';

/// Waits for the browser at an address on this computer that only this
/// computer can reach (RFC 8252), at whichever port is free.
Future<Uri?> signInAtLoopback(
  SingleSignOn signIn, {
  required OpenUrl open,
  Duration patience = const Duration(minutes: 10),
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final answer = Completer<Uri?>();
  void finish(Uri? address) {
    if (!answer.isCompleted) answer.complete(address);
  }

  server.listen((request) async {
    final response = request.response..persistentConnection = false;
    // Anything on this computer can knock here: only this sign-in's answer counts.
    final mine =
        request.method == 'GET' && request.uri.path == '/oauth' && signIn.isAnswer(request.uri);
    try {
      response.headers.set('Cache-Control', 'no-store');
      response.headers.set('Referrer-Policy', 'no-referrer');
      if (mine) {
        response.headers.contentType = ContentType.html;
        response.write(_done);
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    } on IOException {
      // The browser had gone by then; its answer still stands.
    }
    if (mine) finish(request.uri);
  });
  unawaited(signIn.cancelled.then((_) => finish(null)));
  final timer = Timer(patience, () => finish(null));
  try {
    final page = signIn.page(
      Uri(scheme: 'http', host: '127.0.0.1', port: server.port, path: '/oauth'),
    );
    if (!await open(page)) throw const GrimoireException("Couldn't open your browser.");
    return await answer.future;
  } finally {
    timer.cancel();
    unawaited(server.close());
  }
}

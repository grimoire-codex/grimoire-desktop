// Exercises the client against a running Grimoire server, read-only.
//
//   dart run tool/live_check.dart <server> <username> <password> [--setup]
//
// Signs in (or, with --setup on a brand-new server, creates that admin first),
// then walks health, systems, a system's books, a book, its outline, page 1,
// a search, a forced token refresh and sign-out, printing what came back.
// Use it after a Grimoire upgrade to see the client still fits the API.
import 'dart:io';

import 'package:grimoire_client/grimoire_client.dart';

Future<void> main(List<String> args) async {
  final positional = args.where((a) => !a.startsWith('--')).toList();
  if (positional.length != 3) {
    stderr.writeln('usage: dart run tool/live_check.dart <server> <username> <password> [--setup]');
    exit(64);
  }
  final client = GrimoireClient(
    baseUrl: normalizeServerUrl(positional[0]),
    userAgent: 'GrimoireDesktop/live-check',
  );
  void ok(String what) => stdout.writeln('ok   $what');

  try {
    final health = await client.health();
    ok('health: ${health.status} (database ${health.checks.database})');

    final status = await client.authStatus();
    if (!status.initialized) {
      if (!args.contains('--setup')) {
        stderr.writeln('This server has no admin yet; pass --setup to create one.');
        exit(1);
      }
      await client.setup(positional[1], positional[2]);
      ok('setup: created admin ${positional[1]}');
    } else {
      final login = await client.login(positional[1], positional[2]);
      ok('login: ${login.user.username} (${login.user.role})');
    }
    if (client.credentials.refreshToken == null) {
      throw StateError('no refresh token came back in Set-Cookie');
    }
    ok('refresh cookie captured');

    final me = await client.me();
    ok('me: ${me.username}');

    final systems = await client.systems();
    ok('systems: ${systems.length} (${systems.take(3).map((s) => s.name).join(', ')})');
    if (systems.isNotEmpty) {
      final system = systems.first;
      final shelf = await client.systemBooks(system.id, limit: 5);
      ok('books in ${system.name}: ${shelf.total}');
      if (shelf.books.isNotEmpty) {
        final book = await client.book(shelf.books.first.id);
        ok('book: ${book.title}, ${book.pageCount} pages, token ${book.contentToken}');
        final toc = await client.toc(book.id);
        ok('outline: ${toc.toc.length} entries');
        if ((book.pageCount ?? 0) > 0) {
          final page = await client.pageImage(book.id, 1, width: 800);
          ok('page 1 at 800px: ${page.length} bytes');
        }
        final thumb = await client.bookThumbnail(book.id, version: book.coverVersion);
        ok('thumbnail: ${thumb.length} bytes');
      }
    }

    final results = await client.search('the');
    ok('search "the": ${results.total} page hits, ${results.bookMatches.length} book matches');

    // Force a refresh: a bad access token with the real refresh token.
    final real = client.credentials;
    final forced = GrimoireClient(
      baseUrl: client.baseUrl,
      credentials: Credentials(accessToken: 'not-a-token', refreshToken: real.refreshToken),
    );
    await forced.me();
    if (forced.credentials.refreshToken == real.refreshToken) {
      throw StateError('refresh did not rotate the refresh token');
    }
    ok('refresh: new access token, rotated refresh token');

    await forced.logout();
    try {
      await GrimoireClient(
        baseUrl: client.baseUrl,
        credentials: Credentials(refreshToken: forced.credentials.refreshToken ?? 'gone'),
      ).me();
      throw StateError('signed-out session still worked');
    } on GrimoireException catch (e) {
      if (!e.isUnauthorized) rethrow;
    }
    ok('logout: session revoked');
    stdout.writeln('\nAll checks passed.');
  } on GrimoireException catch (e) {
    stderr.writeln('FAIL ${e.statusCode ?? 'network'}: ${e.message}');
    exit(1);
  } finally {
    client.close();
  }
}

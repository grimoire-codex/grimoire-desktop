import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/fakes.dart';

Map<String, Object?> _system(String id, String name, {int books = 2}) => {
  'id': id,
  'name': name,
  'book_count': books,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
};

Map<String, Object?> _book(String id, String title) => {
  'id': id,
  'title': title,
  'filename': '$title.pdf',
  'page_count': 3,
  'category': 'Core',
  'game_system_id': 's1',
};

void main() {
  testWidgets('first run: connect to a server, sign in, and see its systems', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    final server = FakeGrimoire(systems: [_system('s1', 'Mothership')]);
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': server}));
    await tester.pumpAndSettle();

    expect(find.text('Connect to a server'), findsOneWidget);
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('server-address')), 'grimoire.example/api/');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('username')), 'gm');
    await tester.enterText(find.byKey(const Key('password')), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong username or password.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Mothership'), findsOneWidget);
    expect(find.text('Signed in as gm'), findsOneWidget);
    final saved = store.sources.single;
    expect(saved.baseUrl.toString(), 'https://grimoire.example');
    expect(saved.name, 'grimoire.example');
    expect(store.activeId, saved.id);
    expect(
      store.credentials[saved.id],
      const Credentials(accessToken: 'token-1', refreshToken: 'refresh-1'),
    );
  });

  testWidgets('a server that answers only on http is found from a bare address', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    final server = FakeGrimoire();
    await tester.pumpWidget(testApp(store: store, servers: {'http://nas.lan': server}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'nas.lan:9481');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('username')), findsOneWidget);
    expect(server.requests.first.url.toString(), 'http://nas.lan:9481/api/auth/status');
  });

  testWidgets('a certificate that is not trusted never falls back to http', (tester) async {
    useDesktopWindow(tester);
    final secure = FakeGrimoire()..untrusted = true;
    final plain = FakeGrimoire();
    await tester.pumpWidget(
      testApp(
        store: MemorySourceStore(),
        servers: {'https://nas.lan': secure, 'http://nas.lan': plain},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'nas.lan');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining("certificate isn't trusted"), findsOneWidget);
    expect(plain.requests, isEmpty);
  });

  testWidgets('a server out on the internet is never tried without https unasked', (tester) async {
    useDesktopWindow(tester);
    final plain = FakeGrimoire();
    await tester.pumpWidget(
      testApp(store: MemorySourceStore(), servers: {'http://games.example': plain}),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'games.example');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('put http:// in front'), findsOneWidget);
    expect(plain.requests, isEmpty);

    await tester.enterText(find.byKey(const Key('server-address')), 'http://games.example');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('username')), findsOneWidget);
    expect(find.textContaining('Not encrypted'), findsOneWidget);
  });

  testWidgets('an unreachable address says so', (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(testApp(store: MemorySourceStore(), servers: {}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'nowhere.example');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't reach a Grimoire server"), findsOneWidget);
  });

  testWidgets('a new server is set up by creating its admin', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    final server = FakeGrimoire(initialized: false);
    await tester.pumpWidget(testApp(store: store, servers: {'new.example': server}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'https://new.example');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Nobody has set up this server yet'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('admin-username')), 'boss');
    await tester.enterText(find.byKey(const Key('admin-password')), 'short');
    await tester.enterText(find.byKey(const Key('admin-confirm')), 'short');
    await tester.tap(find.text('Create admin and sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('at least 8 characters'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('admin-password')), 'long enough');
    await tester.enterText(find.byKey(const Key('admin-confirm')), 'long enough');
    await tester.tap(find.text('Create admin and sign in'));
    await tester.pumpAndSettle();
    expect(store.sources.single.username, 'boss');
    expect(find.text('Library'), findsWidgets);
  });

  testWidgets('an SSO-only server is signed in to with an API key', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    final server = FakeGrimoire(passwordAuth: false);
    await tester.pumpWidget(testApp(store: store, servers: {'sso.example': server}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-address')), 'sso.example');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.textContaining('single sign-on'), findsOneWidget);
    expect(find.byKey(const Key('username')), findsNothing);
    await tester.enterText(find.byKey(const Key('api-key')), 'bad-key');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text("That API key wasn't accepted."), findsOneWidget);

    // As a server answers from before keys could ask who is signed in.
    server.keysRefused = 'API keys cannot be used for this endpoint';
    await tester.enterText(find.byKey(const Key('api-key')), 'good-key');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Update Grimoire on the server'), findsOneWidget);
    server.keysRefused = 'API keys are not enabled for your account';
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('API keys are not enabled for your account'), findsOneWidget);
    expect(store.sources, isEmpty);

    server.keysRefused = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(store.credentials[store.sources.single.id]?.apiKey, 'good-key');
  });

  testWidgets('browse a system and open a book in the reader', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    final server = FakeGrimoire(
      systems: [_system('s1', 'Mothership')],
      books: [_book('b1', 'Core Rules'), _book('b2', 'Dead Planet')],
    );
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mothership'));
    await tester.pumpAndSettle();
    expect(find.text('Core Rules'), findsOneWidget);
    expect(find.text('Dead Planet'), findsOneWidget);

    await tester.tap(find.text('Dead Planet'));
    await tester.pumpAndSettle();
    expect(find.text('of 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Contents and bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('Introduction'), findsOneWidget);

    // Bookmarks are the server's, added and named beside the outline.
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('No bookmarks yet.'), findsOneWidget);
    await tester.tap(find.text('Bookmark page 1'));
    await tester.pumpAndSettle();
    expect(server.bookmarks.single, containsPair('page_number', 1));
    expect(find.text('Page 1 is bookmarked'), findsOneWidget);
    await tester.tap(find.byTooltip('Bookmark actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bookmark-label')), 'Panic table');
    await tester.tap(find.byKey(const Key('bookmark-save')));
    await tester.pumpAndSettle();
    expect(find.text('Panic table'), findsOneWidget);
    expect(server.bookmarks.single['label'], 'Panic table');
    await tester.tap(find.byTooltip('Bookmark actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(server.bookmarks, isEmpty);

    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();
    expect(find.text('Core Rules'), findsOneWidget);
  });

  testWidgets('filter narrows the system grid', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    final server = FakeGrimoire(systems: [_system('s1', 'Mothership'), _system('s2', 'Mörk Borg')]);
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
    await tester.pumpAndSettle();
    expect(find.text('2 systems'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('system-filter')), 'moth');
    await tester.pumpAndSettle();
    expect(find.text('Mothership'), findsOneWidget);
    expect(find.text('Mörk Borg'), findsNothing);
  });

  testWidgets('search results show the highlighted snippet', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    final server = FakeGrimoire(books: [_book('b1', 'Core Rules')]);
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'panic');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.textContaining('roll a panic check & hope', findRichText: true), findsOneWidget);
    await tester.tap(find.textContaining('roll a panic', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('of 3'), findsOneWidget);
    expect(server.requests.last.url.path, anyOf('/api/books/b1/toc', startsWith('/api/books/b1')));
  });

  testWidgets('switching libraries shows the other library', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([
      remoteSource('a', 'home.example', name: 'Home'),
      remoteSource('b', 'gm.example', name: "GM's table"),
    ], 'a');
    final servers = {
      'home.example': FakeGrimoire(systems: [_system('s1', 'Mothership')]),
      'gm.example': FakeGrimoire(systems: [_system('s9', 'Blades in the Dark')]),
    };
    await tester.pumpWidget(testApp(store: store, servers: servers));
    await tester.pumpAndSettle();
    expect(find.text('Mothership'), findsOneWidget);

    await tester.tap(find.byKey(const Key('library-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.text("GM's table").last);
    await tester.pumpAndSettle();

    expect(find.text('Blades in the Dark'), findsOneWidget);
    expect(find.text('Mothership'), findsNothing);
    expect(store.activeId, 'b');
  });

  testWidgets('an expired session asks to sign in again, then shows the library', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([
      remoteSource('a', 'home.example', credentials: const Credentials(accessToken: 'stale')),
    ], 'a');
    final server = FakeGrimoire(systems: [_system('s1', 'Mothership')]);
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
    await tester.pumpAndSettle();

    // The stale token is rejected and there's no refresh token: sign in again.
    expect(find.text('Sign in to home.example'), findsOneWidget);
    expect(store.credentials['a']?.isSignedIn ?? false, isFalse);

    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Mothership'), findsOneWidget);
    expect(store.credentials['a']?.accessToken, 'token-1');
  });

  testWidgets('signing out from Manage libraries asks for a sign-in', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    final server = FakeGrimoire(systems: [_system('s1', 'Mothership')]);
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage libraries'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Signed out'), findsOneWidget);
    expect(server.requests.last.url.path, '/api/auth/logout');
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to home.example'), findsOneWidget);
  });

  testWidgets('removing the last library returns to the welcome screen', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': FakeGrimoire()}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage libraries'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(store.sources, isEmpty);
    expect(store.credentials, isEmpty);
    expect(find.text('Connect to a server'), findsOneWidget);
  });
}

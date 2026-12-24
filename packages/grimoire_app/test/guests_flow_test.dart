import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/sources/source.dart';

import 'support/fakes.dart';

/// A group campaign c1 run by u1, with a player and the guest Robin (code
/// ROBIN12345), on a server that allows guests.
FakeGrimoire table({bool guests = true}) => FakeGrimoire()
  ..guestAccess = guests
  ..campaigns.add(
    FakeGrimoire.campaign(
      'c1',
      name: 'Fridays',
      players: [
        FakeGrimoire.player('p1', character: 'Vex'),
        {
          ...FakeGrimoire.player('g1', guest: true),
          'display_name': 'Robin',
          'guest_code': 'ROBIN12345',
        },
      ],
    ),
  );

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void tallWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Starts the app with nothing saved and pastes [address] into the connect form.
Future<MemorySourceStore> connect(WidgetTester tester, FakeGrimoire s, String address) async {
  tallWindow(tester);
  final store = MemorySourceStore();
  await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Connect to a server'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('server-address')), address);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  return store;
}

Finder inSidebar(String label) => find.widgetWithText(InkWell, label);

/// The guest's sidebar: campaigns and characters, no library, armory or search.
void expectGuestShell(String name) {
  expect(inSidebar('Campaigns'), findsWidgets);
  expect(inSidebar('Characters'), findsWidgets);
  expect(inSidebar('Library'), findsNothing);
  expect(inSidebar('Armory'), findsNothing);
  expect(inSidebar('Search'), findsNothing);
  expect(find.text('Signed in as $name (guest)'), findsOneWidget);
}

/// The test user (u1) runs c1; opens it.
Future<void> openAsGm(
  WidgetTester tester,
  FakeGrimoire s, {
  Credentials? credentials,
  List<Uri>? opened,
}) async {
  tallWindow(tester);
  final store = MemorySourceStore([
    remoteSource('a', 'grimoire.example', credentials: credentials),
  ], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      openUrl: (url) async {
        opened?.add(url);
        return true;
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('campaign-c1')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an invite link pasted on first run signs the guest in to their campaign', (
    tester,
  ) async {
    final s = table();
    final store = await connect(tester, s, 'https://grimoire.example/guest?code=robin12345');

    // The link named the server and carried the code: one press to join.
    expect(find.text('grimoire.example'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('guest-code'))).controller!.text,
      'ROBIN12345',
    );
    await tapKey(tester, 'guest-join');

    expect(find.text('Fridays'), findsWidgets);
    expect(find.byKey(const Key('campaign-members')), findsNothing);
    expectGuestShell('Robin');
    final saved = store.sources.single;
    expect(saved.guest, isTrue);
    expect(saved.username, 'Robin');
    expect(saved.toJson()['guest'], isTrue);
    expect(Source.fromJson(saved.toJson())!.guestCampaign, 'c1');
    expect(store.credentials[saved.id]?.accessToken, 'guest-token');
    expect(store.credentials[saved.id]?.refreshToken, 'guest-refresh');

    // No library to reach, by the sidebar or by the keyboard, and no campaign to start.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Fridays'), findsWidgets);
    await tester.tap(inSidebar('Campaigns').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('campaign-c1')), findsOneWidget);
    expect(find.byKey(const Key('new-campaign')), findsNothing);
    expect(find.text('Campaign access is off'), findsNothing);
  });

  testWidgets('a code typed after connecting: a wrong one is refused, the right one joins', (
    tester,
  ) async {
    final s = table();
    final store = await connect(tester, s, 'grimoire.example');

    expect(find.byKey(const Key('username')), findsOneWidget);
    await tapKey(tester, 'switch-guest');
    await tester.enterText(find.byKey(const Key('guest-code')), 'WRONG00000');
    await tapKey(tester, 'guest-join');
    expect(find.textContaining("That code wasn't accepted"), findsOneWidget);
    expect(store.sources, isEmpty);
    await tester.enterText(find.byKey(const Key('guest-code')), 'TOOMANY000');
    await tapKey(tester, 'guest-join');
    expect(find.text('Too many tries. Wait a minute, then try again.'), findsOneWidget);

    // A link to some other server is turned away before anything is sent.
    final sent = s.requests.length;
    await tester.enterText(
      find.byKey(const Key('guest-code')),
      'https://other.example/guest?code=ROBIN12345',
    );
    await tapKey(tester, 'guest-join');
    expect(find.textContaining('That invite is for other.example'), findsOneWidget);
    expect(s.requests.length, sent);

    await tester.enterText(find.byKey(const Key('guest-code')), 'robin-12345');
    await tapKey(tester, 'guest-join');
    expectGuestShell('Robin');
    expect(store.sources.single.guest, isTrue);

    // Back on the account form, the switch says so.
    expect(find.byKey(const Key('guest-code')), findsNothing);
  });

  testWidgets('a server with guests turned off says so and offers only accounts', (tester) async {
    final s = table(guests: false);
    await connect(tester, s, 'https://grimoire.example/guest?code=ROBIN12345');

    expect(find.textContaining('guest access turned off'), findsOneWidget);
    expect(find.byKey(const Key('guest-code')), findsNothing);
    expect(find.byKey(const Key('username')), findsOneWidget);
    expect(find.byKey(const Key('switch-guest')), findsNothing);
  });

  testWidgets("a league's code is not kept: the desktop app has no leagues", (tester) async {
    final s = table()..leagueGuestCode = 'LEAGUE0001';
    final store = await connect(tester, s, 'grimoire.example');
    await tapKey(tester, 'switch-guest');
    await tester.enterText(find.byKey(const Key('guest-code')), 'LEAGUE0001');
    await tapKey(tester, 'guest-join');

    expect(find.textContaining('That code is for a league'), findsOneWidget);
    expect(store.sources, isEmpty);
    // The session the code opened is ended, not left behind.
    expect(s.requests.last.url.path, '/api/auth/logout');
  });

  testWidgets('a guest opening the app lands on campaigns, and signs back in with a code', (
    tester,
  ) async {
    tallWindow(tester);
    final s = table()
      ..me = {'id': 'g1', 'username': 'g1', 'display_name': 'Robin', 'role': 'guest'};
    final guest = Source(
      id: 'a',
      name: 'grimoire.example',
      kind: SourceKind.remote,
      baseUrl: Uri.parse('https://grimoire.example'),
      // A session the server has ended, as when the GM gives out a new code.
      credentials: const Credentials(accessToken: 'stale', refreshToken: 'gone'),
      username: 'Robin',
      guest: true,
    );
    final store = MemorySourceStore([guest], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
    await tester.pumpAndSettle();

    // The app opens at the library, which a guest doesn't have: they get their
    // campaigns, behind a sign-in that asks for a code, not a password.
    expect(find.text('Sign in to grimoire.example'), findsOneWidget);
    expect(find.byKey(const Key('guest-code')), findsOneWidget);
    expect(find.byKey(const Key('password')), findsNothing);
    expect(inSidebar('Library'), findsNothing);

    // An account is one switch away.
    await tapKey(tester, 'switch-guest');
    expect(find.byKey(const Key('password')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('username'))).controller!.text, isEmpty);
    await tapKey(tester, 'switch-guest');

    await tester.enterText(find.byKey(const Key('guest-code')), 'ROBIN12345');
    await tapKey(tester, 'guest-join');
    expect(find.byKey(const Key('campaign-c1')), findsOneWidget);
    expect(store.credentials['a']?.accessToken, 'guest-token');
    expectGuestShell('Robin');
  });

  testWidgets('signing back in with an account leaves guest mode', (tester) async {
    tallWindow(tester);
    final s = table();
    final store = MemorySourceStore([
      Source(
        id: 'a',
        name: 'grimoire.example',
        kind: SourceKind.remote,
        baseUrl: Uri.parse('https://grimoire.example'),
        username: 'Robin',
        guest: true,
      ),
    ], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
    await tester.pumpAndSettle();
    await tapKey(tester, 'switch-guest');
    await tester.enterText(find.byKey(const Key('username')), 'gm');
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(store.sources.single.guest, isFalse);
    expect(store.sources.single.username, 'gm');
    expect(inSidebar('Library'), findsOneWidget);
    expect(find.text('Signed in as gm'), findsOneWidget);
  });

  testWidgets('the GM adds a guest and shares the invite', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final opened = <Uri>[];
    final s = table();
    await openAsGm(tester, s, opened: opened);

    await tapKey(tester, 'campaign-guests');
    expect(find.byKey(const Key('guest-m-g1')), findsOneWidget);
    expect(find.text('ROBIN12345'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('guest-nickname')), '  Sam  ');
    await tapKey(tester, 'guest-add');
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/c1/guests');
    expect(s.campaignWrites.last.$2, {'nickname': 'Sam'});

    // A new guest's invite opens straight away, ready to send.
    expect(find.text('Invite Sam'), findsOneWidget);
    expect(find.textContaining('code=CODE000004'), findsWidgets);
    await tapKey(tester, 'share-copy-message');
    expect(copied, 'Hi Sam, open https://grimoire.example/guest?code=CODE000004');
    expect(find.text('Copied'), findsOneWidget);
    await tapKey(tester, 'share-copy-link');
    expect(copied, 'https://grimoire.example/guest?code=CODE000004');
    await tapKey(tester, 'share-email');
    expect(opened.single.scheme, 'mailto');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();

    final row = find.byKey(const Key('guest-m-guest4'));
    expect(find.descendant(of: row, matching: find.text('Sam')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('CODE000004')), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // The roster lists the new guest.
    expect(find.text('GUESTS (2)'), findsOneWidget);
  });

  testWidgets('the GM gives a guest a new code, and removes one', (tester) async {
    final s = table();
    await openAsGm(tester, s);
    await tapKey(tester, 'campaign-guests');

    // Cancelling changes nothing.
    await tapKey(tester, 'guest-regenerate-m-g1');
    expect(find.textContaining('Robin is signed out'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.campaignWrites, isEmpty);

    await tapKey(tester, 'guest-regenerate-m-g1');
    await tapKey(tester, 'confirm');
    expect(s.campaignWrites.last.$1, 'POST /api/campaigns/c1/guests/m-g1/regenerate');
    // The new code's invite opens to be sent again.
    expect(find.text('Invite Robin'), findsOneWidget);
    expect(find.textContaining('code=NEWROBIN12'), findsWidgets);
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('NEWROBIN12'), findsOneWidget);

    await tapKey(tester, 'guest-remove-m-g1');
    expect(find.textContaining('Their guest account goes'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(s.campaignWrites.last.$1, 'DELETE /api/campaigns/c1/guests/m-g1');
    expect(find.text('No guests yet.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GUESTS'), findsNothing);
  });

  testWidgets('removing a guest from the roster says their account goes', (tester) async {
    final s = table();
    await openAsGm(tester, s);
    await tapKey(tester, 'remove-g1');
    expect(find.textContaining('Their guest account goes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'remove-p1');
    expect(find.textContaining('You can invite them back'), findsOneWidget);
  });

  testWidgets('no Guests button while the server keeps guests off', (tester) async {
    final s = table(guests: false);
    await openAsGm(tester, s);
    expect(find.byKey(const Key('invite-players')), findsOneWidget);
    expect(find.byKey(const Key('campaign-guests')), findsNothing);
  });

  testWidgets('an owner made a player keeps their guests but adds none', (tester) async {
    final s = table()
      ..me = {'id': 'u1', 'username': 'gm', 'role': 'player', 'campaign_access': true};
    await openAsGm(tester, s);
    expect(find.byKey(const Key('invite-players')), findsNothing);
    await tapKey(tester, 'campaign-guests');
    expect(find.text('ROBIN12345'), findsOneWidget);
    expect(find.byKey(const Key('guest-nickname')), findsNothing);
    expect(find.byKey(const Key('guest-share-m-g1')), findsOneWidget);
  });

  testWidgets('signed in with an API key, the GM is told to sign in to manage guests', (
    tester,
  ) async {
    final s = table();
    await openAsGm(tester, s, credentials: const Credentials(apiKey: 'good-key'));
    await tapKey(tester, 'campaign-guests');
    expect(find.textContaining('not to an API key'), findsOneWidget);
    expect(s.requests.where((r) => r.url.path.endsWith('/guests')), isEmpty);
  });

  testWidgets("a guest leaving is warned that their guest account goes", (tester) async {
    tallWindow(tester);
    final s = table()
      ..me = {'id': 'g1', 'username': 'g1', 'display_name': 'Robin', 'role': 'guest'};
    final store = MemorySourceStore([
      Source(
        id: 'a',
        name: 'grimoire.example',
        kind: SourceKind.remote,
        baseUrl: Uri.parse('https://grimoire.example'),
        credentials: const Credentials(accessToken: 'token-1', refreshToken: 'r'),
        username: 'Robin',
        guest: true,
      ),
    ], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-c1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('campaign-guests')), findsNothing);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.textContaining("You're here as a guest"), findsOneWidget);
  });
}

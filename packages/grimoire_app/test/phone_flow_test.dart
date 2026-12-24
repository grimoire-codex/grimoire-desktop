import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/app/app.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/app/router.dart';
import 'package:grimoire_app/reader/phone_reader.dart';
import 'package:grimoire_app/shell/page_history.dart';
import 'package:grimoire_app/library/library_prefs.dart';

import 'support/fake_player.dart';
import 'support/fakes.dart';
import 'support/world.dart';

/// Opens the phone app on a server full of everything.
Future<FakeGrimoire> open(
  WidgetTester tester, {
  FakeGrimoire? server,
  FakePlayers? players,
  MemoryLibraryPrefsStore? prefs,
  AppHost host = phoneHost,
}) async {
  usePhone(tester);
  final s = server ?? world();
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      host: host,
      players: players,
      libraryPrefs: prefs,
    ),
  );
  await tester.pumpAndSettle();
  return s;
}

Future<void> tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// The system's Back button or gesture. False when it would leave the app.
Future<bool> back(WidgetTester tester) async {
  final handled = await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  return handled;
}

/// Opens Mothership's Core Rules, three pages long, from the library.
Future<void> openBook(WidgetTester tester) async {
  await tap(tester, find.text('Mothership'));
  await tester.scrollUntilVisible(
    find.text('Core Rules'),
    200,
    scrollable: find
        .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
        .first,
  );
  await tester.ensureVisible(find.text('Core Rules'));
  await tester.pumpAndSettle();
  await tap(tester, find.text('Core Rules'));
  expect(find.byType(PhoneReader), findsOneWidget);
}

void main() {
  FakeGrimoire small() => FakeGrimoire(
    systems: [
      {'id': 's1', 'name': 'Mothership', 'book_count': 1, 'game_type': 'ttrpg'},
    ],
    books: [
      {'id': 'b1', 'title': 'Core Rules', 'file_type': 'pdf', 'game_system_id': 's1'},
    ],
  );

  testWidgets('tabs along the foot, with the rest under More', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('phone-tabs')), findsOneWidget);
    await tap(tester, find.byKey(const Key('tab-Campaigns')));
    expect(find.text('Campaigns you run'), findsOneWidget);
    await tap(tester, find.byKey(const Key('tab-More')));
    for (final s in ['Armory', 'Maps', 'Audio', 'Tokens', 'Favorites', 'Tags', 'Settings']) {
      expect(find.byKey(Key('more-$s')), findsOneWidget, reason: s);
    }
    await tap(tester, find.byKey(const Key('more-Maps')));
    expect(find.byKey(const Key('gallery-search')), findsOneWidget);
  });

  testWidgets('Back retraces the pages opened, then leaves', (tester) async {
    await open(tester);
    await tap(tester, find.byKey(const Key('tab-More')));
    await tap(tester, find.byKey(const Key('more-Tags')));
    expect(find.text('Find a tag'), findsOneWidget);
    expect(await back(tester), isTrue);
    expect(find.byKey(const Key('more-Tags')), findsOneWidget);
    expect(await back(tester), isTrue);
    expect(find.byKey(const Key('system-filter')), findsOneWidget);
    expect(await back(tester), isFalse);
  });

  test('page history returns to a page instead of looping through it', () {
    final h = PageHistory();
    for (final p in ['/library', '/more', '/maps', '/more']) {
      h.opened(p);
    }
    expect(h.pages, ['/library', '/more']);
    expect(h.before('/more'), '/library');
    expect(h.before('/library'), isNull);
    h.clear();
    expect(h.before('/library'), isNull);
    for (var i = 0; i < 80; i++) {
      h.opened('/system/$i');
    }
    expect(h.pages, hasLength(50));
  });

  testWidgets('a wide phone app keeps the sidebar', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(2000, 1480);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone-tabs')), findsNothing);
    expect(find.text('Manage libraries'), findsOneWidget);
  });

  testWidgets('pages turn by swipe, tap and number, and are remembered', (tester) async {
    final prefs = MemoryLibraryPrefsStore();
    await open(tester, server: small(), prefs: prefs);
    await openBook(tester);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.fling(find.byKey(const Key('reader-pages')), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    // The right edge turns on, the left back, the middle hides the controls.
    Future<void> tapAt(double x) async {
      await tester.tapAt(Offset(x, 200));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    await tapAt(340);
    expect(find.text('3 / 3'), findsOneWidget);
    await tapAt(20);
    expect(find.text('2 / 3'), findsOneWidget);
    double shown() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: find.text('2 / 3'), matching: find.byType(AnimatedOpacity)).first,
        )
        .opacity;
    expect(shown(), 1);
    await tapAt(180);
    expect(shown(), 0);
    await tapAt(180);
    expect(shown(), 1);

    await tap(tester, find.byKey(const Key('reader-page')));
    await tester.enterText(find.byKey(const Key('go-to-page')), '3');
    await tap(tester, find.text('Go'));
    expect(find.text('3 / 3'), findsOneWidget);
    expect(prefs.saved['reading:a:u1']?['pages'], {'b1': 3});

    // Opened again, it is where it was left.
    expect(await back(tester), isTrue);
    expect(find.byType(PhoneReader), findsNothing);
    await tap(tester, find.text('Core Rules').last);
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('a zoomed page is dragged about, not turned', (tester) async {
    await open(tester, server: small());
    await openBook(tester);
    const middle = Offset(180, 200);
    await tester.tapAt(middle);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(middle);
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(const Key('reader-pages')), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tapAt(middle);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(middle);
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(const Key('reader-pages')), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('contents, bookmarks and the swipe direction', (tester) async {
    final server = await open(tester, server: small());
    server.bookmarks.add({'id': 'k1', 'book_id': 'b1', 'page_number': 3, 'label': 'Stress'});
    await openBook(tester);
    await tap(tester, find.byKey(const Key('reader-contents')));
    expect(find.text('Introduction'), findsOneWidget);
    await tap(tester, find.text('Bookmarks'));
    await tap(tester, find.text('Stress'));
    expect(find.text('3 / 3'), findsOneWidget);

    await tap(tester, find.byKey(const Key('reader-menu')));
    await tap(tester, find.text('Swipe up and down'));
    await tester.fling(find.byKey(const Key('reader-pages')), const Offset(0, 500), 1500);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('the player folds out from its track', (tester) async {
    final players = FakePlayers();
    await open(tester, players: players);
    ProviderScope.containerOf(tester.element(find.byType(GrimoireApp)))
        .read(routerProvider)
        .go('/audio/a1');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('track-play')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('track-play')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('player-bar')), findsOneWidget);
    expect(find.byKey(const Key('player-seek')), findsNothing);
    await tester.tap(find.byKey(const Key('player-expand')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('player-seek')), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-queue')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('queue-panel')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('player-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-bar')), findsNothing);
  });
}

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/settings_helpers.dart' as settings;

final _system = {
  'id': 'mo',
  'name': 'Mothership',
  'book_count': 1,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
};

final _book = {
  'id': 'pg',
  'title': 'Player Survival Guide',
  'filename': 'Player Survival Guide.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': 10,
  'indexed': true,
  'game_system_id': 'mo',
};

FakeGrimoire server({String role = 'gm', bool on = true, bool allowed = true}) {
  final s = FakeGrimoire(systems: [_system], books: [_book], pageCount: 10);
  s.me = {...s.me, 'role': role, 'share_links_allowed': allowed};
  s.uiSettings['share_links_enabled'] = on;
  s.settings.values['share_links_enabled'] = on;
  return s;
}

Future<void> openSystem(WidgetTester tester, FakeGrimoire s) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1600);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mothership'));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> openMenu(WidgetTester tester) => tapKey(tester, 'book-menu-pg');

/// Records what is copied to the clipboard.
List<String> watchClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
    call,
  ) async {
    if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

Finder inLink(String id, Finder f) =>
    find.descendant(of: find.byKey(Key('share-link-$id')), matching: f);

void main() {
  testWidgets('a book is shared from its menu: made, copied, revoked and deleted', (tester) async {
    final s = server();
    s.share.baseUrl = 'http://localhost:9481';
    s.share.add('u1', 'book', 'other', name: 'Not this one');
    final copied = watchClipboard(tester);
    await openSystem(tester, s);
    await openMenu(tester);
    await tapKey(tester, 'book-action-share');
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    expect(find.text('Player Survival Guide'), findsWidgets);
    // Only this item's links are listed.
    expect(find.byKey(const Key('share-none')), findsOneWidget);
    expect(find.text('Not this one'), findsNothing);

    // A password shorter than the server's minimum can't be sent.
    await tester.enterText(find.byKey(const Key('share-password')), 'abc');
    await tester.pump();
    expect(find.text('At least 4 characters.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('share-create'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('share-password')), 'abcd');
    await tester.enterText(find.byKey(const Key('share-label')), '  Session 12  ');
    await tapKey(tester, 'share-expiry');
    await tester.tap(find.text('30 days').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'share-create');
    expect(s.share.created.single, {
      'resource_type': 'book',
      'resource_id': 'pg',
      'label': 'Session 12',
      'expires_in_days': 30,
      'password': 'abcd',
    });
    // The form clears, and the new link is listed with its padlock.
    expect(tester.widget<TextField>(find.byKey(const Key('share-label'))).controller!.text, '');
    expect(tester.widget<TextField>(find.byKey(const Key('share-password'))).controller!.text, '');
    final id = s.share.links.first['id'];
    expect(inLink('$id', find.text('Session 12')), findsOneWidget);
    expect(inLink('$id', find.text('Active')), findsOneWidget);
    expect(inLink('$id', find.byIcon(Icons.lock_outline)), findsOneWidget);
    expect(inLink('$id', find.textContaining('Expires')), findsOneWidget);
    // A file behind a password can't be loaded by a VTT, so its URL isn't offered.
    expect(find.byKey(Key('share-copy-file-$id')), findsNothing);

    // The server never set BASE_URL: the link is pointed at the address used here.
    await tapKey(tester, 'share-copy-$id');
    expect(copied, ['https://home.example/share/tok2']);
    expect(inLink('$id', find.text('Copied')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(inLink('$id', find.text('Copy link')), findsOneWidget);

    await tapKey(tester, 'share-revoke-$id');
    expect(s.share.links.first['state'], 'revoked');
    expect(inLink('$id', find.text('Revoked')), findsOneWidget);
    expect(find.byKey(Key('share-copy-$id')), findsNothing);
    // Delete asks once more, and can be called off.
    await tapKey(tester, 'share-delete-$id');
    await tapKey(tester, 'share-delete-cancel-$id');
    expect(s.share.links.where((l) => l['id'] == id), hasLength(1));
    await tapKey(tester, 'share-delete-$id');
    await tapKey(tester, 'share-delete-confirm-$id');
    expect(s.share.links.where((l) => l['id'] == id), isEmpty);
    expect(find.byKey(const Key('share-none')), findsOneWidget);

    await tapKey(tester, 'share-close');
    expect(find.byKey(const Key('share-dialog')), findsNothing);
  });

  testWidgets('a link without a password offers its file, and never expires if asked', (
    tester,
  ) async {
    final s = server();
    final copied = watchClipboard(tester);
    await openSystem(tester, s);
    await openMenu(tester);
    await tapKey(tester, 'book-action-share');
    await tapKey(tester, 'share-expiry');
    await tester.tap(find.text('Never').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'share-create');
    expect(s.share.created.single, {
      'resource_type': 'book',
      'resource_id': 'pg',
      'label': '',
      'expires_in_days': null,
    });
    final id = s.share.links.first['id'];
    // Unlabelled, it is called by its file.
    expect(inLink('$id', find.text('item.png')), findsOneWidget);
    expect(inLink('$id', find.textContaining('Never expires')), findsOneWidget);
    await tapKey(tester, 'share-copy-file-$id');
    // A configured BASE_URL is handed out as it is.
    expect(copied, ['https://share.example/api/share/tok1/item.png']);
  });

  testWidgets('the default expiry is a week', (tester) async {
    final s = server();
    await openSystem(tester, s);
    await openMenu(tester);
    await tapKey(tester, 'book-action-share');
    await tapKey(tester, 'share-create');
    expect(s.share.created.single['expires_in_days'], 7);
  });

  testWidgets('failures are said in the dialog', (tester) async {
    final s = server();
    s.share.add('u1', 'book', 'pg', label: 'Old');
    s.share.refuse.addAll({'POST /api/share-links', 'DELETE'});
    await openSystem(tester, s);
    await openMenu(tester);
    await tapKey(tester, 'book-action-share');
    await tapKey(tester, 'share-create');
    expect(find.text("Couldn't create the link: Not now"), findsOneWidget);
    // Revoking goes through the same refused prefix.
    await tapKey(tester, 'share-revoke-sl1');
    expect(find.text("Couldn't revoke the link: Not now"), findsOneWidget);
    expect(s.share.links.single['state'], 'active');
    s.share.refuse.clear();
    s.share.links.single['state'] = 'revoked';
    s.share.refuse.add('DELETE');
    await tapKey(tester, 'share-close');
    await openMenu(tester);
    await tapKey(tester, 'book-action-share');
    await tapKey(tester, 'share-delete-sl1');
    await tapKey(tester, 'share-delete-confirm-sl1');
    expect(find.text("Couldn't delete the link: Not now"), findsOneWidget);
    expect(s.share.links, hasLength(1));
  });

  testWidgets('no share entry for anyone who may not share', (tester) async {
    for (final s in [server(on: false), server(allowed: false), server(role: 'guest')]) {
      await openSystem(tester, s);
      await openMenu(tester);
      expect(find.byKey(const Key('book-action-share')), findsNothing);
      expect(find.byKey(const Key('book-action-download')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the reader has a share button', (tester) async {
    final s = server();
    await openSystem(tester, s);
    await tester.tap(find.text('Player Survival Guide'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'book-share');
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    await tapKey(tester, 'share-create');
    expect(s.share.created.single['resource_type'], 'book');
    expect(s.share.created.single['resource_id'], 'pg');
  });

  testWidgets('a map, token or audio page shares its item', (tester) async {
    final s = server();
    s.mapLibrary.add('Atlas/keep.png', id: 'keep');
    useDesktopWindow(tester);
    await tester.pumpWidget(
      testApp(
        store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
        servers: {'home.example': s},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maps'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'folder-Atlas');
    await tapKey(tester, 'gallery-item-keep');
    await tapKey(tester, 'map-share');
    await tapKey(tester, 'share-create');
    expect(s.share.created.single['resource_type'], 'map');
    expect(s.share.created.single['resource_id'], 'keep');
  });

  group('settings', () {
    testWidgets('your own links, across everything, by item', (tester) async {
      final s = settings.server(role: 'gm')
        ..uiSettings['share_links_enabled'] = true
        ..me['share_links_allowed'] = true;
      s.share
        ..add('u1', 'map', 'keep', name: 'The Keep', label: 'Handout')
        ..add('someone', 'book', 'x', name: 'Theirs');
      await settings.open(tester, s, area: 'connections');
      expect(find.byKey(const Key('section-share-links')), findsOneWidget);
      expect(find.textContaining("Every link you've made"), findsOneWidget);
      expect(inLink('sl1', find.text('The Keep')), findsOneWidget);
      expect(inLink('sl1', find.text('Handout')), findsOneWidget);
      expect(inLink('sl1', find.textContaining('Map · ')), findsOneWidget);
      expect(find.text('Theirs'), findsNothing);
      await settings.tapKey(tester, 'share-revoke-sl1');
      expect(s.share.links.last['state'], 'revoked');
    });

    testWidgets('without the permission the links are still listed, said to be paused', (
      tester,
    ) async {
      final s = settings.server(role: 'player')..uiSettings['share_links_enabled'] = true;
      await settings.open(tester, s, area: 'connections');
      expect(find.textContaining("You can't create share links right now"), findsOneWidget);
      expect(find.text("You haven't made any share links."), findsOneWidget);
    });

    testWidgets('no section when the server has share links off', (tester) async {
      final s = settings.server();
      await settings.open(tester, s, area: 'connections');
      expect(find.byKey(const Key('section-share-links')), findsNothing);
    });

    testWidgets('which roles may share', (tester) async {
      final s = settings.server()..settings.values['share_links_enabled'] = true;
      s.settings.values['share_links_role_gm'] = true;
      s.settings.values['share_links_role_player'] = false;
      await settings.open(tester, s, area: 'access');
      expect(find.byKey(const Key('section-share-link-roles')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('share-role-admin')),
          matching: find.text('Always'),
        ),
        findsOneWidget,
      );
      await settings.tapKey(tester, 'switch-share_links_role_player');
      expect(settings.writes(s).single.$1, 'PATCH /api/settings');
      expect(settings.writes(s).single.$2, {'share_links_role_player': true});
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('switch-share_links_role_player')))
            .value,
        isTrue,
      );
    });

    testWidgets('roles say when share links are off', (tester) async {
      final s = settings.server()..settings.values['share_links_enabled'] = false;
      await settings.open(tester, s, area: 'access');
      expect(find.byKey(const Key('share-roles-off')), findsOneWidget);
      expect(find.byKey(const Key('switch-share_links_role_gm')), findsNothing);
    });

    testWidgets("no user's links when the server has share links off", (tester) async {
      final s = settings.server();
      s.share.add('u2', 'book', 'b', name: 'Their Book');
      await settings.open(tester, s, area: 'people');
      await settings.tapKey(tester, 'user-row-u2');
      expect(find.byKey(const Key('user-editor-u2')), findsOneWidget);
      expect(find.byKey(const Key('user-share-links-u2')), findsNothing);
    });

    testWidgets("an admin sees and revokes a user's links", (tester) async {
      final s = settings.server()..uiSettings['share_links_enabled'] = true;
      s.share
        ..add('u2', 'book', 'b', name: 'Their Book')
        ..add('u1', 'map', 'm', name: 'Mine');
      await settings.open(tester, s, area: 'people');
      await settings.tapKey(tester, 'user-row-u2');
      expect(s.requests.where((r) => r.url.path.contains('/share-links/users/')), isEmpty);
      await settings.tapKey(tester, 'user-share-links-u2');
      expect(find.text('Their Book'), findsOneWidget);
      expect(find.text('Mine'), findsNothing);
      await settings.tapKey(tester, 'share-revoke-sl1');
      expect(s.share.links.last['state'], 'revoked');
      expect(jsonEncode(s.share.links.last['state']), '"revoked"');
    });
  });
}

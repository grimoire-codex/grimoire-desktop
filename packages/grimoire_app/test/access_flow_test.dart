import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/settings_helpers.dart';

Future<void> pickMenu(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

String? shownLevel(WidgetTester tester, String key) =>
    tester.widget<DropdownButton<String>>(find.byKey(Key(key))).value;

void main() {
  testWidgets('Access and Sign-in are the admin\'s alone', (tester) async {
    final player = server(role: 'player');
    await open(tester, player);
    expect(find.byKey(const Key('area-access')), findsNothing);
    expect(find.byKey(const Key('area-sign-in')), findsNothing);
    expect(player.requests.where((r) => r.url.path == '/api/settings'), isEmpty);
  });

  testWidgets('category restrictions save at once and go back when refused', (tester) async {
    final s = server();
    s.settings.values['restricted_categories'] = {'adventure': 'gm', 'zines': 'admin'};
    await open(tester, s);
    await tester.enterText(find.byKey(const Key('settings-search')), 'supplements');
    await tester.pumpAndSettle();
    await tapKey(tester, 'hit-category-access');

    // Core and character sheets can't be restricted, so aren't offered; a
    // stored category the list doesn't know still shows to be lifted.
    expect(find.byKey(const Key('category-core')), findsNothing);
    expect(find.byKey(const Key('category-character-sheet')), findsNothing);
    expect(shownLevel(tester, 'category-adventure'), 'gm');
    expect(shownLevel(tester, 'category-map'), 'open');
    expect(shownLevel(tester, 'category-zines'), 'admin');
    expect(find.text('Adventures & Modules'), findsOneWidget);

    await pickMenu(tester, 'category-map', 'Admins only');
    expectWrote(s, 'PATCH /api/settings', {
      'restricted_categories': {'adventure': 'gm', 'zines': 'admin', 'map': 'admin'},
    });
    expect(shownLevel(tester, 'category-map'), 'admin');
    expect(find.text('Saved'), findsOneWidget);

    // Back to Everyone takes it out of the map.
    await pickMenu(tester, 'category-adventure', 'Everyone');
    expectWrote(s, 'PATCH /api/settings', {
      'restricted_categories': {'zines': 'admin', 'map': 'admin'},
    });

    // A refusal puts the old level back and says why.
    s.settings.pinned.add('restricted_categories');
    await pickMenu(tester, 'category-homebrew', 'GMs and admins only');
    expect(shownLevel(tester, 'category-homebrew'), 'open');
    expect(
      find.text('Not saved - restricted_categories is locked by an environment variable'),
      findsOneWidget,
    );
  });

  testWidgets('folder restrictions: listed, picked from the library, changed and lifted', (
    tester,
  ) async {
    final s = server();
    s.settings.rules['books/Gone'] = (level: 'admin', books: 0);
    s.settings.truncated.add('books');
    await open(tester, s, area: 'access');

    final gone = find.byKey(const Key('folder-rule-books/Gone'));
    expect(find.descendant(of: gone, matching: find.text('0 books')), findsOneWidget);
    expect(find.descendant(of: gone, matching: find.text('Folder not found')), findsOneWidget);
    expect(shownLevel(tester, 'folder-level-books/Gone'), 'admin');

    await tapKey(tester, 'restrict-folder');
    // books/ opens at the start; only folders inside it or armory/ can be picked.
    expect(find.byKey(const Key('folder-books/Mothership')), findsOneWidget);
    expect(find.byKey(const Key('folder-loose.pdf')), findsNothing);
    expect(find.textContaining('Not every folder here is listed'), findsOneWidget);
    final restrict = find.byKey(const Key('folder-restrict'));
    expect(tester.widget<FilledButton>(restrict).onPressed, isNull);
    await tester.tap(find.byKey(const Key('folder-maps')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder-maps/Dungeons')), findsOneWidget);
    expect(tester.widget<FilledButton>(restrict).onPressed, isNull);

    await tester.tap(find.byKey(const Key('expand-books/Mothership')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-books/Mothership/GM Only')));
    await tester.pumpAndSettle();
    expect(find.text('books/Mothership/GM Only'), findsOneWidget);
    await pickMenu(tester, 'folder-new-level', 'Admins only');
    await tester.tap(restrict);
    await tester.pumpAndSettle();
    expectWrote(s, 'PUT /api/settings/folder-access', {
      'path': 'books/Mothership/GM Only',
      'level': 'admin',
    });
    final rule = find.byKey(const Key('folder-rule-books/Mothership/GM Only'));
    expect(find.descendant(of: rule, matching: find.text('2 books')), findsOneWidget);
    expect(find.text('books/Mothership/GM Only is now admins only.'), findsOneWidget);

    // A path typed by hand, for a folder the tree couldn't list; one outside
    // the book collections can't be restricted.
    await tapKey(tester, 'restrict-folder');
    await tester.enterText(find.byKey(const Key('folder-path')), 'maps/Dungeons');
    await tester.pumpAndSettle();
    expect(find.text('Only folders inside books/ or armory/ can be restricted.'), findsOneWidget);
    expect(tester.widget<FilledButton>(restrict).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('folder-path')), 'books/Nowhere');
    await tester.pumpAndSettle();
    await tester.tap(restrict);
    await tester.pumpAndSettle();
    expect(find.text('That folder does not exist.'), findsOneWidget);

    await pickMenu(tester, 'folder-level-books/Mothership/GM Only', 'GMs and admins only');
    expectWrote(s, 'PUT /api/settings/folder-access', {
      'path': 'books/Mothership/GM Only',
      'level': 'gm',
    });
    expect(s.settings.rules['books/Mothership/GM Only']!.level, 'gm');

    await tapKey(tester, 'lift-folder-books/Gone');
    expect(find.textContaining('Its books become visible to everyone again'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).last.$1, 'DELETE /api/settings/folder-access');
    expect(
      s.requests.lastWhere((r) => r.method == 'DELETE').url.queryParameters['path'],
      'books/Gone',
    );
    expect(gone, findsNothing);
  });

  testWidgets('campaign uploads come from the UI settings and save as they change', (tester) async {
    final s = server();
    s.uiSettings
      ..['campaign_uploads_disabled'] = true
      ..['campaign_upload_max_file_mb'] = 25
      ..['campaign_upload_max_total_mb'] = 0;
    await open(tester, s, area: 'access');

    final off = find.byKey(const Key('switch-campaign_uploads_disabled'));
    expect(tester.widget<SwitchListTile>(off).value, isTrue);
    final perFile = find.byKey(const Key('limit-campaign_upload_max_file_mb'));
    final perCampaign = find.byKey(const Key('limit-campaign_upload_max_total_mb'));
    expect(tester.widget<TextField>(perFile).controller!.text, '25');

    await tester.tap(off);
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'campaign_uploads_disabled': false});
    expect(tester.widget<SwitchListTile>(off).value, isFalse);

    // A limit saves on Return, and on leaving its box.
    await tester.enterText(perFile, '50');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'campaign_upload_max_file_mb': 50});
    expect(s.uiSettings['campaign_upload_max_file_mb'], 50);
    // Saved once, not again as the box lost focus with Return.
    expect(writes(s).where((w) => '${w.$2}'.contains('max_file_mb')), hasLength(1));

    // Each box saves when it is left, too.
    await tester.enterText(perFile, '75');
    await tester.ensureVisible(perCampaign);
    await tester.pumpAndSettle();
    await tester.tap(perCampaign);
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'campaign_upload_max_file_mb': 75});

    await tester.enterText(perCampaign, '200');
    await tester.pumpAndSettle();
    // Unsaved, it holds Settings open.
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await tester.tap(perFile);
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'campaign_upload_max_total_mb': 200});
    expect(find.text('Saved'), findsOneWidget);
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
  });

  testWidgets('every user\'s API keys, only while the server has them', (tester) async {
    final s = server()..uiSettings['api_keys_enabled'] = true;
    s.account.keys['k9'] = {
      'id': 'k9',
      'user_id': 'u2',
      'name': 'Homepage',
      'prefix': 'grim_abc',
      'username': 'sam',
      'kind': 'key',
      'permissions': {'stats': 'read'},
      'created_at': '2026-12-01T10:00:00',
      'expired': false,
    };
    await open(tester, s, area: 'access');
    expect(find.byKey(const Key('section-all-keys')), findsOneWidget);
    expect(find.textContaining('Owner: sam'), findsOneWidget);
    expect(
      s.requests.any((r) => r.url.path == '/api/api-keys' && r.url.query == 'all=true'),
      isTrue,
    );
  });

  testWidgets('no API key section while the server has none', (tester) async {
    await open(tester, server(), area: 'access');
    expect(find.byKey(const Key('section-all-keys')), findsNothing);
  });

  testWidgets('a device connected with an API key isn\'t offered API keys', (tester) async {
    final s = server()..uiSettings['api_keys_enabled'] = true;
    await open(
      tester,
      s,
      area: 'access',
      credentials: const Credentials(apiKey: 'good-key'),
    );
    expect(find.byKey(const Key('keys-need-session')), findsOneWidget);
    expect(s.requests.where((r) => r.url.path.startsWith('/api/api-keys')), isEmpty);
  });
}

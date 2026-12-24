import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_catalogue.dart';
import 'support/fakes.dart';
import 'support/settings_helpers.dart';

/// The body of the last [call] made.
Object? sent(FakeGrimoire s, String call) => writes(s).lastWhere((w) => w.$1 == call).$2;

Future<void> confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('confirm')));
  await tester.pumpAndSettle();
}

Finder inKey(String key, Finder f) => find.descendant(of: find.byKey(Key(key)), matching: f);

void main() {
  testWidgets('Catalogue and Add-ons are the admin\'s alone', (tester) async {
    final player = server(role: 'player');
    await open(tester, player);
    expect(find.byKey(const Key('area-catalogue')), findsNothing);
    expect(find.byKey(const Key('area-addons')), findsNothing);
  });

  testWidgets('Grimoire Codex DB, off: says how it is turned on', (tester) async {
    final s = server();
    s.catalogue.codexEnabled = false;
    await open(tester, s, area: 'catalogue');
    expect(find.byKey(const Key('codex-off')), findsOneWidget);
    expect(s.requests.where((r) => r.url.path == '/api/codex/settings'), isEmpty);
  });

  testWidgets('Grimoire Codex DB: address, hashes, the collection, and a test', (tester) async {
    final s = server();
    await open(tester, s, area: 'catalogue');
    await tester.enterText(find.byKey(const Key('codex-url')), 'http://db.local');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('must start with https://'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('codex-url')), 'https://db.local');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expectWrote(s, 'PUT /api/codex/settings', {'url': 'https://db.local'});

    await tapKey(tester, 'codex-send_hashes');
    expectWrote(s, 'PUT /api/codex/settings', {'send_hashes': true});

    // Switched on, the collection syncs at once.
    await tapKey(tester, 'codex-sync_collection');
    expect(sent(s, 'PUT /api/codex/settings'), {'sync_collection': true});
    expect(writes(s).last.$1, 'POST /api/codex/collection/sync');
    expect(
      find.text(
        'Books marked: 12. Systems marked: 3. 1 linked record is no longer in Grimoire Codex DB.',
      ),
      findsOneWidget,
    );

    await tapKey(tester, 'codex-test');
    expect(find.text('Connected as gm (editor).'), findsOneWidget);
    s.catalogue.codexReachable = false;
    await tapKey(tester, 'codex-test');
    expect(find.text('Could not reach Grimoire Codex DB.'), findsOneWidget);
  });

  testWidgets('Grimoire Codex DB settings the environment pins', (tester) async {
    final s = server();
    s.catalogue.codex['locked'] = ['url', 'send_hashes'];
    await open(tester, s, area: 'catalogue');
    expect(tester.widget<TextField>(find.byKey(const Key('codex-url'))).enabled, isFalse);
    expect(find.text('Set by GRIMOIRE_CODEX_DB_URL in the environment.'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byKey(const Key('codex-send_hashes'))).onChanged,
      isNull,
    );
  });

  testWidgets('genres: shown on request, as a tree, added under another, removed', (tester) async {
    final s = server();
    await open(tester, s, area: 'catalogue');
    expect(find.byKey(const Key('lookup-genres-dark')), findsNothing);
    await tapKey(tester, 'lookup-toggle-genres');
    expect(find.text('Show all 3'), findsNothing);
    // Dark fantasy sits under Fantasy, and before Horror.
    final y = [
      for (final id in ['fantasy', 'dark', 'horror'])
        tester.getTopLeft(find.byKey(Key('lookup-genres-$id'))).dy,
    ];
    expect(y, [...y]..sort());
    expect(inKey('lookup-genres-dark', find.text('└ ')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('lookup-name-genres')), 'Grimdark');
    await tapKey(tester, 'lookup-parent');
    await tester.tap(find.text('Fantasy').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'lookup-add-genres');
    expectWrote(s, 'POST /api/genres', {'name': 'Grimdark', 'parent_id': 'fantasy'});
    expect(find.text('Added Grimdark.'), findsOneWidget);
    expect(find.text('Grimdark'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('lookup-name-genres')), 'fantasy');
    await tapKey(tester, 'lookup-add-genres');
    expect(find.text('Not added - "fantasy" already exists.'), findsOneWidget);

    // Unused: removed at once. In use: asked first, then forced.
    await tapKey(tester, 'lookup-remove-genres-dark');
    Uri lastDelete() => s.requests.lastWhere((r) => r.method == 'DELETE').url;
    expect(lastDelete().path, '/api/genres/dark');
    expect(lastDelete().queryParameters, isEmpty);
    await tapKey(tester, 'lookup-remove-genres-horror');
    expect(
      find.text('"Horror" is used by 4 items. Removing it takes it off them.'),
      findsOneWidget,
    );
    await confirm(tester);
    expect(lastDelete().path, '/api/genres/horror');
    expect(lastDelete().queryParameters['force'], 'true');
    expect(find.byKey(const Key('lookup-genres-horror')), findsNothing);
  });

  testWidgets('a genre with sub-genres says they go with it', (tester) async {
    final s = server();
    s.catalogue.lists['genres']!.add({
      'id': 'gothic',
      'name': 'Gothic',
      'parent_id': 'dark',
      'is_default': false,
      'sort_order': 0,
    });
    await open(tester, s, area: 'catalogue');
    await tapKey(tester, 'lookup-toggle-genres');
    await tapKey(tester, 'lookup-remove-genres-fantasy');
    expect(find.text('Its 2 sub-genres go with it: Dark fantasy, Gothic.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.requests.where((r) => r.method == 'DELETE'), isEmpty);
    await tapKey(tester, 'lookup-remove-genres-dark');
    expect(find.text('Its sub-genre goes with it: Gothic.'), findsOneWidget);
    await confirm(tester);
    expect(s.requests.lastWhere((r) => r.method == 'DELETE').url.path, '/api/genres/dark');
  });

  testWidgets('a removal in use can be called off', (tester) async {
    final s = server();
    s.catalogue.usage['ogl'] = 1;
    await open(tester, s, area: 'catalogue');
    await tapKey(tester, 'lookup-toggle-licenses');
    await tapKey(tester, 'lookup-remove-licenses-ogl');
    expect(
      find.text('"OGL 1.0a" is used by 1 item. Removing it takes it off them.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.catalogue.lists['licenses'], hasLength(1));
    expect(find.byKey(const Key('lookup-licenses-ogl')), findsOneWidget);
  });

  testWidgets('dice and materials, by group; a flat list added to', (tester) async {
    final s = server();
    await open(tester, s, area: 'catalogue');
    await tapKey(tester, 'lookup-toggle-dice-materials');
    expect(find.text('Dice'), findsWidgets);
    expect(find.text('Cards'), findsWidgets);
    await tester.enterText(find.byKey(const Key('lookup-name-dice-materials')), 'Runes');
    await tapKey(tester, 'lookup-group');
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'lookup-add-dice-materials');
    expectWrote(s, 'POST /api/dice-materials', {'name': 'Runes', 'group': 'Other'});

    await tester.enterText(
      find.byKey(const Key('lookup-name-parent-systems')),
      'Dungeons & Dragons',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expectWrote(s, 'POST /api/parent-systems', {'name': 'Dungeons & Dragons'});
    expect(find.byKey(const Key('lookup-parent-systems-n2')), findsOneWidget);
  });

  testWidgets('sidecars: chosen, saved, then written into the library', (tester) async {
    final s = server();
    await open(tester, s, area: 'catalogue');
    final export = find.byKey(const Key('sidecar-export'));
    await tester.ensureVisible(export);
    expect(tester.widget<OutlinedButton>(export).onPressed, isNull);
    expect(find.text('Choose and save a format first.'), findsOneWidget);

    await tapKey(tester, 'sidecar-yaml');
    await tapKey(tester, 'sidecar-opf');
    await tapKey(tester, 'sidecar-covers');
    // Ticked but not saved: the export waits.
    expect(tester.widget<OutlinedButton>(export).onPressed, isNull);
    expect(find.text('Choose and save a format first.'), findsOneWidget);
    await tapKey(tester, 'area-addons');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'sidecar-save');
    expectWrote(s, 'PUT /api/maintenance/sidecars/settings', {
      'covers': true,
      'formats': ['opf', 'yaml'],
      'overwrite_foreign': false,
    });
    await tapKey(tester, 'sidecar-export');
    expect(
      find.text('Wrote 20 sidecar files. 10 covers. 2 skipped (not written by Grimoire).'),
      findsOneWidget,
    );
    s.catalogue.libraryReadOnly = true;
    await tapKey(tester, 'sidecar-export');
    expect(find.text('The library is read-only, so no files were written.'), findsOneWidget);
    // A change after saving holds the export back until it is saved too.
    await tapKey(tester, 'sidecar-nfo');
    expect(tester.widget<OutlinedButton>(export).onPressed, isNull);
    expect(find.text('Save the changes to export with them.'), findsOneWidget);
  });

  testWidgets('a plain add-on installs at once, and is turned off and removed', (tester) async {
    final s = server();
    s.catalogue.available.addAll([
      FakeCatalogue.addon('isbn', 'ISBN lookup'),
      FakeCatalogue.addon('dndb', 'D&D Beyond', kind: 'character-importer'),
    ]);
    await open(tester, s, area: 'addons');
    // Each kind in its own list.
    final importers = tester.getTopLeft(find.text('Character importers')).dy;
    expect(tester.getTopLeft(find.byKey(const Key('addon-isbn'))).dy < importers, isTrue);
    expect(tester.getTopLeft(find.byKey(const Key('addon-dndb'))).dy > importers, isTrue);
    expect(inKey('addon-isbn', find.text('grimoire-codex/community-add-ons')), findsOneWidget);

    await tapKey(tester, 'addon-install-isbn');
    expect(find.byKey(const Key('addon-dialog')), findsNothing);
    expectWrote(s, 'POST /api/addons/isbn/install', {
      'approve_script': false,
      'index_url': FakeCatalogue.defaultIndex,
    });
    expect(find.text('Installed ISBN lookup.'), findsOneWidget);
    expect(find.byKey(const Key('addon-enabled-isbn')), findsOneWidget);

    await tapKey(tester, 'addon-enabled-isbn');
    expectWrote(s, 'PATCH /api/addons/isbn', {'enabled': false});
    await tapKey(tester, 'addon-remove-isbn');
    await confirm(tester);
    expect(writes(s).last.$1, 'DELETE /api/addons/isbn');
    expect(find.text('Removed ISBN lookup.'), findsOneWidget);
    expect(find.byKey(const Key('addon-install-isbn')), findsOneWidget);
  });

  testWidgets('an add-on that runs code: what it does asked, then scripts allowed', (tester) async {
    final s = server();
    s.catalogue.available.add(
      FakeCatalogue.addon(
        'store',
        'Store scraper',
        script: true,
        env: ['STORE_API_KEY'],
        index: 'https://raw.githubusercontent.com/someone/addons/main/index.json',
        changelog: [
          {
            'version': '1.0.0',
            'changes': ['First release'],
          },
        ],
      ),
    );
    s.catalogue.indexUrls.add('https://raw.githubusercontent.com/someone/addons/main/index.json');
    await open(tester, s, area: 'addons');
    expect(inKey('addon-store', find.text('Runs code')), findsOneWidget);

    await tapKey(tester, 'addon-install-store');
    expect(find.byKey(const Key('addon-dialog')), findsOneWidget);
    expect(find.text('• First release'), findsOneWidget);
    expect(find.byKey(const Key('addon-unverified')), findsOneWidget);
    expect(find.text('It can read these environment variables: STORE_API_KEY'), findsOneWidget);
    final go = find.byKey(const Key('addon-confirm'));
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    await tester.tap(find.byKey(const Key('addon-understand')));
    await tester.pumpAndSettle();
    await tester.tap(go);
    await tester.pumpAndSettle();
    expect(sent(s, 'POST /api/addons/store/install'), {
      'approve_script': true,
      'index_url': 'https://raw.githubusercontent.com/someone/addons/main/index.json',
    });
    // Installed, it can't run until scripts are allowed.
    expect(find.text('Add-on scripts are turned off.'), findsOneWidget);
    await tapKey(tester, 'addons-scripts');
    expectWrote(s, 'PATCH /api/addons/settings', {'allow_scripts': true});
    expect(find.text('Add-on scripts are turned off.'), findsNothing);
  });

  testWidgets('code is asked about even with nothing new to read', (tester) async {
    final s = server();
    s.catalogue.available.add(
      FakeCatalogue.addon('dndb', 'D&D Beyond', kind: 'character-importer', script: true),
    );
    await open(tester, s, area: 'addons');
    await tapKey(tester, 'addon-install-dndb');
    expect(find.byKey(const Key('addon-dialog')), findsOneWidget);
    expect(find.byKey(const Key('addon-unverified')), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(writes(s), isEmpty);
  });

  testWidgets('updates: one at a time, or every one, with what failed', (tester) async {
    final s = server();
    s.catalogue
      ..available.addAll([
        FakeCatalogue.addon('isbn', 'ISBN lookup', version: '2.0.0'),
        FakeCatalogue.addon('wiki', 'Wiki scraper', version: '3.0.0'),
      ])
      ..installed['isbn'] = {...FakeCatalogue.addon('isbn', 'ISBN lookup'), 'enabled': true}
      ..installed['wiki'] = {...FakeCatalogue.addon('wiki', 'Wiki scraper'), 'enabled': true}
      ..installFails['wiki'] = 'checksum mismatch';
    await open(tester, s, area: 'addons');
    expect(inKey('addon-isbn', find.text('v2.0.0 available')), findsOneWidget);
    expect(find.text('Update all (2)'), findsOneWidget);
    await tapKey(tester, 'addons-update-all');
    expect(find.text('Updated 1 add-on. wiki: checksum mismatch'), findsOneWidget);
    expect(find.text('Update all (1)'), findsOneWidget);
    await tapKey(tester, 'addon-update-wiki');
    expect(find.text('checksum mismatch'), findsOneWidget);
  });

  testWidgets('an add-on offered by two sources can be had from either', (tester) async {
    final s = server();
    const other = 'https://addons.example.org/index.json';
    s.catalogue
      ..indexUrls.add(other)
      ..available.add(
        FakeCatalogue.addon('isbn', 'ISBN lookup', sources: [FakeCatalogue.defaultIndex, other]),
      );
    await open(tester, s, area: 'addons');
    await tapKey(tester, 'addon-from-isbn');
    await tester.tap(find.text('addons.example.org').last);
    await tester.pumpAndSettle();
    expect(sent(s, 'POST /api/addons/isbn/install'), {'approve_script': false, 'index_url': other});
  });

  testWidgets('add-on sources: added, refused, reset, and given a token', (tester) async {
    final s = server();
    s.catalogue.refreshErrors = [
      {'url': 'https://gone.example/index.json', 'error': '404'},
    ];
    await open(tester, s, area: 'addons');
    await tapKey(tester, 'addons-refresh');
    expect(
      find.text('Add-on index refreshed. https://gone.example/index.json: 404'),
      findsOneWidget,
    );

    await tapKey(tester, 'addon-sources');
    expect(find.text('Using the community add-on index'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byKey(const Key('source-reset'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('source-new')), 'http://plain.example/index.json');
    await tester.pumpAndSettle();
    await tapKey(tester, 'source-add');
    expect(find.text('Add-on sources must be https:// addresses.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('source-new')), 'https://mine.example/index.yaml');
    await tester.pumpAndSettle();
    await tapKey(tester, 'source-add');
    expectWrote(s, 'PATCH /api/addons/settings', {
      'index_urls': [FakeCatalogue.defaultIndex, 'https://mine.example/index.yaml'],
    });
    expect(find.text('mine.example'), findsOneWidget);

    // A token for the private one.
    await tapKey(tester, 'source-token-1');
    await tester.enterText(find.byKey(const Key('token-value')), 'secret-token');
    await tester.enterText(find.byKey(const Key('token-header')), 'PRIVATE-TOKEN');
    await tester.pumpAndSettle();
    await tapKey(tester, 'token-save');
    expectWrote(s, 'PUT /api/addons/sources/credential', {
      'url': 'https://mine.example/index.yaml',
      'token': 'secret-token',
      'header': 'PRIVATE-TOKEN',
    });
    expect(inKey('source-1', find.text('Private')), findsOneWidget);
    await tapKey(tester, 'source-token-1');
    await tapKey(tester, 'token-remove');
    expect(inKey('source-1', find.text('Private')), findsNothing);

    await tapKey(tester, 'source-reset');
    await confirm(tester);
    expectWrote(s, 'PATCH /api/addons/settings', {
      'index_urls': [FakeCatalogue.defaultIndex],
    });
    expect(find.text('mine.example'), findsNothing);
  });

  testWidgets('content packs: read again, and uninstalled', (tester) async {
    final s = server();
    s.catalogue
      ..packs.add({
        'pack_id': 'srd',
        'name': 'SRD 5.1',
        'version': '1.2',
        'schema_id': 'dnd5e',
        'entry_count': 412,
        'description': 'The 5e system reference.',
        'attribution': 'Wizards of the Coast',
        'license': 'CC-BY-4.0',
        'license_url': 'https://creativecommons.org/licenses/by/4.0/',
      })
      ..packOnDisk = {
        'pack_id': 'homebrew',
        'name': 'House rules',
        'version': '0.1',
        'schema_id': 'dnd5e',
        'entry_count': 1,
      };
    await open(tester, s, area: 'addons');
    expect(find.text('v1.2 · dnd5e · 412 entries'), findsOneWidget);
    expect(find.text('CC-BY-4.0'), findsOneWidget);
    await tapKey(tester, 'packs-reload');
    expect(find.text('v0.1 · dnd5e · 1 entry'), findsOneWidget);
    await tapKey(tester, 'pack-uninstall-srd');
    expect(find.textContaining('Characters keep their references'), findsOneWidget);
    await confirm(tester);
    expect(writes(s).last.$1, 'DELETE /api/rulesets/packs/srd');
    expect(find.byKey(const Key('pack-srd')), findsNothing);
  });
}

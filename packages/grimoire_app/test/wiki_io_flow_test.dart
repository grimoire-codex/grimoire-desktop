import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/campaigns/wiki/wiki_io.dart';

import 'support/fakes.dart';

/// Campaign c1 run by u1 (the signed-in user unless `me` says otherwise),
/// with player p1 and one note.
FakeGrimoire table({bool group = true, bool archived = false}) {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign(
        'c1',
        name: 'Fridays',
        group: group,
        archived: archived,
        players: [if (group) FakeGrimoire.player('p1')],
      ),
    );
  s.wiki.add('c1', 'Keep', id: 'keep', body: 'A keep.');
  return s;
}

const player = {'id': 'p1', 'username': 'p1', 'role': 'player', 'campaign_access': true};

class Picks {
  Upload? noteFile;
  NoteFolder? folder;
  Upload? templateFile;
  final saved = <(String, Uint8List)>[];
}

Future<Picks> open(WidgetTester tester, FakeGrimoire s) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final picks = Picks();
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      noteDrafts: MemoryNoteDraftStore(),
      pickNoteFile: () async => picks.noteFile,
      pickNoteFolder: () async => picks.folder,
      pickTemplateFile: () async => picks.templateFile,
      saveBytes: (name, bytes) async {
        picks.saved.add((name, bytes));
        return '/tmp/$name';
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  if (s.campaigns.single['is_archived'] == true) await tapKey(tester, 'show-archived');
  await tester.tap(find.byKey(const Key('campaign-c1')));
  await tester.pumpAndSettle();
  await tapKey(tester, 'campaign-notes');
  return picks;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

List<(String, Object?)> wikiWrites(FakeGrimoire s) => [
  for (final w in s.campaignWrites)
    if (w.$1.contains('/wiki')) w,
];

Upload md(String name, String text) =>
    Upload(utf8.encode(text), filename: name, contentType: 'application/octet-stream');

Finder inDialog(Finder f) =>
    find.descendant(of: find.byKey(const Key('templates-dialog')), matching: f);

/// A two-folder community catalogue: Generic, and one for Cairn.
List<Map<String, Object?>> catalogue() => [
  {
    'path': '',
    'name': 'Generic',
    'templates': [
      {
        'id': 'tavern',
        'name': 'Tavern',
        'category': 'Locations',
        'description': 'A place to drink.',
        'author': 'Ada',
        'system': '',
        'index_url': 'https://a.example/index.json',
        'available_in': [
          {'index_url': 'https://a.example/index.json', 'version': '1'},
          {'index_url': 'https://b.example/index.json', 'version': '1'},
        ],
      },
    ],
  },
  {
    'path': 'cairn',
    'name': 'Cairn',
    'templates': [
      {
        'id': 'warden',
        'name': 'Warden notes',
        'category': 'Sessions',
        'system': 'Cairn',
        'index_url': 'https://a.example/index.json',
        'available_in': [
          {'index_url': 'https://a.example/index.json', 'version': '1'},
        ],
      },
    ],
  },
];

void main() {
  group('export', () {
    testWidgets('saves the format chosen, under the name the server gives', (tester) async {
      final s = table();
      final picks = await open(tester, s);
      await tapKey(tester, 'wiki-export');
      expect(find.text('Single Markdown file'), findsOneWidget);
      expect(find.text('Every page in one document, for reading or printing.'), findsOneWidget);
      await tapKey(tester, 'wiki-export-json');
      expect(s.wiki.io.exports, ['json']);
      expect(picks.saved.single.$1, 'the-keep-wiki.json');
      expect(utf8.decode(picks.saved.single.$2), 'export:json');
      expect(find.text('Saved to /tmp/the-keep-wiki.json'), findsOneWidget);
    });

    testWidgets('a player exports but neither imports nor uses templates', (tester) async {
      final s = table()..me = player;
      final picks = await open(tester, s);
      expect(find.byKey(const Key('wiki-import')), findsNothing);
      expect(find.byKey(const Key('wiki-templates')), findsNothing);
      await tapKey(tester, 'wiki-export');
      await tapKey(tester, 'wiki-export-md');
      expect(picks.saved.single.$1, 'the-keep-wiki.zip');
    });

    testWidgets('an archived campaign still exports, but takes nothing in', (tester) async {
      final s = table(archived: true);
      await open(tester, s);
      expect(find.byKey(const Key('wiki-export')), findsOneWidget);
      expect(find.byKey(const Key('wiki-import')), findsNothing);
      expect(find.byKey(const Key('wiki-templates')), findsNothing);
    });

    testWidgets('a cancelled save writes nothing and says nothing', (tester) async {
      final s = table();
      final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
      tester.view.physicalSize = const Size(1500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        testApp(
          store: store,
          servers: {'grimoire.example': s},
          noteDrafts: MemoryNoteDraftStore(),
          saveBytes: (name, bytes) async => null,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Campaigns'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('campaign-c1')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'campaign-notes');
      await tapKey(tester, 'wiki-export');
      await tapKey(tester, 'wiki-export-mdfile');
      expect(s.wiki.io.exports, ['mdfile']);
      expect(find.textContaining('Saved to'), findsNothing);
    });
  });

  group('import', () {
    testWidgets('a file adds its pages and the tree shows them', (tester) async {
      final s = table();
      final picks = await open(tester, s);
      picks.noteFile = md('harbor.md', '---\ntitle: Harbor\n---\n\nShips.');
      await tapKey(tester, 'wiki-import');
      expect(find.textContaining('Existing pages are never overwritten'), findsOneWidget);
      await tapKey(tester, 'import-file');
      expect(find.text('Imported 1 page.'), findsOneWidget);
      expect(s.wiki.io.imports.single.single.path, 'harbor.md');
      await tapKey(tester, 'import-close');
      expect(find.byKey(const Key('import-dialog')), findsNothing);
      expect(find.text('Harbor'), findsOneWidget);
    });

    testWidgets('a folder sends every file with its path, and nests the pages', (tester) async {
      final s = table();
      final picks = await open(tester, s);
      picks.folder = NoteFolder([
        (path: 'Vault/Places/Waterdeep.md', bytes: utf8.encode('# Waterdeep')),
        (path: 'Vault/Lore.md', bytes: utf8.encode('Old tales.')),
      ]);
      await tapKey(tester, 'wiki-import');
      await tapKey(tester, 'import-folder');
      expect(find.text('Imported 4 pages.'), findsOneWidget);
      expect(
        [for (final f in s.wiki.io.imports.single) f.path],
        ['Vault/Places/Waterdeep.md', 'Vault/Lore.md'],
      );
      await tapKey(tester, 'import-close');
      final vault = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'Vault');
      final places = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'Places');
      expect(places['parent_id'], vault['id']);
      expect(find.text('Vault'), findsOneWidget);
    });

    testWidgets('a folder too big, or the server refusing, says why and stays open', (
      tester,
    ) async {
      final s = table();
      final picks = await open(tester, s);
      picks.folder = const NoteFolder([], problem: 'That folder has no Markdown files in it.');
      await tapKey(tester, 'wiki-import');
      await tapKey(tester, 'import-folder');
      expect(find.text('That folder has no Markdown files in it.'), findsOneWidget);
      expect(s.wiki.io.imports, isEmpty);

      s.wiki.io.importError = 'Unrecognised JSON format';
      picks.noteFile = md('odd.json', '{}');
      await tapKey(tester, 'import-file');
      expect(find.text('Unrecognised JSON format'), findsOneWidget);
      expect(find.byKey(const Key('import-file')), findsOneWidget);
      // Nothing picked: nothing sent.
      picks.noteFile = null;
      await tapKey(tester, 'import-file');
      expect(s.wiki.io.imports, hasLength(1));
    });
  });

  group('reading a folder', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('vault');
      Future<void> put(String rel, String text) async {
        final f = File('${dir.path}/$rel');
        await f.parent.create(recursive: true);
        await f.writeAsString(text);
      }

      await put('Places/Waterdeep.md', '# W');
      await put('Places/Cities/Baldur.markdown', '# B');
      await put('Lore.txt', 'Old.');
      await put('map.png', 'not text');
      await put('.obsidian/templates/npc.md', '# not a note');
      await put('.trash/old.md', '# gone');
    });
    tearDown(() => dir.delete(recursive: true));

    test('takes Markdown and text under the folder, named from it', () async {
      final folder = await readNoteFolder(dir.path);
      final top = dir.uri.pathSegments.where((p) => p.isNotEmpty).last;
      expect(folder.problem, isNull);
      expect(
        [for (final f in folder.files) f.path],
        ['$top/Lore.txt', '$top/Places/Cities/Baldur.markdown', '$top/Places/Waterdeep.md'],
      );
      expect(utf8.decode(folder.files.first.bytes), 'Old.');
    });

    test('more files, or more bytes, than one import takes are refused before sending', () async {
      final many = await Directory('${dir.path}/Many').create();
      for (var i = 0; i <= wikiImportMaxFiles; i++) {
        await File('${many.path}/n$i.md').writeAsString('x');
      }
      final tooMany = await readNoteFolder(many.path);
      expect(tooMany.files, isEmpty);
      expect(tooMany.problem, contains('more than 2000 Markdown files'));

      final big = await Directory('${dir.path}/Big').create();
      await File('${big.path}/a.md').writeAsBytes(Uint8List(wikiImportMaxBytes ~/ 2));
      await File('${big.path}/b.md').writeAsBytes(Uint8List(wikiImportMaxBytes ~/ 2 + 1));
      final tooBig = await readNoteFolder(big.path);
      expect(tooBig.files, isEmpty);
      expect(tooBig.problem, contains('more than 25 MB'));
      // Exactly the limit is fine.
      await File('${big.path}/b.md').writeAsBytes(Uint8List(wikiImportMaxBytes ~/ 2));
      expect((await readNoteFolder(big.path)).problem, isNull);
    });

    test('an empty folder says so', () async {
      final empty = await Directory('${dir.path}/Empty').create();
      final folder = await readNoteFolder(empty.path);
      expect(folder.files, isEmpty);
      expect(folder.problem, 'That folder has no Markdown files in it.');
    });
  });

  group('templates', () {
    testWidgets('write one, then start a page from it that saves only when asked', (tester) async {
      final s = table();
      await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      expect(find.textContaining('No templates yet.'), findsOneWidget);

      await tapKey(tester, 'templates-tab-create');
      await tapKey(tester, 'template-save');
      expect(find.text('Give the template a name.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('template-name')), 'NPC');
      await tapKey(tester, 'template-category');
      await tester.tap(find.text('New category…').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('template-new-category')), 'Villains');
      await tester.enterText(find.byKey(const Key('template-title')), 'New NPC');
      await tester.tap(inDialog(find.text('Public')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('template-body')), '## Wants\n');
      await tapKey(tester, 'template-save');

      final t = s.wiki.io.templates['c1']!.single;
      expect(t['name'], 'NPC');
      expect(t['category'], 'Villains');
      expect((t['defaults']! as Map)['title'], 'New NPC');
      expect((t['defaults']! as Map)['visibility'], 'group');
      expect(find.text('Created "NPC".'), findsOneWidget);
      expect(inDialog(find.text('Villains')), findsOneWidget);
      expect(inDialog(find.text('Created by you')), findsOneWidget);

      final before = wikiWrites(s).length;
      await tapKey(tester, 'template-use-${t['id']}');
      expect(find.byKey(const Key('templates-dialog')), findsNothing);
      final title = tester.widget<TextField>(find.byKey(const Key('editor-title')));
      expect(title.controller!.text, 'New NPC');
      expect(find.text('## Wants\n'), findsOneWidget);
      // Untouched, it is not saved behind the user's back.
      await tester.pump(const Duration(seconds: 5));
      expect(wikiWrites(s).length, before);

      await tapKey(tester, 'editor-save');
      final made = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'New NPC');
      expect(made['body'], '## Wants\n');
      expect(made['visibility'], 'group');
    });

    testWidgets('a template left untouched is dropped on Cancel without asking', (tester) async {
      final s = table();
      final t = s.wiki.io.addTemplate('c1', 'Shop', body: 'Stock', category: 'Locations');
      await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      await tapKey(tester, 'template-use-${t['id']}');
      await tapKey(tester, 'editor-cancel');
      expect(find.byKey(const Key('editor-title')), findsNothing);
      expect(s.wiki.pages['c1']!.where((p) => p['title'] == 'Shop'), isEmpty);
    });

    testWidgets('a map template opens a map page; a personal campaign keeps it the GM\'s', (
      tester,
    ) async {
      final s = table(group: false);
      final t = s.wiki.io.addTemplate(
        'c1',
        'Region',
        defaults: {'visibility': 'group', 'page_type': 'map'},
      );
      await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      await tapKey(tester, 'template-use-${t['id']}');
      expect(find.byKey(const Key('editor-map')), findsOneWidget);
      await tapKey(tester, 'editor-save');
      final made = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'Region');
      expect(made['page_type'], 'map');
      expect(made['visibility'], 'gm');
    });

    testWidgets('edit keeps what the form does not show; export and delete', (tester) async {
      final s = table();
      final t = s.wiki.io.addTemplate(
        'c1',
        'Region',
        body: 'Lands.',
        category: 'Locations',
        defaults: {'title': 'A region', 'page_type': 'map'},
      );
      final picks = await open(tester, s);
      await tapKey(tester, 'wiki-templates');

      await tapKey(tester, 'template-edit-${t['id']}');
      expect(
        tester.widget<TextField>(find.byKey(const Key('template-title'))).controller!.text,
        'A region',
      );
      await tester.enterText(find.byKey(const Key('template-name')), 'Realm');
      // A focused field scrolls back to its caret; a mouse user's click doesn't.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tapKey(tester, 'template-save');
      final patch = wikiWrites(s).last;
      expect(patch.$1, 'PATCH /api/campaigns/c1/wiki/templates/${t['id']}');
      final sent = (patch.$2! as Map).cast<String, Object?>();
      expect(sent['name'], 'Realm');
      expect(sent['category'], 'Locations');
      expect(sent['body'], 'Lands.');
      expect((sent['defaults']! as Map)['page_type'], 'map');
      expect((sent['defaults']! as Map)['title'], 'A region');
      expect(find.text('Saved "Realm".'), findsOneWidget);

      await tapKey(tester, 'template-export-${t['id']}');
      expect(picks.saved.single.$1, 'realm.zip');
      expect(find.text('Saved to /tmp/realm.zip'), findsOneWidget);

      await tapKey(tester, 'template-delete-${t['id']}');
      expect(find.textContaining('Pages already made from it stay as they are.'), findsOneWidget);
      await tapKey(tester, 'confirm');
      expect(s.wiki.io.templates['c1'], isEmpty);
      expect(find.textContaining('No templates yet.'), findsOneWidget);
    });

    testWidgets('upload a template file', (tester) async {
      final s = table();
      final picks = await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      picks.templateFile = md('quest.md', '## Hook\n');
      await tapKey(tester, 'template-upload');
      expect(s.wiki.io.templates['c1']!.single['name'], 'quest');
      expect(find.text('Added "quest".'), findsOneWidget);
      expect(inDialog(find.text('quest')), findsOneWidget);

      picks.templateFile = md('notes.pdf', '%PDF');
      await tapKey(tester, 'template-upload');
      expect(find.text('Upload a Markdown (.md) file or a template .zip'), findsOneWidget);
    });

    testWidgets('browse the catalogue: the system\'s folder opens, downloads and sources', (
      tester,
    ) async {
      final s = table();
      s.wiki.io
        ..catalogue = catalogue()
        ..campaignSystem = 'Cairn';
      await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      await tapKey(tester, 'templates-tab-browse');
      // Cairn's folder is open; Generic is not.
      expect(find.text('Warden notes'), findsOneWidget);
      expect(find.text('Tavern'), findsNothing);

      await tapKey(tester, 'catalogue-download-warden');
      expect(s.wiki.io.downloaded.single, (id: 'warden', indexUrl: 'https://a.example/index.json'));
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('Added "Warden notes" to your templates.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Download again'), findsOneWidget);

      await tapKey(tester, 'catalogue-folder-');
      expect(find.text('Tavern'), findsOneWidget);
      expect(find.text('By Ada'), findsOneWidget);
      await tapKey(tester, 'catalogue-sources-tavern');
      await tester.tap(find.text('From b.example'));
      await tester.pumpAndSettle();
      expect(s.wiki.io.downloaded.last, (id: 'tavern', indexUrl: 'https://b.example/index.json'));
      await tester.pump(const Duration(seconds: 3));

      await tapKey(tester, 'catalogue-refresh');
      expect(s.wiki.io.refreshes, 1);
      // The server remembers which it has.
      expect(find.text('Download again'), findsOneWidget);

      await tapKey(tester, 'templates-tab-mine');
      expect(inDialog(find.text('Warden notes')), findsOneWidget);
      expect(inDialog(find.text('Cairn')), findsOneWidget);
      expect(inDialog(find.text('Tavern')), findsOneWidget);
    });

    testWidgets('no Browse when downloads are off; a dead catalogue says so', (tester) async {
      final s = table();
      s.wiki.io.downloads = false;
      await open(tester, s);
      await tapKey(tester, 'wiki-templates');
      expect(find.byKey(const Key('templates-tab-browse')), findsNothing);
      await tapKey(tester, 'templates-close');

      s.wiki.io
        ..downloads = true
        ..catalogueError = "Couldn't read the catalogue";
      await tapKey(tester, 'wiki-templates');
      await tapKey(tester, 'templates-tab-browse');
      expect(find.text("Couldn't read the catalogue"), findsOneWidget);
      s.wiki.io
        ..catalogueError = null
        ..catalogue = catalogue();
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Generic'), findsOneWidget);
      expect(s.wiki.io.refreshes, 1);
    });
  });
}

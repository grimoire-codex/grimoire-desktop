import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:grimoire_app/characters/import/import_dialog.dart';

import 'support/fakes.dart';

Map<String, Object?> sheet(String id) =>
    jsonDecode(File('test/fixtures/sheets/$id.json').readAsStringSync()) as Map<String, Object?>;

FakeGrimoire server() => FakeGrimoire()..sheets['cairn'] = sheet('cairn');

Map<String, Object?> importer(
  String id, {
  bool url = false,
  List<Map<String, Object?>> inputs = const [],
}) => {
  'id': id,
  'name': id == 'pb' ? 'Pathbuilder' : 'Forge Steel',
  'sheet': 'cairn',
  'sheet_name': 'Cairn',
  'sheet_installed': true,
  'extensions': ['.json'],
  'accepts_files': true,
  'accepts_url': url,
  'url_hint': url ? 'https://pathbuilder2e.com/launch.html?build=123' : '',
  'inputs': inputs,
  'scope': 'server',
};

/// What an external import answers: a character on Cairn.
http.Response made(FakeGrimoire s, String name, {List<String> unmatched = const []}) {
  s.characters['x1'] = {
    'id': 'x1',
    'name': name,
    'schema_ref': 'cairn',
    'schema_name': 'Cairn',
    'data': <String, Object?>{},
    'editable': true,
    'owned': true,
    'status': 'active',
  };
  return FakeGrimoire.json({
    ...s.characters['x1']!,
    'importer_id': 'pb',
    'importer_name': 'Pathbuilder',
    'unmatched': unmatched,
  });
}

Future<void> openImport(WidgetTester tester, FakeGrimoire s, ImportFile? Function() file) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(
    testApp(store: store, servers: {'home.example': s}, pickImportFile: () async => file()),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Characters'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('import-character')));
  await tester.pumpAndSettle();
}

ImportFile text(String name, String body) => (name: name, text: body, size: body.length);

void main() {
  testWidgets('a Grimoire export imports through Grimoire and opens', (tester) async {
    final s = server();
    await openImport(
      tester,
      s,
      () => text('wren.json', jsonEncode({'schema_id': 'cairn', 'name': 'Wren', 'data': {}})),
    );
    expect(
      find.text("None installed yet, so only Grimoire's own character files can be imported."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('import-url')), findsNothing, reason: 'no importer takes links');
    await tester.tap(find.byKey(const Key('import-choose-file')));
    await tester.pumpAndSettle();
    expect(s.requests.any((r) => r.url.path == '/api/characters/import'), isTrue);
    expect(s.imports.single['payload'], containsPair('schema_id', 'cairn'));
    expect(find.byKey(const Key('import-dialog')), findsNothing);
    expect(find.text('Wren'), findsOneWidget);
    expect(find.text('Abilities'), findsOneWidget, reason: "the character's sheet opened");
  });

  testWidgets('a file that is not a character, or too big, is turned away here', (tester) async {
    final s = server();
    var file = text('notes.txt', 'just some notes');
    await openImport(tester, s, () => file);
    await tester.tap(find.byKey(const Key('import-choose-file')));
    await tester.pumpAndSettle();
    expect(find.text('That is not a Grimoire character file.'), findsOneWidget);

    file = (name: 'huge.json', text: '', size: 11 * 1024 * 1024);
    await tester.tap(find.byKey(const Key('import-choose-file')));
    await tester.pumpAndSettle();
    expect(find.text('That file is too large to import (10 MB at most).'), findsOneWidget);
    expect(s.imports, isEmpty);
  });

  testWidgets("another tool's file goes to its importer, and unmatched names are listed", (
    tester,
  ) async {
    final s = server()
      ..importers = {
        'importers': [importer('pb')],
        'available': <Object?>[],
      };
    s.onExternalImport = (_) => made(s, 'Kestrel', unmatched: ['Odd Feat', 'Strange Spell']);
    await openImport(tester, s, () => text('kestrel.json', '{"build": {"name": "Kestrel"}}'));
    await tester.tap(find.byKey(const Key('import-choose-file')));
    await tester.pumpAndSettle();
    expect(s.imports.single, {
      'text': '{"build": {"name": "Kestrel"}}',
      'filename': 'kestrel.json',
    });
    expect(find.byKey(const Key('import-unmatched')), findsOneWidget);
    expect(find.text('Imported with Pathbuilder'), findsOneWidget);
    expect(find.text('• Odd Feat'), findsOneWidget);
    expect(find.text('• Strange Spell'), findsOneWidget);
    await tester.tap(find.text('Open character'));
    await tester.pumpAndSettle();
    expect(find.text('Kestrel'), findsOneWidget);
    expect(find.text('Abilities'), findsOneWidget);
  });

  testWidgets('a link, then the key the importer asks for, and a retry', (tester) async {
    final s = server()
      ..importers = {
        'importers': [
          importer(
            'pb',
            url: true,
            inputs: [
              {
                'key': 'key',
                'label': 'API key',
                'secret': true,
                'required': false,
                'when': 'link',
                'help': 'For a private character.',
              },
            ],
          ),
          importer('fs'),
        ],
        'available': <Object?>[],
      };
    s.onExternalImport = (body) {
      if ((body['inputs'] as Map?)?['key'] == null) {
        return FakeGrimoire.json({
          'detail': {
            'message': 'Pathbuilder: this character is private - fill in API key',
            'importer_id': 'pb',
            'needs_input': ['key'],
          },
        }, 400);
      }
      return made(s, 'Kestrel');
    };
    await openImport(tester, s, () => null);
    expect(find.byKey(const Key('import-input-key')), findsNothing, reason: 'none chosen yet');
    await tester.enterText(find.byKey(const Key('import-url')), ' https://pathbuilder2e.com/x ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('import-link')));
    await tester.pumpAndSettle();
    expect(s.imports.first, {'url': 'https://pathbuilder2e.com/x'});

    // The dialog chose the importer that asked, and marks what it needs.
    expect(find.text('Pathbuilder: this character is private - fill in API key'), findsOneWidget);
    expect(find.text('Needed for this import'), findsOneWidget);
    expect(find.text('For Pathbuilder'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('import-input-key')), ' s3cret ');
    await tester.tap(find.byKey(const Key('import-retry')));
    await tester.pumpAndSettle();
    expect(s.imports.last, {
      'url': 'https://pathbuilder2e.com/x',
      'importer_id': 'pb',
      'inputs': {'key': 's3cret'},
    });
    expect(find.byKey(const Key('import-dialog')), findsNothing);
    expect(find.text('Kestrel'), findsOneWidget);
  });

  testWidgets('choosing an importer that takes no links hides the link field', (tester) async {
    final s = server()
      ..importers = {
        'importers': [importer('pb', url: true), importer('fs')],
        'available': <Object?>[],
      };
    await openImport(tester, s, () => null);
    expect(find.byKey(const Key('import-url')), findsOneWidget);
    await tester.tap(find.byKey(const Key('import-as')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forge Steel').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-url')), findsNothing);
  });

  testWidgets('importers: install one for yourself, see who can install the rest, remove it', (
    tester,
  ) async {
    final s = server()
      ..importers = {
        'importers': <Object?>[],
        'available': [
          {
            'id': 'fs',
            'name': 'Forge Steel',
            'version': '1.2',
            'sheet': 'cairn',
            'install_as': 'user',
          },
          {'id': 'pb', 'name': 'Pathbuilder', 'install_as': 'admin'},
          {'id': 'ws', 'name': 'Script Thing', 'install_as': 'settings'},
        ],
        'downloads_enabled': true,
      };
    await openImport(tester, s, () => null);
    expect(find.text('More importers'), findsOneWidget);
    expect(find.text('Ask an admin to install this'), findsOneWidget);
    expect(find.text("Install in Grimoire's Settings → Add-ons"), findsOneWidget);
    expect(find.text('v1.2 · builds on cairn'), findsOneWidget);

    await tester.tap(find.byKey(const Key('install-fs')));
    await tester.pumpAndSettle();
    expect(s.requests.last.url.path, '/api/characters/importers');
    expect(s.requests.any((r) => r.url.path == '/api/characters/importers/fs/install'), isTrue);
    expect(find.text('Installed importers (1)'), findsOneWidget);
    expect(find.byKey(const Key('install-fs')), findsNothing);

    await tester.tap(find.byKey(const Key('importers-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove-fs')));
    await tester.pumpAndSettle();
    expect(
      s.requests.any((r) => r.method == 'DELETE' && r.url.path.endsWith('/importers/fs')),
      isTrue,
    );
    expect(
      find.text("None installed yet, so only Grimoire's own character files can be imported."),
      findsOneWidget,
    );
  });

  testWidgets("an update waiting for your own importer opens the list to show it", (tester) async {
    final s = server()
      ..importers = {
        'importers': [
          {...importer('fs'), 'scope': 'user', 'version': '1.0', 'available_version': '1.1'},
        ],
        'available': <Object?>[],
        'downloads_enabled': true,
      };
    await openImport(tester, s, () => null);
    expect(find.text('Update to v1.1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('update-fs')));
    await tester.pumpAndSettle();
    expect(find.text('Update to v1.1'), findsNothing);
    expect(
      s.requests.where((r) => r.url.path == '/api/characters/importers/fs/install'),
      hasLength(1),
    );
  });
}

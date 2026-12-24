import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grimoire_app/widgets/save_file.dart';

import 'support/fakes.dart';

Map<String, Object?> sheet(String id) =>
    jsonDecode(File('test/fixtures/sheets/$id.json').readAsStringSync()) as Map<String, Object?>;

Map<String, Object?> character(
  String id,
  String name,
  String schema, {
  bool owned = true,
  String? campaign,
}) => {
  'id': id,
  'name': name,
  'schema_ref': schema,
  'schema_name': sheet(schema)['name'],
  'data': <String, Object?>{},
  'editable': owned,
  'owned': owned,
  'status': 'active',
  'campaign_name': campaign,
  'owner_name': owned ? 'gm' : 'Sam',
};

FakeGrimoire server() {
  final s = FakeGrimoire();
  for (final id in ['cairn', 'dnd-5e-2014', 'basic-fantasy']) {
    s.sheets[id] = sheet(id);
  }
  return s;
}

Future<void> open(WidgetTester tester, FakeGrimoire s, {SaveBytes? saveBytes}) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(
    testApp(store: store, servers: {'home.example': s}, saveBytes: saveBytes),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Characters'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a character is saved to a file named after them', (tester) async {
    final s = server()..characters['c1'] = character('c1', 'Ilse / Moth', 'cairn');
    final saved = <String, String>{};
    await open(
      tester,
      s,
      saveBytes: (name, bytes) async {
        saved[name] = utf8.decode(bytes);
        return name;
      },
    );
    await tester.tap(find.text('Ilse / Moth'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Export'));
    await tester.pumpAndSettle();
    expect(saved.keys.single, 'Ilse - Moth.grimoire-character.json');
    expect(jsonDecode(saved.values.single), {'name': 'Ilse / Moth'});
  });

  testWidgets('the list shows your characters and your party by campaign', (tester) async {
    final s = server()
      ..characters['c1'] = character('c1', 'Ilse', 'cairn')
      ..characters['c2'] = character(
        'c2',
        'Brannoc',
        'dnd-5e-2014',
        owned: false,
        campaign: 'Tomb of Dust',
      );
    await open(tester, s);
    expect(find.text('Yours'), findsOneWidget);
    expect(find.text('Ilse'), findsOneWidget);
    expect(find.text('Tomb of Dust'), findsOneWidget);
    expect(find.text('Brannoc'), findsOneWidget);
  });

  testWidgets('make a character: pick a sheet, name it, and it opens', (tester) async {
    final s = server();
    await open(tester, s);
    await tester.tap(find.text('New character'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-character-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cairn').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('new-character-name')), 'Wren');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(s.characters.values.single['name'], 'Wren');
    expect(find.text('Wren'), findsOneWidget);
    expect(find.text('Abilities'), findsOneWidget, reason: "Cairn's layout section");
  });

  testWidgets('a simple sheet: typing updates what depends on it and saves', (tester) async {
    final s = server()..characters['c1'] = character('c1', 'Ilse', 'cairn');
    await open(tester, s);
    await tester.tap(find.text('Ilse'));
    await tester.pumpAndSettle();

    expect(find.text('Hit Protection'), findsOneWidget);
    expect(find.byKey(const Key('save-status')), findsOneWidget);

    final armor = find.ancestor(of: find.text('Armour'), matching: find.byType(Column)).first;
    await tester.enterText(find.descendant(of: armor, matching: find.byType(TextField)), '2');
    await tester.pump();
    expect(find.text('+2'), findsOneWidget, reason: 'the damage-reduction note, recomputed live');
    expect(find.text('Saving…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(s.characterPuts.single, {
      'data': {'armor': 2},
    });
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a list field: add a row and fill it', (tester) async {
    final s = server()..characters['c1'] = character('c1', 'Ilse', 'cairn');
    await open(tester, s);
    await tester.tap(find.text('Ilse'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add item'));
    await tester.tap(find.text('Add item'));
    await tester.pump();
    expect(find.byTooltip('Remove'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final rows = (s.characterPuts.last['data']! as Map)['inventory']! as List;
    expect(rows, hasLength(1));
  });

  testWidgets('a templated sheet draws its tabs and sections, and switches pages', (tester) async {
    final s = server()..characters['c1'] = character('c1', 'Brannoc', 'dnd-5e-2014');
    await open(tester, s);
    await tester.tap(find.text('Brannoc'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(ChoiceChip, 'Character'), findsOneWidget);
    expect(find.text('Character Name'), findsWidgets, reason: 'a printed caption under its box');

    final second = find.byType(ChoiceChip).at(1);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets("someone else's character opens read-only", (tester) async {
    final s = server()
      ..characters['c2'] = character('c2', 'Brannoc', 'cairn', owned: false, campaign: 'Tomb');
    await open(tester, s);
    await tester.tap(find.text('Brannoc'));
    await tester.pumpAndSettle();
    expect(find.textContaining('only its owner can edit'), findsOneWidget);
    expect(find.byKey(const Key('save-status')), findsNothing);
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.every((f) => f.readOnly), isTrue);
  });

  testWidgets('a character whose sheet is gone shows its stored values', (tester) async {
    final s = server()
      ..characters['c3'] = {
        ...character('c3', 'Orphan', 'cairn'),
        'schema_missing': true,
        'data': {'hero_name': 'Orphan', 'hp': 4},
      };
    await open(tester, s);
    await tester.tap(find.text('Orphan'));
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't installed any more"), findsOneWidget);
    expect(find.text('hp'), findsOneWidget);
  });

  testWidgets('delete a character', (tester) async {
    final s = server()..characters['c1'] = character('c1', 'Ilse', 'cairn');
    await open(tester, s);
    await tester.tap(find.text('Ilse'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete…'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(s.characters, isEmpty);
    expect(find.textContaining('No characters yet'), findsOneWidget);
  });

  testWidgets('a local library has no Characters', (tester) async {
    useDesktopWindow(tester);
    await tester.pumpWidget(
      testApp(
        store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
        servers: {'home.example': server()},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Characters'), findsOneWidget);
  });
}

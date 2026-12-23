import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// Draws a character on every sheet in $GRIMOIRE_SHEETS_DIR and visits every
/// tab, failing on any layout or rendering error. The directory holds each
/// sheet as Grimoire serves it (`GET /api/characters/schemas/<id>`, which
/// carries the parsed `layout_ast`), one `<id>.json` per sheet. Without the
/// variable it draws the three in test/fixtures/sheets.
void main() {
  final dir = Platform.environment['GRIMOIRE_SHEETS_DIR'] ?? 'test/fixtures/sheets';
  final files =
      Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final sheet = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final id = sheet['schema_id']! as String;
    testWidgets('$id draws on every page', (tester) async {
      useDesktopWindow(tester);
      final server = FakeGrimoire();
      server.sheets[id] = sheet;
      server.characters['c'] = {
        'id': 'c',
        'name': 'Test',
        'schema_ref': id,
        'schema_name': sheet['name'],
        'data': <String, Object?>{},
        'editable': true,
        'owned': true,
        'status': 'active',
      };
      final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
      await tester.pumpWidget(testApp(store: store, servers: {'home.example': server}));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Characters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsWidgets);

      final tabs = find.byType(ChoiceChip);
      final count = tabs.evaluate().length;
      for (var i = 0; i < count; i++) {
        await tester.tap(find.byType(ChoiceChip).at(i));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'page ${i + 1}');
      }
    });
  }
}

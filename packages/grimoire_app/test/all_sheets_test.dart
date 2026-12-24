import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/characters/sheet/ast_sheet.dart';

import 'support/fakes.dart';
import 'support/fonts.dart';

/// Draws a character on every sheet in $GRIMOIRE_SHEETS_DIR, in a window and on
/// a phone, and visits every tab, failing on any layout or rendering error. The directory holds each
/// sheet as Grimoire serves it (`GET /api/characters/schemas/<id>`, which
/// carries the parsed `layout_ast`), one `<id>.json` per sheet. Without the
/// variable it draws the three in test/fixtures/sheets.
void main() {
  setUpAll(loadFonts);

  final dir = Platform.environment['GRIMOIRE_SHEETS_DIR'] ?? 'test/fixtures/sheets';
  final files =
      Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final sheet = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final id = sheet['schema_id']! as String;
    for (final phone in [false, true]) {
      testWidgets('$id draws on every page${phone ? ' of a phone' : ''}', (tester) async {
        phone ? usePhone(tester) : useDesktopWindow(tester);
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
        await tester.pumpWidget(
          testApp(
            store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
            servers: {'home.example': server},
            host: phone ? phoneHost : testHost,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Characters').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Test'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(TextField), findsWidgets);

        // A sheet's own phone layout is used there when it has one.
        final document = sheet['document']! as Map;
        final layout = (phone ? document['mobile_layout_ast'] : null) ?? document['layout_ast'];
        final drawn = tester.widgetList<AstSheet>(find.byType(AstSheet));
        expect(drawn.map((s) => s.nodes), layout == null ? isEmpty : [layout]);

        final count = find.byType(ChoiceChip).evaluate().length;
        for (var i = 0; i < count; i++) {
          final tab = find.byType(ChoiceChip).at(i);
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'page ${i + 1}');
        }
      });
    }
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/app/app.dart';
import 'package:grimoire_app/app/router.dart';

import 'support/fakes.dart';
import 'support/fonts.dart';
import 'support/world.dart';

/// Every page, by route. GRIMOIRE_SHOTS=folder saves a picture of each.
final pages = {
  'library': '/library',
  'armory': '/armory',
  'system': '/system/mo',
  'maps': '/maps',
  'maps-folder': '/maps?folder=Tom%20Cartos',
  'map': '/maps/cave',
  'tokens': '/tokens',
  'token': '/tokens/goblin',
  'audio': '/audio',
  'track': '/audio/a1',
  'search': '/search?q=panic',
  'favorites': '/favorites',
  'tags': '/tags',
  'duplicates': '/duplicates',
  'duplicates-review': '/duplicates/review/book?group=g1',
  'downloads': '/downloads',
  'sources': '/sources',
  'more': '/more',
  'campaigns': '/campaigns',
  'campaign': '/campaigns/c1',
  'notes': '/campaigns/c1/notes',
  'note': '/campaigns/c1/notes?note=wd',
  'characters': '/characters',
  'character-cairn': '/characters/ch1',
  'character-dnd': '/characters/ch2',
  'reader': '/read/pg',
  'connect': '/connect',
  'settings': '/settings',
  for (final area in [
    'account', 'preferences', 'connections', 'overview', 'people', 'access', 'sign-in', //
    'library', 'catalogue', 'addons', 'sidebar', 'backups', 'logs',
  ])
    'settings-$area': '/settings/$area',
};

Map<String, Object?> character(String id, String name, String schema) => {
  'id': id,
  'name': name,
  'schema_ref': schema,
  'schema_name': schema,
  'data': <String, Object?>{},
  'editable': true,
  'owned': true,
  'status': 'active',
  'campaign_name': 'Fridays',
  'owner_name': 'gm',
};

void main() {
  setUpAll(loadFonts);
  final shots = Platform.environment['GRIMOIRE_SHOTS'];

  for (final MapEntry(key: name, value: route) in pages.entries) {
    testWidgets('$name fits a phone', (tester) async {
      tester.view.physicalSize = const Size(720, 1480);
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 48, bottom: 32);
      addTearDown(tester.view.reset);

      final problems = <String>[];
      final report = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(
        '${d.exceptionAsString().split('\n').first}'
        '${RegExp(r'(\w+):file:\S+/lib/(\S+)').firstMatch(d.toString())?.group(0) ?? ''}',
      );

      final s = world();
      for (final id in ['cairn', 'dnd-5e-2014']) {
        s.sheets[id] = jsonDecode(
          File('test/fixtures/sheets/$id.json').readAsStringSync(),
        ) as Map<String, Object?>;
      }
      s.characters['ch1'] = character('ch1', 'Ilse of the Long Road', 'cairn');
      s.characters['ch2'] = character('ch2', 'Brannoc', 'dnd-5e-2014');

      final edge = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: edge,
          child: testApp(
            store: MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a'),
            servers: {'grimoire.example': s},
            host: phoneHost,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The app opens on the library, whose own problems belong to its own test.
      if (route != '/library') problems.clear();
      ProviderScope.containerOf(tester.element(find.byType(GrimoireApp)))
          .read(routerProvider)
          .go(route);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      FlutterError.onError = report;

      if (shots != null) {
        await tester.runAsync(() async {
          final box = edge.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await box.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
        });
      }
      expect(problems, isEmpty);
    });
  }
}

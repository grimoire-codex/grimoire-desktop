import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(String id, String name) => {
  'id': id,
  'name': name,
  'book_count': 1,
  'child_count': 0,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': '',
  'game_type': 'ttrpg',
};

Map<String, Object?> variant(String id, String kind, {String label = ''}) => {
  'id': id,
  'kind': kind,
  'label': label,
  'filename': 'Guide ($kind).pdf',
  'file_size': 1,
  'relative_path': 'x',
};

Map<String, Object?> guide() => {
  'id': 'pg',
  'title': 'Player Survival Guide',
  'filename': 'Guide.pdf',
  'mime_type': 'application/pdf',
  'category': 'core',
  'page_count': 10,
  'indexed': true,
  'game_system_id': 'mo',
  'game_type': 'ttrpg',
  'game_system': {'id': 'mo', 'name': 'Mothership', 'game_type': 'ttrpg'},
  'variant_count': 2,
  'variant_main_id': 'pg',
  'variant_main_kind': 'spreads',
  'variants': [variant('pf', 'printer-friendly'), variant('bw', 'black-and-white')],
};

Future<FakeGrimoire> open(WidgetTester tester, {String role = 'admin'}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1900);
  final s = FakeGrimoire(
    systems: [sys('mo', 'Mothership'), sys('al', 'Alien'), sys('dg', 'Delta Green')],
    books: [guide()],
  );
  s.me = {...s.me, 'role': role};
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
      saveStream: (name, open) async {
        await open();
        return '/tmp/$name';
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mothership'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'book-menu-pg');
  await tapKey(tester, 'book-action-edit');
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("an admin manages a book's versions", (tester) async {
    final s = await open(tester);
    expect(find.byKey(const Key('versions-section')), findsOneWidget);
    expect(find.text('Two-page spreads'), findsOneWidget);
    expect(find.text('Printer friendly'), findsOneWidget);
    expect(find.byKey(const Key('version-main-pg')), findsNothing, reason: 'it leads already');

    await tapKey(tester, 'version-describe-pf');
    await tapKey(tester, 'version-kind');
    await tester.tap(find.text('Form fillable').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('version-label')), 'v2');
    await tapKey(tester, 'version-describe-save');
    expect(s.shelf.versionJobs.last, 'describe pf form-fillable v2');
    expect(find.text('Form fillable · v2'), findsOneWidget);

    await tapKey(tester, 'version-main-bw');
    // The old main keeps what it is.
    expect(s.shelf.versionJobs.last, 'promote bw pg spreads');

    await tapKey(tester, 'version-save-bw');
    expect(s.shelf.downloads.last, 'bw');

    // Deleting asks: the entry only, or the file too. Cancel keeps it.
    await tapKey(tester, 'version-delete-bw');
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(s.shelf.versionJobs.last, 'promote bw pg spreads');
    await tapKey(tester, 'version-delete-bw');
    await tapKey(tester, 'version-delete-entry');
    expect(s.shelf.versionJobs.last, 'delete bw entry only');
    expect(find.byKey(const Key('version-row-bw')), findsNothing);

    await tapKey(tester, 'version-unlink-pf');
    expect(s.shelf.versionJobs.last, 'unlink pf');
    expect(find.byKey(const Key('versions-section')), findsNothing, reason: 'no versions left');
  });

  testWidgets('a GM puts a book on other shelves, but not its versions', (tester) async {
    final s = await open(tester, role: 'gm');
    expect(find.byKey(const Key('versions-section')), findsNothing, reason: "an admin's");
    expect(find.text("Only on its own system's shelf."), findsOneWidget);
    // Its own system isn't offered.
    await tester.enterText(find.byKey(const Key('shown-in-add')), 'moth');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(ListView), matching: find.text('Mothership')),
      findsNothing,
    );
    await tester.enterText(find.byKey(const Key('shown-in-add')), 'al');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alien').last);
    await tester.pumpAndSettle();
    expect(s.shelf.bookLinks['pg'], {'al': null});
    expect(find.byKey(const Key('shown-in-al')), findsOneWidget);

    await tapKey(tester, 'shown-in-category-al');
    await tester.tap(find.text('Adventures & Modules').last);
    await tester.pumpAndSettle();
    expect(s.shelf.bookLinks['pg'], {'al': 'adventure'});

    await tapKey(tester, 'shown-in-remove-al');
    expect(s.shelf.bookLinks['pg'], isEmpty);
    expect(find.byKey(const Key('shown-in-al')), findsNothing);
  });
}

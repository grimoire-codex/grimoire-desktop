import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/sources/source.dart';
import 'package:grimoire_desktop/local/desktop_host.dart';
import 'package:grimoire_desktop/local/local_providers.dart';
import 'package:path/path.dart' as p;

import '../packages/grimoire_app/test/support/fakes.dart';
import 'support/local_fakes.dart';

void main() {
  late Directory tmp;
  late String libraryDir;
  late String appData;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('grimoire_flow_');
    libraryDir = p.join(tmp.path, 'RPGs');
    appData = p.join(tmp.path, 'support');
    await makeFiles(libraryDir, [
      'Mothership/Core/Player Survival Guide.pdf',
      'Mothership/Modules/Dead Planet.pdf',
      'Mothership/Modules/broken.pdf',
    ]);
  });
  tearDown(() => tmp.delete(recursive: true));

  bool showing(String text) => find.textContaining(text).evaluate().isNotEmpty;

  testWidgets('add a folder, browse it, read a book, and remove it', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    await tester.pumpWidget(
      testApp(
        store: store,
        appDataDir: appData,
        pdfReader: FakePdfReader(pages: 4),
        host: desktopHost,
        extra: [folderPickerProvider.overrideWithValue(() async => libraryDir)],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Use a folder on this computer'));
    await settleIo(tester, () => showing('3 books · 1 unreadable'));

    final source = store.sources.single;
    expect(source.kind, SourceKind.local);
    expect(source.name, 'RPGs');
    expect(find.text('Mothership'), findsOneWidget);
    expect(find.text('3 books · 1 unreadable'), findsOneWidget);
    expect(find.text('Signed in as gm'), findsNothing);
    // Sorting and filtering work on a folder; favorites and saved filters are
    // a server's, so they aren't offered.
    expect(find.byKey(const Key('filters')), findsOneWidget);
    expect(find.byKey(const Key('saved-filters')), findsNothing);
    expect(find.byTooltip('Add to favorites'), findsNothing);

    await tester.tap(find.text('Mothership'));
    await settleIo(tester, () => showing('Dead Planet'));
    expect(find.text('Player Survival Guide'), findsOneWidget);
    // Shelved under its category folder, so the book itself just gives its pages.
    expect(find.byKey(const Key('cat-Modules')), findsOneWidget);
    expect(find.text('4 pages'), findsWidgets);
    // A folder's book has details, but nothing a server would keep or send.
    await tester.tap(find.byTooltip('More actions').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book-action-details')), findsOneWidget);
    expect(find.byKey(const Key('book-action-download')), findsNothing);
    expect(find.byKey(const Key('book-action-favorite')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book-action-details')), findsNothing);

    await tester.tap(find.text('Dead Planet'));
    await settleIo(tester, () => showing('of 4'));
    expect(find.text('of 4'), findsOneWidget);
    expect(find.byTooltip('Open in another app'), findsOneWidget);
    await tester.tap(find.byTooltip('Back (Esc)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'panic');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settleIo(tester, () => showing('p. 1'));
    expect(find.textContaining('roll a panic check', findRichText: true), findsWidgets);

    final dataDir = Directory(p.join(appData, 'libraries', source.id));
    expect(dataDir.existsSync(), isTrue);
    await tester.tap(find.text('Manage libraries'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsNothing);
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Your files aren't touched"), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settleIo(tester, () => !dataDir.existsSync());

    expect(store.sources, isEmpty);
    expect(dataDir.existsSync(), isFalse);
    expect(File(p.join(libraryDir, 'Mothership/Modules/Dead Planet.pdf')).existsSync(), isTrue);
    expect(find.text('Use a folder on this computer'), findsOneWidget);
  });

  testWidgets('adding the same folder again reopens it', (tester) async {
    useDesktopWindow(tester);
    final store = MemorySourceStore();
    await tester.pumpWidget(
      testApp(
        store: store,
        appDataDir: appData,
        pdfReader: FakePdfReader(),
        host: desktopHost,
        extra: [folderPickerProvider.overrideWithValue(() async => libraryDir)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a folder on this computer'));
    await settleIo(tester, () => showing('3 books'));

    await tester.tap(find.byKey(const Key('library-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a folder…'));
    await settleIo(tester, () => true);
    expect(store.sources, hasLength(1));
  });
}

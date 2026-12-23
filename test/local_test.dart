import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/local/catalog.dart';
import 'package:grimoire_desktop/local/local_library.dart';
import 'package:grimoire_app/reader/pdf_reader.dart';
import 'package:grimoire_desktop/local/scanner.dart';
import 'package:grimoire_app/widgets/snippet_text.dart';
import 'package:path/path.dart' as p;

import 'support/local_fakes.dart';

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('grimoire_local_'));
  tearDown(() => tmp.delete(recursive: true));

  group('scanner', () {
    test('a plain folder: a system per subfolder, a category per folder under it', () async {
      await makeFiles(tmp.path, [
        'Mothership/Core/Player Survival Guide.pdf',
        'Mothership/Modules/Deep/Dead Planet.PDF',
        'Mothership/Quickstart.pdf',
        'Mothership/notes.txt',
        'Mothership/.hidden/Secret.pdf',
        '.Trash/Old.pdf',
        'Loose.pdf',
      ]);
      final scan = await scanLibrary(tmp.path);
      expect(scan.systems.map((s) => s.name), ['Mothership']);
      expect(scan.systems.single.gameType, 'ttrpg');
      final books = {for (final b in scan.books) b.title: b};
      expect(books.keys, unorderedEquals(['Player Survival Guide', 'Dead Planet', 'Quickstart']));
      expect(books['Player Survival Guide']!.category, 'Core');
      expect(books['Dead Planet']!.category, 'Modules');
      expect(books['Quickstart']!.category, isNull);
      // The same on every system, so ids are too.
      expect(books['Quickstart']!.relPath, 'Mothership/Quickstart.pdf');
    });

    test('a Grimoire library folder: books/ for games, armory/ for wargames', () async {
      await makeFiles(tmp.path, [
        'books/Mork Borg/Core/Mork Borg.pdf',
        'armory/Warhammer/Army Books/Orcs.pdf',
        'maps/World.pdf',
      ]);
      final scan = await scanLibrary(tmp.path);
      expect(
        {for (final s in scan.systems) s.name: s.gameType},
        {'Mork Borg': 'ttrpg', 'Warhammer': 'wargame'},
      );
      expect(scan.books.map((b) => b.title), unorderedEquals(['Mork Borg', 'Orcs']));
    });

    test('ids are stable across scans and differ by path', () async {
      await makeFiles(tmp.path, ['A/One.pdf', 'B/One.pdf']);
      final first = await scanLibrary(tmp.path);
      final second = await scanLibrary(tmp.path);
      expect(first.books.map((b) => b.id).toSet(), second.books.map((b) => b.id).toSet());
      expect(first.books.map((b) => b.id).toSet(), hasLength(2));
    });
  });

  group('catalog', () {
    late Catalog catalog;
    setUp(() => catalog = Catalog.inMemory());
    tearDown(() => catalog.close());

    ScannedBook book(String id, String title, {int size = 10, int modified = 1}) => ScannedBook(
      id: id,
      systemId: 's1',
      title: title,
      category: 'Core',
      relPath: 'Sys/Core/$title.pdf',
      size: size,
      modified: modified,
    );
    const system = ScannedSystem(id: 's1', name: 'Sys', gameType: 'ttrpg', relPath: 'Sys');

    test('a scan adds, resets changed and drops vanished books', () {
      var changes = catalog.applyScan(ScanResult([system], [book('a', 'A'), book('b', 'B')]));
      expect((changes.added, changes.changed), (2, 0));
      expect(changes.removed, <String>[]);
      catalog.saveIndexed('a', _facts(['alpha']), hasThumbnail: true);

      changes = catalog.applyScan(ScanResult([system], [book('a', 'A', size: 11)]));
      expect((changes.added, changes.changed), (0, 1));
      expect(changes.removed, ['b']);
      expect(catalog.pending().map((b) => b.id), ['a']);
      expect(catalog.search('alpha').total, 0, reason: 'a changed book loses its old text');
    });

    test('an unchanged book keeps its index', () {
      catalog.applyScan(ScanResult([system], [book('a', 'A')]));
      catalog.saveIndexed('a', _facts(['alpha']), hasThumbnail: true);
      final changes = catalog.applyScan(ScanResult([system], [book('a', 'A')]));
      expect(changes.any, isFalse);
      expect(catalog.pending(), isEmpty);
      expect(catalog.book('a')!.pageCount, 1);
    });

    test('systems count books and pages and pick a cover', () {
      catalog.applyScan(ScanResult([system], [book('a', 'A'), book('b', 'B')]));
      catalog.saveIndexed('b', _facts(['x', 'y']), hasThumbnail: true);
      final s = catalog.systems('ttrpg').single;
      expect(s.name, 'Sys');
      expect(s.bookCount, 2);
      expect(s.totalPageCount, 2);
      expect(s.coverBookId, 'b');
      expect(catalog.systems('wargame'), isEmpty);
    });

    test('a shelf is paged, and books carry what the screens need', () {
      catalog.applyScan(ScanResult([system], [for (var i = 0; i < 5; i++) book('$i', 'Book $i')]));
      final page = catalog.systemBooks('s1', limit: 2, offset: 2);
      expect(page.total, 5);
      expect(page.books.map((b) => b.title), ['Book 2', 'Book 3']);
      final detail = catalog.book('2')!.toBookDetail();
      expect(detail.gameSystem?.name, 'Sys');
      expect(detail.relativePath, 'Sys/Core/Book 2.pdf');
      expect(detail.contentToken, '1-10');
    });

    test('search finds pages, ranks them, and highlights the words', () {
      catalog.applyScan(ScanResult([system], [book('a', 'Rules'), book('b', 'Panic Tables')]));
      catalog.saveIndexed(
        'a',
        _facts(['nothing here', 'roll a Panic check & hope']),
        hasThumbnail: false,
      );
      catalog.saveIndexed('b', _facts(['panic panic panic']), hasThumbnail: false);
      final result = catalog.search('pan');
      expect(result.total, 2);
      expect(result.results.first.id, 'b', reason: 'more matches rank first');
      final hit = result.results.firstWhere((h) => h.id == 'a');
      expect(hit.pageNumber, 2);
      expect(hit.gameSystem, 'Sys');
      expect(parseSnippet(hit.snippet).where((s) => s.marked).single.text, 'Panic');
      expect(parseSnippet(hit.snippet).map((s) => s.text).join(), 'roll a Panic check & hope');
      expect(result.bookMatches.map((b) => b.title), ['Panic Tables']);
    });

    test('search needs every word, and survives FTS syntax in the query', () {
      catalog.applyScan(ScanResult([system], [book('a', 'A')]));
      catalog.saveIndexed('a', _facts(['red dragon', 'blue dragon']), hasThumbnail: false);
      expect(catalog.search('red dragon').results.map((h) => h.pageNumber), [1]);
      expect(catalog.search('"red" OR (dragon').total, 0);
      expect(catalog.search('   ').results, isEmpty);
    });

    test('the outline round-trips', () {
      catalog.applyScan(ScanResult([system], [book('a', 'A')]));
      catalog.saveIndexed('a', _facts(['x']), hasThumbnail: false);
      expect(catalog.toc('a').single.title, 'Introduction');
    });

    test('a failed book is counted and not retried until it changes', () {
      catalog.applyScan(ScanResult([system], [book('a', 'A')]));
      catalog.saveFailed('a', 'Not a PDF');
      expect(catalog.pending(), isEmpty);
      expect(catalog.counts().failed, 1);
      catalog.applyScan(ScanResult([system], [book('a', 'A', modified: 2)]));
      expect(catalog.pending().single.id, 'a');
      expect(catalog.counts().failed, 0);
    });
  });

  test('ftsQuery quotes each word and makes the last a prefix', () {
    expect(ftsQuery('red  dra'), '"red" "dra"*');
    expect(ftsQuery('say "hi"'), '"say" "hi"*');
    expect(ftsQuery(''), isNull);
  });

  test('markSnippet escapes the text and turns markers into <mark>', () {
    expect(markSnippet('a <b> c&d'), 'a &lt;b&gt; <mark>c&amp;d</mark>');
  });

  group('local library', () {
    late LocalLibrary library;
    late FakePdfReader reader;

    setUp(() async {
      reader = FakePdfReader();
      final data = Directory(p.join(tmp.path, 'data'))..createSync();
      final root = Directory(p.join(tmp.path, 'lib'))..createSync();
      await makeFiles(root.path, ['Mothership/Core/Rules.pdf', 'Mothership/Core/broken.pdf']);
      library = LocalLibrary(
        sourceId: 'x',
        root: root.path,
        dataDir: data.path,
        catalog: Catalog.inMemory(),
        reader: reader,
      );
    });
    tearDown(() => library.dispose());

    test('refresh scans, indexes, saves covers and reports progress', () async {
      final seen = <IndexStatus>[];
      library.status.addListener(() => seen.add(library.status.value));
      await library.refresh();

      expect(seen.first.scanning, isTrue);
      expect(seen.any((s) => s.total == 2), isTrue);
      final end = library.status.value;
      expect((end.busy, end.books, end.failed), (false, 2, 1));
      expect(library.revision.value, greaterThan(0));

      final system = (await library.systems('ttrpg')).single;
      final shelf = await library.systemBooks(system.id, limit: 10, offset: 0);
      final rules = shelf.books.firstWhere((b) => b.title == 'Rules');
      expect(rules.pageCount, 3);
      expect(File(p.join(library.dataDir, 'thumbs', '${rules.id}.png')).existsSync(), isTrue);
      expect((await library.search('panic')).total, 3);
      expect(
        library.externalLink(await library.book(rules.id))!.toFilePath(),
        p.join(library.root, 'Mothership', 'Core', 'Rules.pdf'),
      );
    });

    test('a second refresh reads nothing unchanged', () async {
      await library.refresh();
      final before = reader.read_.length;
      await library.refresh();
      expect(reader.read_.length, before);
    });

    test('a deleted file leaves the library, cover and all', () async {
      await library.refresh();
      final rules = (await library.search('Rules')).bookMatches.single;
      await File(p.join(library.root, 'Mothership', 'Core', 'Rules.pdf')).delete();
      await library.refresh();
      expect((await library.search('Rules')).bookMatches, isEmpty);
      expect(File(p.join(library.dataDir, 'thumbs', '${rules.id}.png')).existsSync(), isFalse);
    });

    test('a book opened before indexing still has its page count', () async {
      final scan = await scanLibrary(library.root);
      library.catalog.applyScan(scan);
      final id = scan.books.firstWhere((b) => b.title == 'Rules').id;
      expect((await library.book(id)).pageCount, 3);
    });

    test('concurrent refreshes share one pass', () async {
      await Future.wait([library.refresh(), library.refresh()]);
      expect(reader.read_, hasLength(2));
    });
  });
}

PdfFacts _facts(List<String> pages) => PdfFacts(
  pageCount: pages.length,
  pageWidth: 612,
  pageHeight: 792,
  outline: const [TocEntry(title: 'Introduction', page: 1, level: 1)],
  pageTexts: pages,
);

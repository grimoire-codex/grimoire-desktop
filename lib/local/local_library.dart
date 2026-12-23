import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;

import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/library/library_repository.dart';
import 'package:grimoire_app/reader/local_page_image.dart';
import 'package:grimoire_app/reader/pdf_reader.dart';
import 'package:grimoire_app/widgets/grimoire_image.dart';

import 'catalog.dart';
import 'local_shelf.dart';
import 'scanner.dart';

/// Where a local library's catalog is in bringing itself up to date.
@immutable
class IndexStatus {
  const IndexStatus.idle({this.books = 0, this.failed = 0}) : scanning = false, done = 0, total = 0;

  const IndexStatus.scanning({this.books = 0}) : scanning = true, done = 0, total = 0, failed = 0;

  const IndexStatus.indexing({required this.done, required this.total, this.books = 0})
    : scanning = false,
      failed = 0;

  final bool scanning;

  /// Books indexed so far in this pass, out of [total] to do.
  final int done;
  final int total;

  /// Books in the library.
  final int books;

  /// Books that couldn't be read, after the last pass.
  final int failed;

  bool get busy => scanning || total > 0;
}

/// A library in a folder on this Mac, catalogued by the app itself: no server.
///
/// [refresh] scans the folder and then indexes new and changed books in the
/// background (page count, outline, cover, every page's text). [revision]
/// ticks whenever what the screens show may have changed.
class LocalLibrary implements RevisedLibrary {
  LocalLibrary({
    required this.sourceId,
    required this.root,
    required this.dataDir,
    required this.catalog,
    required this.reader,
  });

  final String sourceId;

  /// The library folder the user picked.
  final String root;

  /// This library's own folder in Application Support: catalog and covers.
  final String dataDir;
  final Catalog catalog;
  final PdfReader reader;

  static const thumbnailWidth = 360;

  /// How often the screens are told to refresh while indexing.
  static const _publishEvery = Duration(seconds: 2);

  final status = ValueNotifier<IndexStatus>(const IndexStatus.idle());
  @override
  final ValueNotifier<int> revision = ValueNotifier(0);

  Future<void>? _running;
  bool _disposed = false;

  String _thumbPath(String bookId) => p.join(dataDir, 'thumbs', '$bookId.png');

  String _filePath(CatalogBook book) => p.join(root, book.relPath);

  /// Scans the folder and indexes what changed. Calls made while a pass is
  /// running share it.
  Future<void> refresh() => _running ??= _pass().whenComplete(() => _running = null);

  Future<void> _pass() async {
    status.value = IndexStatus.scanning(books: catalog.counts().books);
    try {
      if (!await Directory(root).exists()) {
        throw FileSystemException('The library folder is missing', root);
      }
      final scan = await scanLibrary(root);
      if (_disposed) return;
      final changes = catalog.applyScan(scan);
      for (final id in changes.removed) {
        _deleteQuietly(_thumbPath(id));
      }
      if (changes.any || revision.value == 0) revision.value++;
      await _indexPending();
    } finally {
      if (!_disposed) {
        final counts = catalog.counts();
        status.value = IndexStatus.idle(books: counts.books, failed: counts.failed);
      }
    }
  }

  Future<void> _indexPending() async {
    final todo = catalog.pending();
    if (todo.isEmpty) return;
    final books = catalog.counts().books;
    var lastPublish = DateTime.now();
    for (var i = 0; i < todo.length; i++) {
      if (_disposed) return;
      status.value = IndexStatus.indexing(done: i, total: todo.length, books: books);
      final book = todo[i];
      try {
        final facts = await reader.read(_filePath(book), thumbnailWidth: thumbnailWidth);
        var thumb = false;
        if (facts.thumbnailPng != null) {
          final file = File(_thumbPath(book.id));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(facts.thumbnailPng!);
          thumb = true;
        }
        if (_disposed) return;
        catalog.saveIndexed(book.id, facts, hasThumbnail: thumb);
      } catch (e) {
        if (_disposed) return;
        catalog.saveFailed(book.id, '$e');
      }
      if (DateTime.now().difference(lastPublish) >= _publishEvery) {
        lastPublish = DateTime.now();
        revision.value++;
      }
    }
    revision.value++;
  }

  /// Stops indexing and closes the catalog. The notifiers are left to the
  /// garbage collector: listeners may still detach from them afterwards.
  void dispose() {
    _disposed = true;
    catalog.close();
  }

  static void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // Already gone.
    }
  }

  // ------------------------------------------------------------ repository

  @override
  Future<List<SystemSummary>> systems(String gameType) async => catalog.systems(gameType);

  @override
  Future<SystemDetail> system(String systemId) async =>
      catalog.system(systemId) ?? (throw const GrimoireException('Not found', statusCode: 404));

  @override
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    required int limit,
    required int offset,
    ShelfQuery shelf = const ShelfQuery(),
    String? category,
    String? folder,
  }) async {
    final books = localShelfBooks(
      catalog.systemBooksAll(systemId),
      shelf,
      category: category,
      folder: folder,
    );
    return SystemBooksPage(
      total: books.length,
      books: [for (final b in books.skip(offset).take(limit)) b.toBookOut()],
    );
  }

  @override
  Future<ShelfGroupsResponse> shelfGroups(String systemId, ShelfQuery shelf) async =>
      localShelfGroups(catalog.systemBooksAll(systemId), shelf);

  @override
  Future<ShelfFacetsResponse> shelfFacets(String systemId) async => ShelfFacetsResponse(
    categories: {for (final b in catalog.systemBooksAll(systemId)) localCategory(b)}.toList(),
  );

  @override
  Future<BookDetail> book(String bookId) async {
    final book = catalog.book(bookId);
    if (book == null) throw const GrimoireException('Not found', statusCode: 404);
    if (book.pageCount != null || book.error != null) return book.toBookDetail();
    // Opened before indexing got to it: count its pages now.
    try {
      return book.toBookDetail(pageCount: await reader.pageCount(_filePath(book)));
    } catch (_) {
      return book.toBookDetail();
    }
  }

  @override
  Future<List<TocEntry>> toc(String bookId) async => catalog.toc(bookId);

  @override
  Future<SearchResponse> search(String query, {String? systemId}) async {
    final all = catalog.search(query);
    if (systemId == null) return all;
    return SearchResponse(
      query: all.query,
      results: [
        for (final h in all.results)
          if (h.gameSystemId == systemId) h,
      ],
      bookMatches: [
        for (final b in all.bookMatches)
          if (b.gameSystemId == systemId) b,
      ],
    );
  }

  @override
  ImageProvider? systemCover(SystemSummary system) {
    final book = system.coverBookId;
    return book == null ? null : bookCover(book);
  }

  @override
  ImageProvider? bookCover(String bookId, {String? version}) => GrimoireImage(
    '$sourceId/local-thumb/$bookId/${version ?? ''}',
    () => File(_thumbPath(bookId)).readAsBytes(),
  );

  @override
  ImageProvider page(
    BookDetail book,
    int page, {
    required double width,
    required double pixelRatio,
  }) {
    final pixels = renderWidthFor(width * pixelRatio);
    final path = p.join(root, book.relativePath ?? '');
    return LocalPageImage(
      '$sourceId/local-page/${book.id}/${book.contentToken ?? ''}/$page/$pixels',
      () => reader.renderPage(path, page, pixelWidth: pixels),
    );
  }

  @override
  Uri? externalLink(BookDetail book) =>
      book.relativePath == null ? null : Uri.file(p.join(root, book.relativePath!));

  @override
  String get externalLinkLabel => 'Open in another app';
}

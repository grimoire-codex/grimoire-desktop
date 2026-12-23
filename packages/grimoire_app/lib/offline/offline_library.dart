import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../library/library_repository.dart';
import '../reader/local_page_image.dart';
import 'offline_items.dart';

/// A server's library that reads the books kept on this device from here
/// while the server can't be reached, or whenever that is preferred.
class OfflineLibrary implements LibraryRepository {
  const OfflineLibrary(
    this._server, {
    required this.saved,
    required this.reached,
    required this.preferSaved,
    required this.render,
  });

  final LibraryRepository _server;

  /// The copy of a book on this device, once it is whole.
  final OfflineItem? Function(String bookId) saved;

  /// Whether the server answered when last asked.
  final bool Function() reached;

  /// Whether copies are read even while the server can be.
  final bool Function() preferSaved;

  /// Draws a page of a copy.
  final Future<ui.Image> Function(OfflineItem item, int page, int pixelWidth) render;

  /// From the server, or from [item] when the server can't be reached.
  Future<T> _or<T>(
    OfflineItem? item,
    Future<T> Function() ask,
    T Function(OfflineItem) copy,
  ) async {
    if (item == null) return ask();
    if (!reached()) return copy(item);
    try {
      return await ask();
    } on GrimoireException catch (e) {
      if (e.isNetwork || e.statusCode == 502 || e.statusCode == 504) return copy(item);
      rethrow;
    }
  }

  @override
  Future<BookDetail> book(String bookId) =>
      _or(saved(bookId), () => _server.book(bookId), (i) => i.book);

  @override
  Future<List<TocEntry>> toc(String bookId) =>
      _or(saved(bookId), () => _server.toc(bookId), (i) => i.toc);

  @override
  ImageProvider page(
    BookDetail book,
    int page, {
    required double width,
    required double pixelRatio,
  }) {
    final item = saved(book.id);
    // While online, only a copy of the same version of the file will do.
    final use =
        item != null &&
        item.isPdf &&
        (!reached() || (preferSaved() && item.detail['content_token'] == book.contentToken));
    if (!use) return _server.page(book, page, width: width, pixelRatio: pixelRatio);
    final pixels = renderWidthFor(width * pixelRatio);
    return LocalPageImage(
      'offline/${item.key}/${item.detail['content_token'] ?? ''}/$page/$pixels',
      () => render(item, page, pixels),
    );
  }

  @override
  Future<List<SystemSummary>> systems(String gameType) => _server.systems(gameType);

  @override
  Future<SystemDetail> system(String systemId) => _server.system(systemId);

  @override
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    required int limit,
    required int offset,
    ShelfQuery shelf = const ShelfQuery(),
    String? category,
    String? folder,
  }) => _server.systemBooks(
    systemId,
    limit: limit,
    offset: offset,
    shelf: shelf,
    category: category,
    folder: folder,
  );

  @override
  Future<ShelfGroupsResponse> shelfGroups(String systemId, ShelfQuery shelf) =>
      _server.shelfGroups(systemId, shelf);

  @override
  Future<ShelfFacetsResponse> shelfFacets(String systemId) => _server.shelfFacets(systemId);

  @override
  Future<SearchResponse> search(String query, {String? systemId}) =>
      _server.search(query, systemId: systemId);

  @override
  ImageProvider? systemCover(SystemSummary system) => _server.systemCover(system);

  @override
  ImageProvider? bookCover(String bookId, {String? version}) =>
      _server.bookCover(bookId, version: version);

  @override
  Uri? externalLink(BookDetail book) => _server.externalLink(book);

  @override
  String get externalLinkLabel => _server.externalLinkLabel;
}

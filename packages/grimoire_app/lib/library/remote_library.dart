import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';
import 'library_repository.dart';
import '../offline/disk_cache.dart';

/// A library on a Grimoire server, read through its REST API.
class RemoteLibrary implements LibraryRepository {
  const RemoteLibrary(this.sourceId, this.client, {this.cache});

  /// Prefixes image cache keys, so two libraries never share an entry.
  final String sourceId;
  final GrimoireClient client;

  /// Where pictures are kept between runs, when they are.
  final DiskCache? cache;

  /// The picture at [key], kept on this device when [version] says which one
  /// it is; without one, it could change and the copy here not know.
  GrimoireImage _picture(String key, String? version, Future<Uint8List> Function() fetch) {
    final store = cache;
    final path = '$sourceId/$key';
    return GrimoireImage(
      path,
      store == null || (version ?? '').isEmpty ? fetch : () => store.get(path, fetch),
    );
  }

  @override
  // Children too, so the grid can flatten containers without asking again;
  // and only the start of each description, which is most of a big library's answer.
  Future<List<SystemSummary>> systems(String gameType) =>
      client.systems(gameType: gameType, includeChildren: true, descriptionChars: 400);

  @override
  Future<SystemDetail> system(String systemId) => client.system(systemId);

  @override
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    required int limit,
    required int offset,
    ShelfQuery shelf = const ShelfQuery(),
    String? category,
    String? folder,
  }) => client.systemBooks(
    systemId,
    limit: limit,
    offset: offset,
    shelf: shelf,
    category: category,
    folder: folder,
  );

  @override
  Future<ShelfGroupsResponse> shelfGroups(String systemId, ShelfQuery shelf) =>
      client.bookGroups(systemId, shelf);

  @override
  Future<ShelfFacetsResponse> shelfFacets(String systemId) => client.bookFacets(systemId);

  @override
  Future<BookDetail> book(String bookId) => client.book(bookId);

  @override
  Future<List<TocEntry>> toc(String bookId) async {
    try {
      return (await client.toc(bookId)).toc;
    } on GrimoireException catch (e) {
      if (e.isNotFound) return const []; // not a PDF, or no outline
      rethrow;
    }
  }

  @override
  Future<SearchResponse> search(String query, {String? systemId}) =>
      client.search(query, systemId: systemId);

  @override
  ImageProvider? systemCover(SystemSummary system) {
    if (system.hasCover) {
      return _picture(
        'system/${system.id}/cover/${system.coverImage ?? ''}',
        system.coverImage,
        () => client.systemCover(system.id, version: system.coverImage),
      );
    }
    final book = system.coverBookId;
    return book == null ? null : bookCover(book);
  }

  @override
  ImageProvider? bookCover(String bookId, {String? version}) => _picture(
    'book/$bookId/thumb/${version ?? ''}',
    version,
    () => client.bookThumbnail(bookId, version: version),
  );

  @override
  ImageProvider page(
    BookDetail book,
    int page, {
    required double width,
    required double pixelRatio,
  }) {
    final pixels = renderWidthFor(width * pixelRatio);
    return _picture(
      'page/${book.id}/${book.contentToken ?? ''}/$page/$pixels',
      book.contentToken,
      () => client.pageImage(book.id, page, width: pixels),
    );
  }

  @override
  Uri? externalLink(BookDetail book) =>
      client.resolve('/library/book/${Uri.encodeComponent(book.id)}');

  @override
  String get externalLinkLabel => 'Open in browser';
}

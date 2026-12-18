import 'package:flutter/painting.dart';
import 'package:grimoire_client/grimoire_client.dart';

/// Widths pages are rendered at. Asking only for these keeps the page caches
/// (the server's and ours) warm instead of rendering every window size anew.
const renderWidths = [800, 1000, 1200, 1600, 2000, 2400, 3000];

int renderWidthFor(double pixels) =>
    renderWidths.firstWhere((w) => w >= pixels, orElse: () => renderWidths.last);

/// A library the screens can show, wherever its books live.
///
/// Both kinds answer with the Grimoire API's own models, so every screen
/// works the same on a server's library and on a folder on this Mac.
abstract interface class LibraryRepository {
  /// Top-level systems: role-playing games (`ttrpg`) or wargames (`wargame`).
  Future<List<SystemSummary>> systems(String gameType);

  Future<SystemDetail> system(String systemId);

  Future<SystemBooksPage> systemBooks(String systemId, {required int limit, required int offset});

  Future<BookDetail> book(String bookId);

  /// The book's outline; empty when it has none.
  Future<List<TocEntry>> toc(String bookId);

  Future<SearchResponse> search(String query);

  /// A system's cover, or null for the placeholder.
  ImageProvider? systemCover(SystemSummary system);

  /// A book's cover, or null for the placeholder.
  ImageProvider? bookCover(String bookId, {String? version});

  /// Page [page] (from 1) of [book], for display [width] logical pixels wide.
  ImageProvider page(
    BookDetail book,
    int page, {
    required double width,
    required double pixelRatio,
  });

  /// Where to open [book] outside the app: the web reader, or the file itself.
  Uri? externalLink(BookDetail book);

  /// The button label for [externalLink]: "Open in browser", "Open in another app".
  String get externalLinkLabel;
}

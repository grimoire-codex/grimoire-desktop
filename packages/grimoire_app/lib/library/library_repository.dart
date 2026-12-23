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

  /// A page of a system's books, sorted and filtered by [shelf]; with
  /// [category] (and [folder] inside it), only the books sitting directly there.
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    required int limit,
    required int offset,
    ShelfQuery shelf = const ShelfQuery(),
    String? category,
    String? folder,
  });

  /// The categories and folders of a system's shelf holding books that match
  /// [shelf], with how many in each.
  Future<ShelfGroupsResponse> shelfGroups(String systemId, ShelfQuery shelf);

  /// What the shelf's filters can offer.
  Future<ShelfFacetsResponse> shelfFacets(String systemId);

  Future<BookDetail> book(String bookId);

  /// The book's outline; empty when it has none.
  Future<List<TocEntry>> toc(String bookId);

  /// Full-text search, across the library or within one system.
  Future<SearchResponse> search(String query, {String? systemId});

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

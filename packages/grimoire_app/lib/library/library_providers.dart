import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/app_host.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';
import 'library_repository.dart';
import 'remote_library.dart';
import '../offline/disk_cache.dart';
import '../offline/downloads_view.dart';
import '../offline/offline_items.dart';
import '../offline/offline_library.dart';
import '../offline/reachability.dart';
import '../reader/pdf_reader.dart';
import 'library_prefs.dart';

/// Books per request when filling a system's shelf.
const shelfPageSize = 60;

final _activeKindProvider = Provider<SourceKind?>(
  (ref) => ref.watch(sourcesProvider.select((s) => s.value?.active?.kind)),
);

/// The open library: a server's, or a folder on this computer.
final activeLibraryProvider = Provider<LibraryRepository?>((ref) {
  final id = ref.watch(activeSourceIdProvider);
  final kind = ref.watch(_activeKindProvider);
  if (id == null || kind == null) return null;
  return switch (kind) {
    SourceKind.local => ref.watch(appHostProvider).localLibraries?.open(ref, id),
    SourceKind.remote => _remote(ref, id),
  };
});

LibraryRepository _remote(Ref ref, String id) {
  final offline = ref.watch(offlineItemsProvider.notifier);
  final pdfs = ref.watch(pdfReaderProvider);
  return OfflineLibrary(
    RemoteLibrary(id, ref.watch(clientForSourceProvider(id)), cache: ref.watch(diskCacheProvider)),
    saved: (bookId) => offline.ready(id, 'book', bookId),
    reached: () =>
        ref.read(reachabilityProvider) &&
        (ref.read(sourcesProvider).value?.byId(id)?.isSignedIn ?? false),
    preferSaved: () => ref.read(libraryPrefsProvider)[readSavedPref] == true,
    render: (item, page, width) =>
        pdfs.renderPage(offline.file(item).path, page, pixelWidth: width),
  );
}

/// Ticks when a local library's catalog changes (a scan, indexing progress),
/// so the screens reading it refresh. Always 0 for a server's library.
final libraryRevisionProvider = Provider<int>((ref) {
  final library = ref.watch(activeLibraryProvider);
  if (library is! RevisedLibrary) return 0;
  void changed() => ref.invalidateSelf();
  library.revision.addListener(changed);
  ref.onDispose(() => library.revision.removeListener(changed));
  return library.revision.value;
});

LibraryRepository _library(Ref ref) {
  ref.watch(libraryRevisionProvider);
  ref.watch(reconnectsProvider);
  final library = ref.watch(activeLibraryProvider);
  if (library == null) throw StateError('No library is open');
  return library;
}

/// Top-level systems of one kind: `ttrpg` (the Library) or `wargame` (the Armory).
final systemsProvider = FutureProvider.autoDispose.family<List<SystemSummary>, String>(
  (ref, gameType) => _library(ref).systems(gameType),
);

final systemProvider = FutureProvider.autoDispose.family<SystemDetail, String>(
  (ref, systemId) => _library(ref).system(systemId),
);

/// The clock a shelf's "added this week" filter reads, fixed for the visit so
/// its query (and so its cache key) doesn't change from one build to the next.
final shelfClockProvider = Provider.autoDispose.family<DateTime, String>(
  (ref, systemId) => DateTime.now(),
);

typedef ShelfKey = ({String systemId, ShelfQuery query});

/// A shelf's categories and folders holding matching books, with counts.
final shelfGroupsProvider = FutureProvider.autoDispose.family<ShelfGroupsResponse, ShelfKey>(
  (ref, k) => _library(ref).shelfGroups(k.systemId, k.query),
);

/// What a shelf's filters can offer.
final shelfFacetsProvider = FutureProvider.autoDispose.family<ShelfFacetsResponse, String>(
  (ref, systemId) => _library(ref).shelfFacets(systemId),
);

/// One page of one node of a shelf (a category, or a folder inside one), or of
/// the whole shelf as one list when [category] is null. A book slot asks for
/// its page as it scrolls into view; the page stays cached a few minutes after
/// it scrolls away, so scrolling back doesn't fetch it again.
typedef ShelfPageKey = ({
  String systemId,
  ShelfQuery query,
  String? category,
  String? folder,
  int page,
});

final shelfPageProvider = FutureProvider.autoDispose.family<SystemBooksPage, ShelfPageKey>((
  ref,
  k,
) async {
  final page = await _library(ref).systemBooks(
    k.systemId,
    limit: shelfPageSize,
    offset: k.page * shelfPageSize,
    shelf: k.query,
    category: k.category,
    folder: k.folder,
  );
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 5), link.close);
  ref.onDispose(timer.cancel);
  return page;
});

/// The tags on a system's book folders, by folder path.
final bookFolderTagsProvider = FutureProvider.autoDispose.family<Map<String, List<String>>, String>(
  (ref, systemId) async {
    final client = ref.watch(activeClientProvider);
    if (client == null) return const {};
    return {for (final f in await client.bookFolders(systemId)) f.path: f.tags};
  },
);

/// The books of a system matching a title search, for its search results.
final shelfSearchProvider = FutureProvider.autoDispose.family<SystemBooksPage, ShelfKey>(
  (ref, k) => _library(ref).systemBooks(k.systemId, limit: 50, offset: 0, shelf: k.query),
);

/// Full-text hits inside one system.
final systemSearchProvider = FutureProvider.autoDispose
    .family<SearchResponse, ({String systemId, String query})>(
      (ref, k) => _library(ref).search(k.query, systemId: k.systemId),
    );

final bookProvider = FutureProvider.autoDispose.family<BookDetail, String>(
  (ref, bookId) => _library(ref).book(bookId),
);

final tocProvider = FutureProvider.autoDispose.family<List<TocEntry>, String>(
  (ref, bookId) => _library(ref).toc(bookId),
);

final searchProvider = FutureProvider.autoDispose.family<SearchResponse, String>(
  (ref, query) => _library(ref).search(query),
);

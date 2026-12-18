import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../local/local_library.dart';
import '../local/local_providers.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';
import 'library_repository.dart';
import 'remote_library.dart';

/// Books per request when filling a system's shelf.
const shelfPageSize = 60;

final _activeKindProvider = Provider<SourceKind?>(
  (ref) => ref.watch(sourcesProvider.select((s) => s.value?.active?.kind)),
);

/// The open library: a server's, or a folder on this Mac.
final activeLibraryProvider = Provider<LibraryRepository?>((ref) {
  final id = ref.watch(activeSourceIdProvider);
  final kind = ref.watch(_activeKindProvider);
  if (id == null || kind == null) return null;
  return switch (kind) {
    SourceKind.local => ref.watch(localLibraryProvider(id)),
    SourceKind.remote => RemoteLibrary(id, ref.watch(clientForSourceProvider(id))),
  };
});

/// Ticks when a local library's catalog changes (a scan, indexing progress),
/// so the screens reading it refresh. Always 0 for a server's library.
final libraryRevisionProvider = Provider<int>((ref) {
  final library = ref.watch(activeLibraryProvider);
  if (library is! LocalLibrary) return 0;
  void changed() => ref.invalidateSelf();
  library.revision.addListener(changed);
  ref.onDispose(() => library.revision.removeListener(changed));
  return library.revision.value;
});

LibraryRepository _library(Ref ref) {
  ref.watch(libraryRevisionProvider);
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

/// One page of a system's shelf; the grid asks for pages as they scroll into view.
///
/// A page stays cached for a few minutes after it scrolls away, so scrolling
/// back up doesn't refetch it.
final systemBooksPageProvider = FutureProvider.autoDispose
    .family<SystemBooksPage, ({String systemId, int page})>((ref, arg) async {
      final page = await _library(ref)
          .systemBooks(arg.systemId, limit: shelfPageSize, offset: arg.page * shelfPageSize);
      final link = ref.keepAlive();
      final timer = Timer(const Duration(minutes: 5), link.close);
      ref.onDispose(timer.cancel);
      return page;
    });

final bookProvider = FutureProvider.autoDispose.family<BookDetail, String>(
  (ref, bookId) => _library(ref).book(bookId),
);

final tocProvider = FutureProvider.autoDispose.family<List<TocEntry>, String>(
  (ref, bookId) => _library(ref).toc(bookId),
);

final searchProvider = FutureProvider.autoDispose.family<SearchResponse, String>(
  (ref, query) => _library(ref).search(query),
);

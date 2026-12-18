import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';

/// Books per request when filling a system's shelf.
const shelfPageSize = 60;

GrimoireClient _client(Ref ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) throw StateError('No library is open');
  return client;
}

/// Top-level systems of one kind: `ttrpg` (the Library) or `wargame` (the Armory).
final systemsProvider = FutureProvider.autoDispose.family<List<SystemSummary>, String>(
  (ref, gameType) => _client(ref).systems(gameType: gameType),
);

final systemProvider = FutureProvider.autoDispose.family<SystemDetail, String>(
  (ref, systemId) => _client(ref).system(systemId),
);

/// One page of a system's shelf; the grid asks for pages as they scroll into view.
///
/// A page stays cached for a few minutes after it scrolls away, so scrolling
/// back up doesn't refetch it.
final systemBooksPageProvider = FutureProvider.autoDispose
    .family<SystemBooksPage, ({String systemId, int page})>((ref, arg) async {
      final client = _client(ref);
      final page = await client.systemBooks(
        arg.systemId,
        limit: shelfPageSize,
        offset: arg.page * shelfPageSize,
      );
      final link = ref.keepAlive();
      final timer = Timer(const Duration(minutes: 5), link.close);
      ref.onDispose(timer.cancel);
      return page;
    });

final bookProvider = FutureProvider.autoDispose.family<BookDetail, String>(
  (ref, bookId) => _client(ref).book(bookId),
);

final tocProvider = FutureProvider.autoDispose.family<List<TocEntry>, String>((ref, bookId) async {
  try {
    return (await _client(ref).toc(bookId)).toc;
  } on GrimoireException catch (e) {
    if (e.isNotFound) return const []; // not a PDF, or no outline
    rethrow;
  }
});

final searchProvider = FutureProvider.autoDispose.family<SearchResponse, String>(
  (ref, query) => _client(ref).search(query),
);

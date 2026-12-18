import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';

import 'grimoire_image.dart';

/// Image providers for the open source, keyed so two libraries never share a cache entry.
class SourceImages {
  const SourceImages(this.sourceId, this.client);

  final String sourceId;
  final GrimoireClient client;

  GrimoireImage bookThumbnail(String bookId, {String? version}) => GrimoireImage(
    '$sourceId/book/$bookId/thumb/${version ?? ''}',
    () => client.bookThumbnail(bookId, version: version),
  );

  /// The system's own cover, else its cover book's thumbnail, else null.
  GrimoireImage? systemCover(SystemSummary system) {
    if (system.hasCover) {
      return GrimoireImage(
        '$sourceId/system/${system.id}/cover/${system.coverImage ?? ''}',
        () => client.systemCover(system.id, version: system.coverImage),
      );
    }
    final book = system.coverBookId;
    return book == null ? null : bookThumbnail(book);
  }

  GrimoireImage page(String bookId, int page, {required int width, String? contentToken}) =>
      GrimoireImage(
        '$sourceId/page/$bookId/${contentToken ?? ''}/$page/$width',
        () => client.pageImage(bookId, page, width: width),
      );
}

/// Image providers for the open library, or null when none is open.
final sourceImagesProvider = Provider<SourceImages?>((ref) {
  final id = ref.watch(activeSourceIdProvider);
  final client = ref.watch(activeClientProvider);
  return id == null || client == null ? null : SourceImages(id, client);
});

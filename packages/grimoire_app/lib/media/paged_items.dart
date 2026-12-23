import 'package:flutter/foundation.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'gallery_kind.dart';

/// A list fetched a page at a time: one folder's items, or the whole
/// collection's. The first page is small so a folder opens quickly; later
/// ones are bigger.
class PagedItems extends ChangeNotifier {
  PagedItems(this._fetch);

  final Future<ItemPage> Function(int limit, int offset) _fetch;

  static const firstPage = 60;
  static const laterPage = 200;

  final items = <GalleryItem>[];
  int? total;
  bool loading = false;
  String? error;
  bool _disposed = false;

  bool get started => total != null || loading || error != null;
  bool get hasMore => total == null || items.length < total!;

  /// Fetches the next page, unless one is already on its way or all are in.
  Future<void> more() async {
    if (loading || !hasMore) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await _fetch(items.isEmpty ? firstPage : laterPage, items.length);
      if (_disposed) return;
      total = page.total;
      items.addAll(page.items);
      // A page that comes back short means the list moved under us: stop.
      if (page.items.isEmpty) total = items.length;
    } on GrimoireException catch (e) {
      if (_disposed) return;
      error = describe(e);
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Starts the first page if nothing has been asked for yet.
  void start() {
    if (!started) more();
  }

  static String describe(GrimoireException e) => e.message;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

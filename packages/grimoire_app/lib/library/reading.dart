import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import 'library_prefs.dart';

/// How many recently opened books the library remembers, as the web's default.
const recentBooksKept = 5;

/// A book recently opened, as the library's strip shows it.
class RecentBook {
  const RecentBook({
    required this.id,
    required this.title,
    this.pageCount,
    this.hasThumbnail = true,
    this.coverVersion,
    required this.openedAt,
  });

  factory RecentBook.fromJson(Map<String, Object?> j) => RecentBook(
    id: '${j['id']}',
    title: '${j['title'] ?? ''}',
    pageCount: j['page_count'] is int ? j['page_count']! as int : null,
    hasThumbnail: j['has_thumbnail'] != false,
    coverVersion: j['cover_version'] as String?,
    openedAt: j['opened_at'] is int ? j['opened_at']! as int : 0,
  );

  final String id;
  final String title;
  final int? pageCount;
  final bool hasThumbnail;
  final String? coverVersion;

  /// Milliseconds since the epoch.
  final int openedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'page_count': pageCount,
    'has_thumbnail': hasThumbnail,
    'cover_version': coverVersion,
    'opened_at': openedAt,
  };
}

/// Where each book was left, and what was opened lately.
class Reading {
  const Reading({this.pages = const {}, this.recent = const []});

  final Map<String, int> pages;
  final List<RecentBook> recent;

  /// How far through [bookId] it was left, 0 to 1, or null for not started.
  double? progress(String bookId, int? pageCount) {
    final page = pages[bookId];
    if (page == null || pageCount == null || pageCount <= 0) return null;
    return (page / pageCount).clamp(0.0, 1.0);
  }

  Map<String, Object?> toJson() => {
    'pages': pages,
    'recent': [for (final b in recent) b.toJson()],
  };
}

/// Reading progress on this computer, by library and user, as the web keeps
/// it in the browser: the last page of each book, and the books opened lately.
class ReadingProgress extends Notifier<Reading> {
  String? _key;
  bool _loaded = false;

  /// Done once what was saved is here (see [readingReadyProvider]).
  Future<void> loading = Future.value();

  @override
  Reading build() {
    _loaded = false;
    final source = ref.watch(activeSourceIdProvider);
    final user = ref.watch(currentUserProvider.select((u) => u.value?.id));
    if (source == null) return const Reading();
    final key = 'reading:$source:${user ?? 'local'}';
    _key = key;
    loading = _load(key);
    return const Reading();
  }

  Future<void> _load(String key) async {
    final store = ref.read(libraryPrefsStoreProvider);
    final saved = await store.read(key);
    if (!ref.mounted || _key != key) return;
    final pages = <String, int>{
      for (final e in ((saved['pages'] as Map?) ?? const {}).entries)
        if (e.value is int) '${e.key}': e.value as int,
    };
    final recent = [
      for (final r in (saved['recent'] as List?) ?? const [])
        if (r is Map) RecentBook.fromJson(r.cast<String, Object?>()),
    ];
    // What changed while it was being read wins, and is saved with the rest.
    final changed = state.pages.isNotEmpty || state.recent.isNotEmpty;
    final opened = {for (final b in state.recent) b.id};
    state = Reading(
      pages: {...pages, ...state.pages},
      recent: [
        ...state.recent,
        ...recent.where((b) => !opened.contains(b.id)),
      ].take(recentBooksKept).toList(),
    );
    _loaded = true;
    if (changed) unawaited(store.write(key, state.toJson()));
  }

  void _save(Reading next) {
    state = next;
    final key = _key;
    // Not before what was saved is here: this would take its place.
    if (key != null && _loaded) {
      unawaited(ref.read(libraryPrefsStoreProvider).write(key, next.toJson()));
    }
  }

  /// [book] was opened: it goes to the front of the recent books.
  void opened(BookDetail book) => _save(
    Reading(
      pages: state.pages,
      recent: [
        RecentBook(
          id: book.id,
          title: book.title,
          pageCount: book.pageCount,
          hasThumbnail: book.hasThumbnail != false,
          coverVersion: book.coverVersion,
          openedAt: DateTime.now().millisecondsSinceEpoch,
        ),
        ...state.recent.where((b) => b.id != book.id),
      ].take(recentBooksKept).toList(),
    ),
  );

  /// [bookId] is now open at [page].
  void turned(String bookId, int page) {
    if (state.pages[bookId] == page) return;
    _save(Reading(pages: {...state.pages, bookId: page}, recent: state.recent));
  }

  /// Starts [bookId] over: it opens at its first page again.
  void reset(String bookId) =>
      _save(Reading(pages: {...state.pages}..remove(bookId), recent: state.recent));

  /// Takes [bookId] off the recent books.
  void forget(String bookId) =>
      _save(Reading(pages: state.pages, recent: [...state.recent.where((b) => b.id != bookId)]));
}

final readingProvider = NotifierProvider<ReadingProgress, Reading>(ReadingProgress.new);

/// Ready once it is known who is reading and where they left each book. The
/// readers wait for it, so a book opens at its page even as the app starts.
final readingReadyProvider = FutureProvider.autoDispose<void>((ref) async {
  try {
    await ref.watch(currentUserProvider.future);
  } on Object {
    // Unknown: read, and remembered, as nobody in particular.
  }
  await ref.read(readingProvider.notifier).loading;
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import 'gallery_kind.dart';

/// How a gallery's items are laid out.
enum GalleryLayout { cards, compact, list }

/// What the user has done to a gallery: its filter and order, grouping,
/// layout and the folders opened. Kept for as long as the app runs, so going
/// back from an item finds the gallery as it was left.
class GalleryViewState {
  const GalleryViewState({
    this.filter = const MediaFilter(),
    this.grouped = true,
    this.layout = GalleryLayout.cards,
    this.expanded = const {},
  });

  final MediaFilter filter;
  final bool grouped;
  final GalleryLayout layout;

  /// Folder sections that are open, by key; every one starts closed.
  final Set<String> expanded;

  GalleryViewState copyWith({
    MediaFilter? filter,
    bool? grouped,
    GalleryLayout? layout,
    Set<String>? expanded,
  }) => GalleryViewState(
    filter: filter ?? this.filter,
    grouped: grouped ?? this.grouped,
    layout: layout ?? this.layout,
    expanded: expanded ?? this.expanded,
  );
}

class GalleryViewNotifier extends Notifier<GalleryViewState> {
  GalleryViewNotifier(this.key);

  /// The library and collection, `<source>:<type>`.
  final String key;

  @override
  GalleryViewState build() => const GalleryViewState();

  void setFilter(MediaFilter filter) => state = state.copyWith(filter: filter);
  void setGrouped(bool grouped) => state = state.copyWith(grouped: grouped);
  void setLayout(GalleryLayout layout) => state = state.copyWith(layout: layout);

  void toggle(String section) {
    final next = {...state.expanded};
    if (!next.remove(section)) next.add(section);
    state = state.copyWith(expanded: next);
  }

  void collapseAll() => state = state.copyWith(expanded: const {});
}

/// A gallery's view state, by `<source>:<type>`.
final galleryViewProvider = NotifierProvider.family<GalleryViewNotifier, GalleryViewState, String>(
  GalleryViewNotifier.new,
);

typedef GroupsQuery = ({GalleryKind kind, MediaFilter filter});

/// The folders holding items that match a filter, with counts.
final galleryGroupsProvider = FutureProvider.autoDispose.family<FolderGroupsResponse, GroupsQuery>(
  (ref, q) => q.kind.groups(ref.watch(activeClientProvider)!, q.filter),
);

/// How many items the collection holds, unfiltered.
final galleryTotalProvider = FutureProvider.autoDispose.family<int, GalleryKind>(
  (ref, kind) async =>
      (await kind.page(ref.watch(activeClientProvider)!, const MediaFilter(), null, 1, 0)).total,
);

/// The collection's folder tags, by folder path.
final galleryFolderTagsProvider = FutureProvider.autoDispose
    .family<Map<String, List<String>>, GalleryKind>(
      (ref, kind) => kind.folderTags(ref.watch(activeClientProvider)!),
    );

/// The tags in use in a collection (`map`, `token`, `audio`), for filtering.
final tagsInUseProvider = FutureProvider.autoDispose.family<List<TagListItem>, String>(
  (ref, type) => ref.watch(activeClientProvider)!.tagsInUse(type),
);

/// Every tag in the library, for suggestions when tagging.
final allTagsProvider = FutureProvider.autoDispose<List<TagListItem>>(
  (ref) => ref.watch(activeClientProvider)!.tags(),
);

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';
import 'media_providers.dart' show GalleryLayout;

/// One item as a gallery shows it, whatever the collection.
class GalleryItem {
  const GalleryItem({
    required this.id,
    required this.name,
    this.details = '',
    this.thumbnail,
    this.isArchive = false,
    this.isMissing = false,
    this.isExplicit = false,
    this.isVideo = false,
    this.versions = 0,
    this.tags = const [],
    this.data,
  });

  final String id;
  final String name;

  /// The line under the name: its size, say.
  final String details;
  final GrimoireImage? thumbnail;
  final bool isArchive;
  final bool isMissing;

  /// Marked as explicit (a token for adults).
  final bool isExplicit;

  /// Animated: shown with a film placeholder when it has no thumbnail.
  final bool isVideo;

  /// How many other versions this item stands for.
  final int versions;
  final List<String> tags;

  /// The collection's own record of the item, for its own buttons.
  final Object? data;
}

/// A collection's folders as the gallery labels them: their tags by path, and
/// those holding token-editor frames.
typedef FolderInfo = ({Map<String, List<String>> tags, Set<String> frames});

/// One page of a gallery's items, and how many there are in all.
typedef ItemPage = ({int total, List<GalleryItem> items});

/// A gallery collection: what it is called, where it lives, and how its
/// items, folder groups and folder tags are fetched.
class GalleryKind {
  const GalleryKind({
    required this.type,
    required this.title,
    required this.one,
    required this.many,
    required this.route,
    required this.archiveType,
    required this.icon,
    required this.sorts,
    required this.page,
    required this.groups,
    required this.folderTags,
    required this.setFolderTags,
    this.emptyHint = '',
    this.square = false,
    this.defaultSort = 'name',
    this.defaultLayout = GalleryLayout.cards,
    this.twoLineRows = false,
    this.itemActions,
    this.folderActions,
    this.headerActions,
  });

  /// `map`, `token` or `audio`.
  final String type;

  /// The gallery's heading: `Maps`.
  final String title;

  /// One item and several, in words: `map`, `maps`.
  final String one;
  final String many;

  /// The gallery's route; an item's is `<route>/<id>`.
  final String route;

  /// The archive download's scope: `map_folder`.
  final String archiveType;
  final IconData icon;

  /// The orders offered, by server name: label.
  final Map<String, String> sorts;

  /// Shown when the collection is empty.
  final String emptyHint;

  /// Whether items are square pictures shown whole (tokens), rather than
  /// wide ones cropped to fill their card (maps).
  final bool square;

  /// The order and layout the gallery opens in.
  final String defaultSort;
  final GalleryLayout defaultLayout;

  /// Whether a list row shows its details under its name (a track's artist,
  /// album and length) rather than in a column at its end (a map's size).
  final bool twoLineRows;

  /// Buttons on an item: over a card's picture ([card]), or along its row.
  final Widget Function(GalleryItem item, {required bool card})? itemActions;

  /// More buttons in a folder's header: for folder [path] named [name], its
  /// items matching [filter].
  final List<Widget> Function(String path, String name, MediaFilter filter)? folderActions;

  /// More buttons beside the gallery's heading.
  final List<Widget> Function()? headerActions;

  final Future<ItemPage> Function(
    GrimoireClient client,
    MediaFilter filter,
    String? folder,
    int limit,
    int offset,
  )
  page;
  final Future<FolderGroupsResponse> Function(GrimoireClient client, MediaFilter filter) groups;
  final Future<FolderInfo> Function(GrimoireClient client) folderTags;
  final Future<void> Function(GrimoireClient client, String path, List<String> tags) setFolderTags;

  /// `3 maps`, `1 map`.
  String count(int n) => '$n ${n == 1 ? one : many}';
}

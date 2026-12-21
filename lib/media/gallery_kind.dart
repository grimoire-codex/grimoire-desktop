import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';

/// One item as a gallery shows it, whatever the collection.
class GalleryItem {
  const GalleryItem({
    required this.id,
    required this.name,
    this.details = '',
    this.thumbnail,
    this.isArchive = false,
    this.isMissing = false,
    this.versions = 0,
    this.tags = const [],
  });

  final String id;
  final String name;

  /// The line under the name: its size, say.
  final String details;
  final GrimoireImage? thumbnail;
  final bool isArchive;
  final bool isMissing;

  /// How many other versions this item stands for.
  final int versions;
  final List<String> tags;
}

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

  final Future<ItemPage> Function(
    GrimoireClient client,
    MediaFilter filter,
    String? folder,
    int limit,
    int offset,
  )
  page;
  final Future<FolderGroupsResponse> Function(GrimoireClient client, MediaFilter filter) groups;
  final Future<Map<String, List<String>>> Function(GrimoireClient client) folderTags;
  final Future<void> Function(GrimoireClient client, String path, List<String> tags) setFolderTags;

  /// `3 maps`, `1 map`.
  String count(int n) => '$n ${n == 1 ? one : many}';
}

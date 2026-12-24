import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../sources/client_providers.dart';
import '../widgets/cover_tile.dart';
import '../widgets/grimoire_image.dart';
import 'library_providers.dart';
import 'system_card.dart' show FavoriteHeart;

/// The kinds of things that can be favorited or tagged, in the order pages
/// list them, with their headings.
const itemKinds = {
  'system': 'Systems',
  'book': 'Books',
  'map': 'Maps',
  'token': 'Tokens',
  'audio': 'Audio',
  'model': 'Models',
};

/// An item as a page of favorites or of a tag gets it from the server: its
/// type, id, and what the server says of it.
class LibraryItem {
  const LibraryItem(this.json);

  final Map<String, Object?> json;

  String get type => '${json['item_type'] ?? ''}';
  String get id => '${json['item_id'] ?? ''}';

  String get title {
    for (final k in ['title', 'name', 'display', 'filename']) {
      final v = json[k];
      if (v is String && v.isNotEmpty) return v;
    }
    return id;
  }

  String get subtitle => switch (type) {
    'book' => [
      if (json['category'] case final String c when c.isNotEmpty) c,
      if (json['page_count'] case final int p) '$p pages',
    ].join(' · '),
    'system' => [
      for (final p in (json['publishers'] as List? ?? const []))
        if (p is Map && p['name'] != null) '${p['name']}',
    ].join(', '),
    _ => '',
  };

  /// Where it opens, or null for a kind this app has no page for.
  String? get route => switch (type) {
    'book' => '/read/${Uri.encodeComponent(id)}',
    'system' => '/system/${Uri.encodeComponent(id)}',
    'map' => '/maps/${Uri.encodeComponent(id)}',
    'token' => '/tokens/${Uri.encodeComponent(id)}',
    'audio' => '/audio/${Uri.encodeComponent(id)}',
    _ => null,
  };
}

/// Any library item as a cover with its heart: a book, system, map, token or
/// track; opened with a click.
class LibraryItemTile extends ConsumerWidget {
  const LibraryItemTile({super.key, required this.item});

  final LibraryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(activeLibraryProvider);
    final client = ref.watch(activeClientProvider);
    final source = ref.watch(activeSourceIdProvider) ?? '';
    final j = item.json;
    final ImageProvider? image = client == null
        ? null
        : switch (item.type) {
            'book' when j['has_thumbnail'] != false => library?.bookCover(item.id),
            'system' when j['has_cover'] == true => GrimoireImage(
              '$source/system/${item.id}/cover/',
              () => client.systemCover(item.id),
            ),
            'system' when j['cover_book_id'] is String => library?.bookCover(
              j['cover_book_id']! as String,
            ),
            'map' when j['has_thumbnail'] == true => GrimoireImage(
              '$source/map/${item.id}/thumb',
              () => client.mapThumbnail(item.id),
            ),
            'token' when j['has_thumbnail'] == true => GrimoireImage(
              '$source/token/${item.id}/thumb',
              () => client.tokenThumbnail(item.id),
            ),
            'audio' when j['has_artwork'] == true => GrimoireImage(
              '$source/audio/${item.id}/art',
              () => client.audioArtwork(item.id),
            ),
            _ => null,
          };
    final route = item.route;
    return CoverTile(
      key: Key('item-${item.type}-${item.id}'),
      title: item.title,
      subtitle: item.subtitle.isEmpty ? null : item.subtitle,
      image: image,
      placeholderIcon: switch (item.type) {
        'system' => Icons.collections_bookmark_outlined,
        'map' => Icons.map_outlined,
        'token' => Icons.person_pin_circle_outlined,
        'audio' => Icons.music_note_outlined,
        'model' => Icons.view_in_ar_outlined,
        _ => Icons.menu_book_outlined,
      },
      corner: FavoriteHeart(type: item.type, id: item.id),
      onTap: () {
        if (route == null) return;
        item.type == 'book' ? context.push(route) : context.go(route);
      },
    );
  }
}

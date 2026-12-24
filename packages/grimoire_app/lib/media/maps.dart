import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';
import 'gallery.dart';
import 'gallery_kind.dart';

GalleryItem _mapItem(GrimoireClient client, MapOut m) => GalleryItem(
  id: m.id,
  name: m.filename,
  details: formatFileSize(m.fileSize),
  thumbnail: m.hasThumbnail == true
      ? GrimoireImage('map/${m.id}/thumb', () => client.mapThumbnail(m.id))
      : null,
  isArchive: m.isArchive,
  isMissing: m.isMissing,
  versions: m.variantCount,
  tags: m.tags,
);

/// The library's maps, as a gallery shows them.
final mapsGallery = GalleryKind(
  type: 'map',
  title: 'Maps',
  one: 'map',
  many: 'maps',
  route: '/maps',
  archiveType: 'map_folder',
  icon: Icons.map_outlined,
  sorts: const {'name': 'Name', 'size': 'Size'},
  emptyHint: 'No maps found. Add maps to /library/maps/ and rescan.',
  page: (client, filter, folder, limit, offset) async {
    final page = await client.maps(filter, folder: folder, limit: limit, offset: offset);
    return (total: page.total, items: [for (final m in page.maps) _mapItem(client, m)]);
  },
  groups: (client, filter) => client.mapGroups(filter),
  folderTags: (client) async => (
    tags: {for (final f in (await client.mapFolders()).folders) f.path: f.tags},
    frames: const <String>{},
  ),
  setFolderTags: (client, path, tags) => client.setMapFolderTags(path, tags),
);

/// The Maps section: the gallery, opened at [folder].
class MapsView extends StatelessWidget {
  const MapsView({super.key, this.folder = ''});

  final String folder;

  @override
  Widget build(BuildContext context) =>
      MediaGallery(key: ValueKey('maps-$folder'), kind: mapsGallery, folder: folder);
}

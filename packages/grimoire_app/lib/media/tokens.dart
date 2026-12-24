import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';
import 'gallery.dart';
import 'gallery_kind.dart';

GalleryItem _tokenItem(GrimoireClient client, TokenOut t) => GalleryItem(
  id: t.id,
  name: t.filename,
  details: formatFileSize(t.fileSize),
  thumbnail: t.hasThumbnail == true
      ? GrimoireImage('token/${t.id}/thumb', () => client.tokenThumbnail(t.id))
      : null,
  isArchive: t.isArchive,
  isMissing: t.isMissing,
  isExplicit: t.isExplicit,
  isVideo: t.isVideo,
  versions: t.variantCount,
  tags: t.tags,
);

/// The library's tokens, as a gallery shows them. Explicit ones are left out
/// by the server for whoever doesn't see them.
final tokensGallery = GalleryKind(
  type: 'token',
  title: 'Tokens',
  one: 'token',
  many: 'tokens',
  route: '/tokens',
  archiveType: 'token_folder',
  icon: Icons.person_pin_circle_outlined,
  sorts: const {'name': 'Name', 'size': 'Size'},
  emptyHint: 'No tokens found. Add tokens to /library/tokens/ and rescan.',
  square: true,
  page: (client, filter, folder, limit, offset) async {
    final page = await client.tokens(filter, folder: folder, limit: limit, offset: offset);
    return (total: page.total, items: [for (final t in page.tokens) _tokenItem(client, t)]);
  },
  groups: (client, filter) => client.tokenGroups(filter),
  folderTags: (client) async {
    final folders = await client.tokenFolders();
    return (
      tags: {for (final f in folders.folders) f.path: f.tags},
      frames: {...folders.frameFolders},
    );
  },
  setFolderTags: (client, path, tags) => client.setTokenFolderTags(path, tags),
);

/// The Tokens section: the gallery, opened at [folder].
class TokensView extends StatelessWidget {
  const TokensView({super.key, this.folder = ''});

  final String folder;

  @override
  Widget build(BuildContext context) =>
      MediaGallery(key: ValueKey('tokens-$folder'), kind: tokensGallery, folder: folder);
}

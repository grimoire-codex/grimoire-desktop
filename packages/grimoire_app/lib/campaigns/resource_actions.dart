import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import '../widgets/open_file.dart';
import '../widgets/save_file.dart';
import '../app/app_host.dart';

/// The small picture for a linked resource or a search hit: a book's cover, a
/// map's or token's thumbnail, a track's artwork, or an uploaded image itself.
GrimoireImage? resourceThumbnail(
  GrimoireClient client, {
  required String type,
  required String id,
  String? campaignId,
  bool hasThumbnail = false,
  bool isImage = false,
}) {
  if (type == 'file') {
    if (!isImage || campaignId == null) return null;
    return GrimoireImage(
      'campaign/$campaignId/file/$id',
      () async => (await client.campaignFile(campaignId, id)).bytes,
    );
  }
  if (!hasThumbnail) return null;
  return switch (type) {
    'book' => GrimoireImage('book/$id/thumb', () => client.bookThumbnail(id)),
    'map' => GrimoireImage('map/$id/thumb', () => client.mapThumbnail(id)),
    'token' => GrimoireImage('token/$id/thumb', () => client.tokenThumbnail(id)),
    'audio' => GrimoireImage('audio/$id/artwork', () => client.audioArtwork(id)),
    _ => null,
  };
}

IconData resourceIcon(String type) => switch (type) {
  'book' => Icons.menu_book_outlined,
  'map' => Icons.map_outlined,
  'token' => Icons.person_pin_circle_outlined,
  'audio' => Icons.music_note_outlined,
  'model' => Icons.view_in_ar_outlined,
  _ => Icons.insert_drive_file_outlined,
};

/// Whether the resource is shown in the app: a book in the reader, a map,
/// token or uploaded picture in the image viewer.
bool viewsInApp(LinkedResourceOut r) =>
    const {'book', 'map', 'token'}.contains(r.resourceType) ||
    (r.resourceType == 'file' && r.isImage);

/// Whether the resource is a file that can be saved to the computer.
bool canSaveCopy(LinkedResourceOut r) =>
    const {'map', 'token', 'audio', 'file'}.contains(r.resourceType);

/// What clicking the resource does, as its tooltip says it.
String openLabel(LinkedResourceOut r) => switch (r.resourceType) {
  'book' => 'Read',
  'map' || 'token' => 'View',
  'audio' => 'Play',
  'model' => '3D models open in the web app for now',
  _ => r.isImage ? 'View' : 'Open',
};

Future<Download> _download(GrimoireClient client, String campaignId, LinkedResourceOut r) =>
    r.resourceType == 'file'
    ? client.campaignFile(campaignId, r.resourceId)
    : client.mediaFile(r.resourceType, r.resourceId);

void _tell(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

/// Opens [r]: books in the reader, pictures in the viewer, and other files in
/// the app the computer uses for them. A file of a kind that could run
/// something is saved instead.
Future<void> openResource(
  BuildContext context,
  WidgetRef ref,
  String campaignId,
  LinkedResourceOut r,
) async {
  if (r.resourceType == 'book') {
    await context.push('/read/${Uri.encodeComponent(r.resourceId)}');
    return;
  }
  if (r.resourceType == 'map' || r.resourceType == 'token' || r.resourceType == 'audio') {
    final route = r.resourceType == 'audio' ? 'audio' : '${r.resourceType}s';
    await context.push('/$route/${Uri.encodeComponent(r.resourceId)}');
    return;
  }
  if (viewsInApp(r)) {
    await showDialog<void>(
      context: context,
      builder: (_) => ResourceImageViewer(campaignId: campaignId, resource: r),
    );
    return;
  }
  if (r.resourceType == 'model') {
    _tell(context, '3D models open in the web app for now.');
    return;
  }
  final client = ref.read(activeClientProvider);
  if (client == null) return;
  try {
    final file = await _download(client, campaignId, r);
    final name = file.filename ?? r.name;
    if (!canOpenFile(name)) {
      if (context.mounted) await _saveAs(context, ref, name, file);
      return;
    }
    final opened = await ref.read(openFileProvider)(name, file.bytes);
    if (!opened && context.mounted) {
      _tell(context, 'No app on this ${ref.read(appHostProvider).device} opens $name.');
    }
  } on GrimoireException catch (e) {
    if (context.mounted) _tell(context, describeError(e));
  }
}

/// Saves a copy of [r] where the user chooses.
Future<void> saveResourceCopy(
  BuildContext context,
  WidgetRef ref,
  String campaignId,
  LinkedResourceOut r,
) async {
  final client = ref.read(activeClientProvider);
  if (client == null) return;
  try {
    final file = await _download(client, campaignId, r);
    if (context.mounted) await _saveAs(context, ref, file.filename ?? r.name, file);
  } on GrimoireException catch (e) {
    if (context.mounted) _tell(context, describeError(e));
  }
}

Future<void> _saveAs(BuildContext context, WidgetRef ref, String name, Download file) async {
  final path = await ref.read(saveBytesProvider)(safeFileName(name), file.bytes);
  if (path != null && context.mounted) _tell(context, 'Saved to $path');
}

/// A map, token or uploaded picture at full size, to pan and zoom.
class ResourceImageViewer extends ConsumerWidget {
  const ResourceImageViewer({super.key, required this.campaignId, required this.resource});

  final String campaignId;
  final LinkedResourceOut resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final r = resource;
    final image = client == null
        ? null
        : GrimoireImage('resource/$campaignId/${r.resourceType}/${r.resourceId}/full', () async {
            return switch (r.resourceType) {
              'map' => client.mapImage(r.resourceId),
              'token' => (await client.mediaFile('token', r.resourceId)).bytes,
              _ => (await client.campaignFile(campaignId, r.resourceId)).bytes,
            };
          });
    return Dialog(
      key: const Key('resource-viewer'),
      insetPadding: const EdgeInsets.all(32),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
            child: Row(
              children: [
                Icon(resourceIcon(r.resourceType), size: 18, color: GrimoireColors.textDim),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    r.name,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  key: const Key('viewer-save'),
                  onPressed: () => saveResourceCopy(context, ref, campaignId, r),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Save a copy…'),
                ),
                IconButton(
                  key: const Key('viewer-close'),
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ColoredBox(
              color: GrimoireColors.bgDeep,
              child: image == null
                  ? const SizedBox.expand()
                  : InteractiveViewer(
                      maxScale: 8,
                      child: Center(
                        child: Image(
                          key: const Key('viewer-image'),
                          image: image,
                          fit: BoxFit.contain,
                          frameBuilder: (context, child, frame, sync) =>
                              frame == null && !sync ? const CircularProgressIndicator() : child,
                          errorBuilder: (_, _, _) => const Text(
                            'This picture could not be loaded.',
                            style: TextStyle(color: GrimoireColors.textMuted),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

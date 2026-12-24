import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import 'gallery.dart';
import 'media_page.dart';
import 'media_providers.dart';
import 'tokens.dart';
import 'zoom_image.dart';

final tokenDetailProvider = FutureProvider.autoDispose.family<TokenDetailResponse, String>(
  (ref, id) => ref.watch(activeClientProvider)!.token(id),
);

/// One token at full size, to pan and zoom, with its details, tags and
/// versions beside it. Mirrors the web's `TokenDetailView`.
class TokenView extends ConsumerWidget {
  const TokenView({super.key, required this.tokenId});

  final String tokenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final token = ref.watch(tokenDetailProvider(tokenId));
    return AsyncBody(
      value: token,
      onRetry: () => ref.invalidate(tokenDetailProvider(tokenId)),
      data: (t) => _TokenPage(key: ValueKey(t.id), token: t),
    );
  }
}

class _TokenPage extends ConsumerStatefulWidget {
  const _TokenPage({super.key, required this.token});

  final TokenDetailResponse token;

  @override
  ConsumerState<_TokenPage> createState() => _TokenPageState();
}

class _TokenPageState extends ConsumerState<_TokenPage> {
  bool _savingExplicit = false;

  TokenDetailResponse get _t => widget.token;
  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _changed() {
    ref.invalidate(tokenDetailProvider(_t.id));
    ref.invalidate(galleryFolderTagsProvider);
    ref.invalidate(tagsInUseProvider('token'));
  }

  Future<void> _setExplicit(bool explicit) async {
    setState(() => _savingExplicit = true);
    try {
      await _client.updateToken(_t.id, TokenUpdate(isExplicit: explicit));
      _changed();
    } on GrimoireException catch (e) {
      if (mounted) mediaTell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _savingExplicit = false);
    }
  }

  Widget _message(IconData icon, String text, Widget action) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: GrimoireColors.textMuted),
          const SizedBox(height: 12),
          Text(
            text,
            key: const Key('token-message'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: GrimoireColors.textMuted),
          ),
          const SizedBox(height: 16),
          action,
        ],
      ),
    ),
  );

  Widget _pane() {
    if (_t.isArchive) {
      return _message(
        Icons.folder_zip_outlined,
        'This is an archive file and cannot be previewed. Download it to open its contents.',
        FilledButton.icon(
          key: const Key('token-archive-download'),
          onPressed: () => saveMediaDownload(
            context,
            ref,
            _t.filename,
            () => _client.streamMediaFile('token', _t.id),
          ),
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Download'),
        ),
      );
    }
    if (_t.isVideo) {
      return _message(
        Icons.movie_outlined,
        'Animated tokens play in your video app.',
        FilledButton.icon(
          key: const Key('token-play'),
          onPressed: () =>
              openMediaInApp(context, ref, type: 'token', id: _t.id, name: _t.filename),
          icon: const Icon(Icons.play_arrow, size: 18),
          label: const Text('Play'),
        ),
      );
    }
    return ZoomImage(
      key: ValueKey('token-${_t.id}'),
      image: GrimoireImage('token/${_t.id}/file', () => _client.tokenImage(_t.id)),
      placeholder: _t.hasThumbnail == true
          ? GrimoireImage('token/${_t.id}/thumb', () => _client.tokenThumbnail(_t.id))
          : null,
      error: 'This token could not be loaded.',
      // At its own size; zooming enlarges it.
      fit: BoxFit.scaleDown,
    );
  }

  @override
  Widget build(BuildContext context) {
    final curate = canCurate(ref.watch(currentUserProvider).value);
    return MediaPage(
      kind: tokensGallery,
      id: _t.id,
      title: _t.filename,
      filename: _t.filename,
      folder: _t.folderPath,
      mainId: _t.variantMainId,
      versions: versionOptions(
        id: _t.id,
        filename: _t.filename,
        mainId: _t.variantMainId,
        mainKind: _t.variantMainKind,
        mainLabel: _t.variantMainLabel,
        mainFilename: _t.variantMainFilename,
        variants: _t.variants,
      ),
      pane: _pane(),
      details: [
        const DetailHeading('Token details'),
        if (curate)
          CheckboxListTile(
            key: const Key('token-explicit'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Explicit content'),
            subtitle: const Text('Hidden from people who don\'t see explicit content.'),
            value: _t.isExplicit,
            onChanged: _savingExplicit ? null : (v) => _setExplicit(v ?? false),
          )
        else if (_t.isExplicit)
          const DetailRow('Content', 'Explicit'),
        ...locationDetails(
          context,
          folder: _t.folderPath,
          sourceSystemId: _t.sourceSystemId,
          fileSize: _t.fileSize,
          width: _t.pixelWidth,
          height: _t.pixelHeight,
        ),
        if (_t.folderPath.isNotEmpty) ...[
          const SizedBox(height: 14),
          TagSection(
            title: 'Folder tags',
            name: 'folder',
            tags: _t.folderTags,
            canEdit: curate,
            onSave: (tags) async {
              await _client.setTokenFolderTags(_t.folderPath, tags);
              _changed();
            },
          ),
        ],
        const SizedBox(height: 14),
        TagSection(
          title: 'Token tags',
          name: 'token',
          tags: _t.tags,
          canEdit: curate,
          onSave: (tags) async {
            await _client.updateToken(_t.id, TokenUpdate(tags: tags));
            _changed();
          },
        ),
      ],
    );
  }
}

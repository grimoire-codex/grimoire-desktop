import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../audio/player_bar.dart';
import '../audio/player_controller.dart';
import '../audio/soundboard_controller.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'audio.dart';
import 'gallery.dart';
import 'media_page.dart';
import 'media_providers.dart';
import '../widgets/compact.dart';

final trackDetailProvider = FutureProvider.autoDispose.family<AudioDetailResponse, String>(
  (ref, id) => ref.watch(activeClientProvider)!.track(id),
);

/// One track: its artwork, play and queue buttons, details and tags. Its
/// buttons drive the player along the window's foot. Mirrors the web's
/// `AudioDetailView`.
class TrackView extends ConsumerWidget {
  const TrackView({super.key, required this.audioId});

  final String audioId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(trackDetailProvider(audioId));
    return AsyncBody(
      value: track,
      onRetry: () => ref.invalidate(trackDetailProvider(audioId)),
      data: (a) => _TrackPage(key: ValueKey(a.id), track: a),
    );
  }
}

class _TrackPage extends ConsumerStatefulWidget {
  const _TrackPage({super.key, required this.track});

  final AudioDetailResponse track;

  @override
  ConsumerState<_TrackPage> createState() => _TrackPageState();
}

class _TrackPageState extends ConsumerState<_TrackPage> {
  bool _coverBusy = false;

  AudioDetailResponse get _a => widget.track;
  GrimoireClient get _client => ref.read(activeClientProvider)!;
  QueueTrack get _queued => QueueTrack.ofDetail(_a);
  String get _title => _a.title.isNotEmpty ? _a.title : fileStemOf(_a.filename);

  void _changed() {
    ref.invalidate(trackDetailProvider(_a.id));
    ref.invalidate(galleryFolderTagsProvider);
    ref.invalidate(tagsInUseProvider('audio'));
  }

  Future<void> _cover(Future<void> Function() change) async {
    setState(() => _coverBusy = true);
    try {
      await change();
      artworkChanged(ref, _client, _a.id);
      _changed();
    } on GrimoireException catch (e) {
      if (mounted) mediaTell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _coverBusy = false);
    }
  }

  Future<void> _setCover() async {
    final image = await ref.read(imagePickerProvider)();
    if (image == null) return;
    await _cover(() => _client.uploadTrackCover(_a.id, image));
  }

  Widget _pane(bool curate) {
    if (_a.isArchive || _a.isMissing) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.music_off_outlined, size: 48, color: GrimoireColors.textMuted),
              const SizedBox(height: 12),
              Text(
                _a.isArchive
                    ? 'This is an archive file and cannot be played. Download it to open its '
                          'contents.'
                    : "This track's file is missing from the library.",
                key: const Key('track-message'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: GrimoireColors.textMuted),
              ),
            ],
          ),
        ),
      );
    }
    final playing = ref.watch(playerProvider.select((s) => s.isPlaying(_a.id)));
    final onBoard = ref.watch(soundboardProvider.select((b) => b.has(_a.id)));
    final player = ref.read(playerProvider.notifier);
    final details = [_a.artist, _a.album].where((s) => s.isNotEmpty).join(' · ');
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(pageInset(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: TrackArt(
                id: _a.id,
                hasArtwork: _a.hasArtwork,
                size: isCompact(context) ? 110 : 260,
              ),
            ),
            if (curate) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    key: const Key('track-cover'),
                    onPressed: _coverBusy ? null : _setCover,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text(_a.hasCover == true ? 'Change cover' : 'Set cover'),
                  ),
                  if (_a.hasCover == true)
                    TextButton(
                      key: const Key('track-cover-remove'),
                      onPressed: _coverBusy
                          ? null
                          : () => _cover(() => _client.removeTrackCover(_a.id)),
                      child: const Text('Remove cover'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Text(_title, style: Theme.of(context).textTheme.headlineSmall),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(details, style: const TextStyle(color: GrimoireColors.textMuted)),
              ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                IconButton.filled(
                  key: const Key('track-play'),
                  tooltip: playing ? 'Pause' : 'Play',
                  iconSize: 36,
                  onPressed: () => player.playOrPause(_queued),
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                ),
                OutlinedButton.icon(
                  key: const Key('track-play-next'),
                  onPressed: () => player.playNext(_queued),
                  icon: const Icon(Icons.queue_play_next, size: 18),
                  label: const Text('Play next'),
                ),
                OutlinedButton.icon(
                  key: const Key('track-board'),
                  onPressed: onBoard ? null : () => addToSoundboard(context, ref, _queued),
                  icon: const Icon(Icons.grid_view, size: 18),
                  label: Text(onBoard ? 'On the soundboard' : 'Add to soundboard'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final curate = canCurate(ref.watch(currentUserProvider).value);
    return MediaPage(
      kind: audioGallery,
      id: _a.id,
      title: _title,
      filename: _a.filename,
      folder: _a.folderPath,
      mainId: _a.variantMainId,
      versions: versionOptions(
        id: _a.id,
        filename: _a.filename,
        mainId: _a.variantMainId,
        mainKind: _a.variantMainKind,
        mainLabel: _a.variantMainLabel,
        mainFilename: _a.variantMainFilename,
        variants: _a.variants,
      ),
      pane: _pane(curate),
      details: [
        const DetailHeading('Track details'),
        ...locationDetails(
          context,
          folder: _a.folderPath,
          sourceSystemId: _a.sourceSystemId,
          fileSize: null,
        ),
        if (_a.title.isNotEmpty) DetailRow('Title', _a.title),
        if (_a.artist.isNotEmpty) DetailRow('Artist', _a.artist),
        if (_a.album.isNotEmpty) DetailRow('Album', _a.album),
        if (_a.duration > 0) DetailRow('Duration', formatDuration(_a.duration)),
        if (_a.fileSize != null) DetailRow('File size', formatFileSize(_a.fileSize)),
        if (_a.folderPath.isNotEmpty) ...[
          const SizedBox(height: 14),
          TagSection(
            title: 'Folder tags',
            name: 'folder',
            tags: _a.folderTags,
            canEdit: curate,
            onSave: (tags) async {
              await _client.setAudioFolderTags(_a.folderPath, tags);
              _changed();
            },
          ),
        ],
        const SizedBox(height: 14),
        TagSection(
          title: 'Track tags',
          name: 'track',
          tags: _a.tags,
          canEdit: curate,
          onSave: (tags) async {
            await _client.updateTrack(_a.id, AudioUpdate(tags: tags));
            _changed();
          },
        ),
      ],
    );
  }
}

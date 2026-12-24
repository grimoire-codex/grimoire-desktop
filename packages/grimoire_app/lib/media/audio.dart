import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../audio/audio_sets.dart';
import '../audio/player_bar.dart';
import '../audio/player_controller.dart';
import '../audio/soundboard_controller.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'gallery.dart';
import 'gallery_kind.dart';
import 'media_providers.dart';

GalleryItem _trackItem(GrimoireClient client, AudioOut a) => GalleryItem(
  id: a.id,
  name: trackLabel(
    filename: a.filename,
    title: a.title,
    trackNumber: a.trackNumber,
    isArchive: a.isArchive,
  ),
  details: trackDetails(
    artist: a.artist,
    album: a.album,
    fileSize: a.fileSize,
    duration: a.duration,
  ),
  thumbnail: a.hasArtwork ? trackArtwork(client, a.id) : null,
  isArchive: a.isArchive,
  isMissing: a.isMissing,
  versions: a.variantCount,
  tags: a.tags,
  data: a,
);

/// The library's audio, as a gallery shows it: in album order, as a list.
final audioGallery = GalleryKind(
  type: 'audio',
  title: 'Audio',
  one: 'track',
  many: 'tracks',
  route: '/audio',
  archiveType: 'audio_folder',
  icon: Icons.music_note_outlined,
  square: true,
  sorts: const {
    'track': 'Track',
    'title': 'Title',
    'name': 'Name',
    'duration': 'Duration',
    'size': 'Size',
  },
  defaultSort: 'track',
  defaultLayout: GalleryLayout.list,
  twoLineRows: true,
  emptyHint: 'No audio found. Add audio to /library/audio/ and rescan.',
  page: (client, filter, folder, limit, offset) async {
    final page = await client.audio(filter, folder: folder, limit: limit, offset: offset);
    return (total: page.total, items: [for (final a in page.audio) _trackItem(client, a)]);
  },
  groups: (client, filter) => client.audioGroups(filter),
  folderTags: (client) async => (
    tags: {for (final f in (await client.audioFolders()).folders) f.path: f.tags},
    frames: const <String>{},
  ),
  setFolderTags: (client, path, tags) => client.setAudioFolderTags(path, tags),
  itemActions: (item, {required card}) => TrackButtons(item: item, card: card),
  folderActions: (path, name, filter) => [PlayFolderButton(path: path, name: name, filter: filter)],
  headerActions: () => [const _SavedSetsButton()],
);

/// The Audio section: the gallery, opened at [folder].
class AudioView extends StatelessWidget {
  const AudioView({super.key, this.folder = ''});

  final String folder;

  @override
  Widget build(BuildContext context) =>
      MediaGallery(key: ValueKey('audio-$folder'), kind: audioGallery, folder: folder);
}

void _tell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Puts [track] on the soundboard, which opens to show it.
void addToSoundboard(BuildContext context, WidgetRef ref, QueueTrack track) =>
    ref.read(soundboardProvider.notifier).add([track]);

/// A track's play button, and in a row its other actions: play next, add to
/// the queue or the soundboard. Archives and missing files get none.
class TrackButtons extends ConsumerWidget {
  const TrackButtons({super.key, required this.item, required this.card});

  final GalleryItem item;
  final bool card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = item.data;
    if (a is! AudioOut || !isPlayable(a)) return const SizedBox.shrink();
    final track = QueueTrack.of(a);
    final current = ref.watch(playerProvider.select((s) => s.isCurrent(a.id)));
    final playing = ref.watch(playerProvider.select((s) => s.isPlaying(a.id)));
    final onBoard = ref.watch(soundboardProvider.select((b) => b.has(a.id)));
    final player = ref.read(playerProvider.notifier);
    final play = IconButton.filled(
      key: Key('track-play-${a.id}'),
      tooltip: playing ? 'Pause ${track.title}' : 'Play ${track.title}',
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      onPressed: () => player.playOrPause(track),
      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
    );
    if (card) return play;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (current)
          Tooltip(
            message: playing ? 'Now playing' : 'Current track, paused',
            child: Icon(
              playing ? Icons.graphic_eq : Icons.pause_circle_outline,
              key: Key('track-now-${a.id}'),
              size: 18,
              color: GrimoireColors.accent,
            ),
          ),
        const SizedBox(width: 6),
        play,
        PopupMenuButton<String>(
          key: Key('track-menu-${a.id}'),
          tooltip: 'More for ${track.title}',
          icon: const Icon(Icons.more_vert, size: 18),
          onSelected: (choice) => switch (choice) {
            'next' => player.playNext(track),
            'queue' => player.addToQueue([track]),
            _ => addToSoundboard(context, ref, track),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'next', child: Text('Play next')),
            const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
            PopupMenuItem(
              value: 'board',
              enabled: !onBoard,
              child: Text(onBoard ? 'On the soundboard' : 'Add to soundboard'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Plays a whole folder, in the gallery's order and under its filters.
class PlayFolderButton extends ConsumerStatefulWidget {
  const PlayFolderButton({super.key, required this.path, required this.name, required this.filter});

  final String path;
  final String name;
  final MediaFilter filter;

  @override
  ConsumerState<PlayFolderButton> createState() => _PlayFolderButtonState();
}

class _PlayFolderButtonState extends ConsumerState<PlayFolderButton> {
  bool _busy = false;

  Future<void> _play() async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final tracks = <QueueTrack>[];
      for (var offset = 0; ; offset += 500) {
        final page = await client.audio(
          widget.filter,
          folder: widget.path,
          limit: 500,
          offset: offset,
        );
        tracks.addAll([
          for (final a in page.audio)
            if (isPlayable(a)) QueueTrack.of(a),
        ]);
        if (page.audio.isEmpty || offset + page.audio.length >= page.total) break;
      }
      if (tracks.isEmpty) {
        if (mounted) _tell(context, 'Nothing in ${widget.name} can be played.');
        return;
      }
      await ref.read(playerProvider.notifier).playQueue(tracks);
    } on GrimoireException catch (e) {
      if (mounted) _tell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: Key('folder-play-${widget.path}'),
    tooltip: 'Play ${widget.name}',
    onPressed: _busy ? null : _play,
    icon: const Icon(Icons.play_circle_outline, size: 18),
  );
}

class _SavedSetsButton extends StatelessWidget {
  const _SavedSetsButton();

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('audio-sets'),
    onPressed: () => showDialog<void>(context: context, builder: (_) => const AudioSetsDialog()),
    icon: const Icon(Icons.library_music_outlined, size: 18),
    label: const Text('Saved sets'),
  );
}

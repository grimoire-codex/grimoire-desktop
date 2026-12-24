import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/grimoire_image.dart';
import 'audio_sets.dart';
import 'player_controller.dart';
import 'soundboard_controller.dart';
import '../widgets/compact.dart';

/// Bumped when a track's cover changes, so its picture is fetched again.
class ArtworkVersions extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  void bump(String id) => state = {...state, id: (state[id] ?? 0) + 1};
}

final artworkVersionsProvider = NotifierProvider<ArtworkVersions, Map<String, int>>(
  ArtworkVersions.new,
);

/// A track's artwork: its cover, its folder's art or what is embedded in it.
GrimoireImage trackArtwork(GrimoireClient client, String id) =>
    GrimoireImage('audio/$id/artwork', () => client.audioArtwork(id));

/// After track [id]'s cover changed: its artwork is fetched again everywhere.
void artworkChanged(WidgetRef ref, GrimoireClient client, String id) {
  PaintingBinding.instance.imageCache.evict(trackArtwork(client, id));
  ref.read(artworkVersionsProvider.notifier).bump(id);
}

/// A track's artwork in a [size] square, or a note when it has none.
class TrackArt extends ConsumerWidget {
  const TrackArt({super.key, required this.id, required this.hasArtwork, this.size = 48});

  final String id;
  final bool hasArtwork;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final version = ref.watch(artworkVersionsProvider.select((v) => v[id] ?? 0));
    final none = Container(
      width: size,
      height: size,
      color: GrimoireColors.input,
      child: Icon(Icons.music_note, size: size / 2, color: GrimoireColors.textMuted),
    );
    if (!hasArtwork || client == null) return none;
    return SizedBox.square(
      dimension: size,
      child: Image(
        // Rebuilt with [version], once the old picture has left the cache.
        key: ValueKey(version),
        image: trackArtwork(client, id),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => none,
      ),
    );
  }
}

String _clock(Duration d) => formatDuration(d.inMilliseconds / 1000);

/// The player along the window's foot, while anything is queued: the track,
/// its controls and progress, and the chapters and queue. Mirrors the web's
/// `GlobalAudioPlayer`.
class PlayerBar extends ConsumerWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(playerProvider);
    final track = s.current;
    if (track == null) return const SizedBox.shrink();
    final player = ref.read(playerProvider.notifier);
    final chapter = chapterAt(s.chapters, s.position.inMilliseconds / 1000);
    final subtitle =
        s.error ??
        (chapter >= 0
            ? chapterName(s.chapters[chapter], chapter)
            : track.artist.isNotEmpty
            ? track.artist
            : 'Now playing');
    final total = s.duration ?? Duration.zero;
    final at = s.position > total && total > Duration.zero ? total : s.position;
    if (isCompact(context)) {
      return _PhonePlayer(state: s, track: track, subtitle: subtitle, at: at, total: total);
    }
    return Material(
      key: const Key('player-bar'),
      color: GrimoireColors.sidebar,
      child: Container(
        height: 72,
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: GrimoireColors.border)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TrackArt(id: track.id, hasArtwork: track.hasArtwork),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 220,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title.isEmpty ? 'Untitled track' : track.title,
                    key: const Key('player-title'),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      subtitle,
                      key: const Key('player-subtitle'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: s.error != null ? GrimoireColors.danger : GrimoireColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('player-prev'),
              tooltip: 'Previous',
              onPressed: player.previous,
              icon: const Icon(Icons.skip_previous),
            ),
            IconButton.filled(
              key: const Key('player-toggle'),
              tooltip: s.playing ? 'Pause' : 'Play',
              onPressed: player.toggle,
              icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
              key: const Key('player-next'),
              tooltip: 'Next',
              onPressed: s.queue.hasNext ? player.next : null,
              icon: const Icon(Icons.skip_next),
            ),
            IconButton(
              key: const Key('player-repeat'),
              tooltip: 'Repeat current track: ${s.repeatOne ? 'on' : 'off'}',
              isSelected: s.repeatOne,
              onPressed: player.toggleRepeat,
              icon: const Icon(Icons.repeat_one),
              selectedIcon: const Icon(Icons.repeat_one, color: GrimoireColors.accent),
            ),
            const SizedBox(width: 8),
            Text(_clock(at), style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
            Expanded(
              child: Slider(
                key: const Key('player-seek'),
                value: total.inMilliseconds == 0 ? 0 : at.inMilliseconds / total.inMilliseconds,
                semanticFormatterCallback: (_) => '${_clock(at)} of ${_clock(total)}',
                onChanged: total.inMilliseconds == 0
                    ? null
                    : (v) =>
                          player.seek(Duration(milliseconds: (v * total.inMilliseconds).round())),
              ),
            ),
            Text(
              _clock(total),
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            const SizedBox(width: 8),
            if (s.chapters.length >= 2)
              IconButton(
                key: const Key('player-chapters'),
                tooltip: 'Show chapters',
                isSelected: s.showChapters,
                onPressed: () => player.showChapters(!s.showChapters),
                icon: const Icon(Icons.bookmarks_outlined),
              ),
            IconButton(
              key: const Key('player-queue'),
              tooltip: 'Show queue',
              isSelected: s.showQueue,
              onPressed: () => player.showQueue(!s.showQueue),
              icon: const Icon(Icons.queue_music),
            ),
            const _SoundboardButton(),
            IconButton(
              key: const Key('player-close'),
              tooltip: 'Close player',
              onPressed: player.close,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// The player on a phone: the track and play in one row, and the rest of the
/// controls under it once the track is tapped.
class _PhonePlayer extends ConsumerStatefulWidget {
  const _PhonePlayer({
    required this.state,
    required this.track,
    required this.subtitle,
    required this.at,
    required this.total,
  });

  final PlayerState state;
  final QueueTrack track;
  final String subtitle;
  final Duration at;
  final Duration total;

  @override
  ConsumerState<_PhonePlayer> createState() => _PhonePlayerState();
}

class _PhonePlayerState extends ConsumerState<_PhonePlayer> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final player = ref.read(playerProvider.notifier);
    final total = widget.total.inMilliseconds;
    final done = total == 0 ? 0.0 : widget.at.inMilliseconds / total;
    const small = TextStyle(fontSize: 12, color: GrimoireColors.textMuted);
    return Material(
      key: const Key('player-bar'),
      color: GrimoireColors.panel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_open) LinearProgressIndicator(value: done, minHeight: 2),
          InkWell(
            key: const Key('player-expand'),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TrackArt(id: widget.track.id, hasArtwork: widget.track.hasArtwork),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.track.title.isEmpty ? 'Untitled track' : widget.track.title,
                          key: const Key('player-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          widget.subtitle,
                          key: const Key('player-subtitle'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: s.error == null
                              ? small
                              : small.copyWith(color: GrimoireColors.danger),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('player-toggle'),
                    tooltip: s.playing ? 'Pause' : 'Play',
                    onPressed: player.toggle,
                    icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    key: const Key('player-close'),
                    tooltip: 'Close player',
                    onPressed: player.close,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(_clock(widget.at), style: small),
                  Expanded(
                    child: Slider(
                      key: const Key('player-seek'),
                      value: done,
                      semanticFormatterCallback: (_) =>
                          '${_clock(widget.at)} of ${_clock(widget.total)}',
                      onChanged: total == 0
                          ? null
                          : (v) => player.seek(Duration(milliseconds: (v * total).round())),
                    ),
                  ),
                  Text(_clock(widget.total), style: small),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  key: const Key('player-prev'),
                  tooltip: 'Previous',
                  onPressed: player.previous,
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton(
                  key: const Key('player-next'),
                  tooltip: 'Next',
                  onPressed: s.queue.hasNext ? player.next : null,
                  icon: const Icon(Icons.skip_next),
                ),
                IconButton(
                  key: const Key('player-repeat'),
                  tooltip: 'Repeat current track: ${s.repeatOne ? 'on' : 'off'}',
                  isSelected: s.repeatOne,
                  onPressed: player.toggleRepeat,
                  icon: const Icon(Icons.repeat_one),
                  selectedIcon: const Icon(Icons.repeat_one, color: GrimoireColors.accent),
                ),
                if (s.chapters.length >= 2)
                  IconButton(
                    key: const Key('player-chapters'),
                    tooltip: 'Show chapters',
                    isSelected: s.showChapters,
                    onPressed: () => player.showChapters(!s.showChapters),
                    icon: const Icon(Icons.bookmarks_outlined),
                  ),
                IconButton(
                  key: const Key('player-queue'),
                  tooltip: 'Show queue',
                  isSelected: s.showQueue,
                  onPressed: () => player.showQueue(!s.showQueue),
                  icon: const Icon(Icons.queue_music),
                ),
                const _SoundboardButton(),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SoundboardButton extends ConsumerWidget {
  const _SoundboardButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(soundboardProvider.select((b) => b.open));
    return IconButton(
      key: const Key('player-soundboard'),
      tooltip: open ? 'Close soundboard' : 'Open soundboard',
      isSelected: open,
      onPressed: () => ref.read(soundboardProvider.notifier).setOpen(!open),
      icon: const Icon(Icons.grid_view),
    );
  }
}

/// A panel above the player: the queue, or the chapters.
class _Panel extends StatelessWidget {
  const _Panel({
    super.key,
    required this.title,
    required this.child,
    this.footer,
    required this.onClose,
  });

  final String title;
  final Widget child;
  final Widget? footer;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    elevation: 8,
    color: GrimoireColors.panel,
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: math.min(380, MediaQuery.sizeOf(context).width - 32),
      height: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
                IconButton(tooltip: 'Close', onPressed: onClose, icon: const Icon(Icons.close)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: child),
          if (footer != null) ...[const Divider(height: 1), footer!],
        ],
      ),
    ),
  );
}

/// The queue: jump to a track, take one out, drag or Alt-arrow to reorder,
/// save it as a playlist.
class QueuePanel extends ConsumerWidget {
  const QueuePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(playerProvider);
    final player = ref.read(playerProvider.notifier);
    final tracks = s.queue.tracks;
    return _Panel(
      key: const Key('queue-panel'),
      title: 'Queue (${tracks.length})',
      onClose: () => player.showQueue(false),
      footer: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              key: const Key('queue-save'),
              onPressed: tracks.isEmpty
                  ? null
                  : () => saveAudioSet(context, ref, kind: 'playlist', tracks: tracks),
              icon: const Icon(Icons.playlist_add_check, size: 18),
              label: const Text('Save playlist'),
            ),
          ],
        ),
      ),
      child: tracks.isEmpty
          ? const Center(
              child: Text('Queue is empty', style: TextStyle(color: GrimoireColors.textMuted)),
            )
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: tracks.length,
              onReorderItem: player.move,
              itemBuilder: (context, i) {
                final t = tracks[i];
                final current = i == s.queue.index;
                // A track can be queued twice; its keys tell the copies apart.
                final copy = tracks.take(i).where((x) => x.id == t.id).length;
                return CallbackShortcuts(
                  key: ValueKey('queue-${t.id}#$copy'),
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () {
                      if (i > 0) player.move(i, i - 1);
                    },
                    const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () {
                      if (i < tracks.length - 1) player.move(i, i + 1);
                    },
                  },
                  // A clicked row takes the keyboard, so Alt and an arrow move it.
                  child: Focus(
                    child: Builder(
                      builder: (rowContext) => ListTile(
                        key: Key('queue-row-$i'),
                        dense: true,
                        selected: current,
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Tooltip(
                            message: 'Drag to reorder, or Alt and an arrow key',
                            child: Icon(Icons.drag_indicator, size: 18),
                          ),
                        ),
                        title: Text(
                          t.title.isEmpty ? 'Untitled track' : t.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: t.artist.isEmpty ? null : Text(t.artist),
                        onTap: () {
                          Focus.of(rowContext).requestFocus();
                          player.jumpTo(i);
                        },
                        trailing: IconButton(
                          key: Key('queue-remove-$i'),
                          tooltip: 'Remove from queue',
                          onPressed: () => player.removeAt(i),
                          icon: const Icon(Icons.close, size: 16),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// The track's chapters; a click plays from one.
class ChaptersPanel extends ConsumerWidget {
  const ChaptersPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(playerProvider);
    final player = ref.read(playerProvider.notifier);
    final at = chapterAt(s.chapters, s.position.inMilliseconds / 1000);
    return _Panel(
      key: const Key('chapters-panel'),
      title: 'Chapters (${s.chapters.length})',
      onClose: () => player.showChapters(false),
      child: ListView.builder(
        itemCount: s.chapters.length,
        itemBuilder: (_, i) {
          final c = s.chapters[i];
          return ListTile(
            key: Key('chapter-$i'),
            dense: true,
            selected: i == at,
            title: Text(chapterName(c, i)),
            trailing: Text(formatDuration(c.start)),
            onTap: () => player.playChapter(c),
          );
        },
      ),
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/app_host.dart';
import '../app/theme.dart';
import '../audio/player_controller.dart';
import '../library/library_prefs.dart';
import '../sources/client_providers.dart';
import '../widgets/compact.dart';
import 'offline_items.dart';

/// The preference that reads copies even while the server can be reached.
const readSavedPref = 'read-saved-copies';

/// Opens a copy: a PDF book in the reader, a track in the player, the rest in
/// the copy's own page.
void openOffline(BuildContext context, WidgetRef ref, OfflineItem item) {
  final id = Uri.encodeComponent(item.id);
  if (item.type == 'book' && item.isPdf) {
    unawaited(context.push('/read/$id'));
  } else if (item.type == 'audio') {
    final track = QueueTrack.ofDetail(AudioDetailResponse.fromJson(item.detail));
    unawaited(ref.read(playerProvider.notifier).playOrPause(track));
  } else {
    unawaited(context.push('/downloads/${item.type}/$id'));
  }
}

/// Everything of the open library kept on this device.
class DownloadsView extends ConsumerWidget {
  const DownloadsView({super.key});

  Future<void> _removeAll(BuildContext context, WidgetRef ref, int count) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(count == 1 ? 'Remove this download?' : 'Remove all $count downloads?'),
        content: const Text('Everything stays on the server, and can be downloaded again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('downloads-clear-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    final source = ref.read(activeSourceIdProvider);
    if (sure == true && source != null) {
      await ref.read(offlineItemsProvider.notifier).removeAll(source);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(openOfflineItemsProvider);
    final device = ref.watch(appHostProvider).device;
    final size = items.fold(0, (n, i) => n + (i.isReady ? i.size : 0));
    final inset = pageInset(context);
    const muted = TextStyle(color: GrimoireColors.textMuted);
    const kinds = {'book': 'Books', 'map': 'Maps', 'token': 'Tokens', 'audio': 'Audio'};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Downloads',
          beside: size == 0
              ? null
              : Text(formatFileSize(size), key: const Key('downloads-size'), style: muted),
          actions: [
            if (items.isNotEmpty)
              OutlinedButton(
                key: const Key('downloads-clear'),
                onPressed: () => _removeAll(context, ref, items.length),
                child: const Text('Remove all'),
              ),
          ],
        ),
        Expanded(
          child: ListView(
            key: const Key('downloads'),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: Text(
                  items.isEmpty
                      ? 'Nothing yet. Choose "Keep offline" on a book, map, token or track to have '
                            "it on this $device when the server can't be reached."
                      : "These open on this $device even when the server can't be reached.",
                  style: muted,
                ),
              ),
              if (items.isNotEmpty)
                SwitchListTile(
                  key: const Key('read-saved'),
                  contentPadding: EdgeInsets.symmetric(horizontal: inset),
                  title: const Text('Read downloads from here even when online'),
                  subtitle: Text(
                    'Pages are drawn on this $device instead of by the server.',
                    style: muted,
                  ),
                  value: ref.watch(libraryPrefsProvider)[readSavedPref] == true,
                  onChanged: (v) => ref.read(libraryPrefsProvider.notifier).set(readSavedPref, v),
                ),
              for (final MapEntry(key: type, value: label) in kinds.entries)
                if (items.any((i) => i.type == type)) ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(inset, 16, inset, 4),
                    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
                  ),
                  for (final i in items)
                    if (i.type == type) _Row(item: i, inset: inset),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.item, required this.inset});

  final OfflineItem item;
  final double inset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.read(offlineItemsProvider.notifier);
    final playing =
        item.type == 'audio' && ref.watch(playerProvider.select((s) => s.isPlaying(item.id)));
    final placeholder = Icon(switch (item.type) {
      'book' => Icons.menu_book_outlined,
      'map' => Icons.map_outlined,
      'token' => Icons.person_pin_circle_outlined,
      _ => playing ? Icons.pause : Icons.music_note_outlined,
    }, color: GrimoireColors.textMuted);
    void again() =>
        items.keep(sourceId: item.sourceId, type: item.type, id: item.id, title: item.title);
    return ListTile(
      key: Key('download-${item.type}-${item.id}'),
      contentPadding: EdgeInsets.only(left: inset, right: inset - 8),
      leading: SizedBox(
        width: 40,
        height: 52,
        child: item.isReady && !playing
            ? Image.file(
                items.cover(item),
                fit: BoxFit.contain,
                cacheWidth: 160,
                errorBuilder: (_, _, _) => placeholder,
              )
            : placeholder,
      ),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: switch (item.status) {
        OfflineStatus.ready => Text(
          item.error == null
              ? formatFileSize(item.size)
              : "${formatFileSize(item.size)} · Couldn't be updated: ${item.error}",
        ),
        OfflineStatus.failed => Text(
          item.error ?? "It didn't download.",
          style: const TextStyle(color: GrimoireColors.danger),
        ),
        OfflineStatus.waiting => const Text('Waiting…'),
        OfflineStatus.downloading => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(value: item.received == 0 ? null : item.progress),
        ),
      },
      trailing: item.isBusy
          ? IconButton(
              tooltip: 'Stop',
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => items.remove(item.key),
            )
          : PopupMenuButton<VoidCallback>(
              key: Key('download-menu-${item.id}'),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: again,
                  child: Text(item.isReady ? 'Download again' : 'Try again'),
                ),
                PopupMenuItem(
                  value: () => items.remove(item.key),
                  child: Text('Remove from this ${ref.read(appHostProvider).device}'),
                ),
              ],
            ),
      onTap: item.isReady
          ? () => openOffline(context, ref, item)
          : item.status == OfflineStatus.failed
          ? again
          : null,
    );
  }
}

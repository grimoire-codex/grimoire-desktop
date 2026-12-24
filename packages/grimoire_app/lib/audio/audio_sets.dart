import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'player_controller.dart';
import 'soundboard_controller.dart';

/// The user's saved playlists and soundboards.
final audioSetsProvider = FutureProvider.autoDispose<List<AudioSetSummary>>(
  (ref) => ref.watch(activeClientProvider)!.audioSets(),
);

void _tell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Saves the queue's [tracks] (a `playlist`) or the soundboard's [pads] and
/// [layout] (a `soundboard`) under a name the user gives.
Future<void> saveAudioSet(
  BuildContext context,
  WidgetRef ref, {
  required String kind,
  List<QueueTrack> tracks = const [],
  List<Pad> pads = const [],
  BoardLayout? layout,
}) async {
  final saved = await showDialog<String>(
    context: context,
    builder: (_) => _SaveSetDialog(kind: kind, tracks: tracks, pads: pads, layout: layout),
  );
  if (saved != null && context.mounted) _tell(context, 'Saved "$saved".');
}

class _SaveSetDialog extends ConsumerStatefulWidget {
  const _SaveSetDialog({
    required this.kind,
    required this.tracks,
    required this.pads,
    required this.layout,
  });

  final String kind;
  final List<QueueTrack> tracks;
  final List<Pad> pads;
  final BoardLayout? layout;

  @override
  ConsumerState<_SaveSetDialog> createState() => _SaveSetDialogState();
}

class _SaveSetDialogState extends ConsumerState<_SaveSetDialog> {
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  bool get _playlist => widget.kind == 'playlist';

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(activeClientProvider)!
          .saveAudioSet(
            AudioSetCreate(
              kind: widget.kind,
              name: name,
              entries: _playlist
                  ? [for (final t in widget.tracks) SetEntryIn(audioId: t.id)]
                  : [for (final p in widget.pads) SetEntryIn(audioId: p.id, loop: p.loop)],
              layout: widget.layout == null
                  ? null
                  : LayoutIn(cols: widget.layout!.cols, rows: widget.layout!.rows),
            ),
          );
      ref.invalidate(audioSetsProvider);
      if (mounted) Navigator.pop(context, name);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sets = ref.watch(audioSetsProvider).value ?? const <AudioSetSummary>[];
    final name = _name.text.trim().toLowerCase();
    final clash = sets.any((s) => s.kind == widget.kind && s.name.toLowerCase() == name);
    final count = _playlist ? widget.tracks.length : widget.pads.length;
    return AlertDialog(
      key: const Key('save-set-dialog'),
      title: Text(_playlist ? 'Save playlist' : 'Save soundboard'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _playlist
                  ? 'Save the ${count == 1 ? '1 track' : '$count tracks'} in the queue as a '
                        'named playlist.'
                  : 'Save the ${count == 1 ? '1 pad' : '$count pads'} on the board, and its '
                        'grid, as a named soundboard.',
              style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('save-set-name'),
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Tavern, Boss Fight, Forest Travel…',
              ),
              onSubmitted: (_) => _save(),
            ),
            if (clash)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Saving replaces the set already named "${_name.text.trim()}".',
                  key: const Key('save-set-clash'),
                  style: const TextStyle(fontSize: 12, color: Color(0xFFC8860A)),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('save-set-confirm'),
          onPressed: _saving || name.isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// The user's saved playlists and soundboards: load one, add a playlist to
/// the queue, rename or delete. Mirrors the web's `AudioSetsModal`.
class AudioSetsDialog extends ConsumerStatefulWidget {
  const AudioSetsDialog({super.key});

  @override
  ConsumerState<AudioSetsDialog> createState() => _AudioSetsDialogState();
}

class _AudioSetsDialogState extends ConsumerState<AudioSetsDialog> {
  String? _busy;
  String? _error;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _run(String id, Future<void> Function() action) async {
    setState(() {
      _busy = id;
      _error = null;
    });
    try {
      await action();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Loads [s]: a playlist into the queue (or after it, with [append]), a
  /// soundboard onto the board, asking before anything is replaced.
  Future<void> _load(AudioSetSummary s, {bool append = false}) => _run(s.id, () async {
    final playlist = s.kind == 'playlist';
    if (!append) {
      final busy = playlist
          ? !ref.read(playerProvider).queue.isEmpty
          : ref.read(soundboardProvider).pads.isNotEmpty;
      if (busy &&
          !await _confirm(
            playlist ? 'This replaces the current queue.' : 'This replaces the current board.',
          )) {
        return;
      }
    }
    final set = await _client.audioSet(s.id);
    if (playlist) {
      final tracks = tracksOfSet(set);
      if (append) {
        await ref.read(playerProvider.notifier).addToQueue(tracks);
      } else {
        await ref.read(playerProvider.notifier).playQueue(tracks);
      }
    } else {
      await ref.read(soundboardProvider.notifier).load(set);
    }
    if (!mounted) return;
    final missing = missingNotice(set);
    // The dialog goes; the message shows on the window behind it.
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    if (missing != null) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(missing)));
    }
  });

  Future<void> _rename(AudioSetSummary s) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: s.name),
    );
    if (name == null || name.trim().isEmpty || name.trim() == s.name) return;
    await _run(s.id, () async {
      await _client.updateAudioSet(s.id, AudioSetUpdate(name: name.trim()));
      ref.invalidate(audioSetsProvider);
    });
  }

  Future<void> _delete(AudioSetSummary s) => _run(s.id, () async {
    await _client.deleteAudioSet(s.id);
    ref.invalidate(audioSetsProvider);
  });

  Widget _row(AudioSetSummary s) {
    final playlist = s.kind == 'playlist';
    final busy = _busy != null;
    return ListTile(
      key: Key('set-${s.id}'),
      leading: Icon(playlist ? Icons.queue_music : Icons.grid_view),
      title: Text(s.name),
      subtitle: Text(
        playlist
            ? (s.count == 1 ? '1 track' : '${s.count} tracks')
            : (s.count == 1 ? '1 pad' : '${s.count} pads'),
      ),
      trailing: Wrap(
        children: [
          TextButton(
            key: Key('set-load-${s.id}'),
            onPressed: busy ? null : () => _load(s),
            child: Text('Load', semanticsLabel: 'Load ${s.name}'),
          ),
          if (playlist)
            IconButton(
              key: Key('set-append-${s.id}'),
              tooltip: 'Add ${s.name} to the queue',
              onPressed: busy ? null : () => _load(s, append: true),
              icon: const Icon(Icons.playlist_add, size: 18),
            ),
          IconButton(
            key: Key('set-rename-${s.id}'),
            tooltip: 'Rename ${s.name}',
            onPressed: busy ? null : () => _rename(s),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            key: Key('set-delete-${s.id}'),
            tooltip: 'Delete ${s.name}',
            onPressed: busy ? null : () => _delete(s),
            icon: const Icon(Icons.delete_outline, size: 18, color: GrimoireColors.danger),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sets = ref.watch(audioSetsProvider);
    return AlertDialog(
      key: const Key('sets-dialog'),
      title: const Text('Saved sets'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
            Expanded(
              child: AsyncBody(
                value: sets,
                onRetry: () => ref.invalidate(audioSetsProvider),
                data: (all) {
                  if (all.isEmpty) {
                    return const Center(
                      child: Text(
                        'No saved sets yet. Save the queue as a playlist, or the soundboard, '
                        'to keep it here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    );
                  }
                  final playlists = [
                    for (final s in all)
                      if (s.kind == 'playlist') s,
                  ];
                  final boards = [
                    for (final s in all)
                      if (s.kind != 'playlist') s,
                  ];
                  return ListView(
                    children: [
                      if (playlists.isNotEmpty) ...[
                        const _Heading('Playlists'),
                        for (final s in playlists) _row(s),
                      ],
                      if (boards.isNotEmpty) ...[
                        const _Heading('Soundboards'),
                        for (final s in boards) _row(s),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('sets-close'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w600, color: GrimoireColors.textDim),
      ),
    ),
  );
}

/// Asks for a set's new name; pops with it.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Rename ${widget.name}'),
    content: TextField(
      key: const Key('rename-set-name'),
      controller: _controller,
      autofocus: true,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('rename-set-confirm'),
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Rename'),
      ),
    ],
  );
}

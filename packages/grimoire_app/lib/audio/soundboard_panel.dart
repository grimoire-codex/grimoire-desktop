import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import 'audio_sets.dart';
import 'soundboard_controller.dart';

/// The soundboard: a grid of pads, each a sound played over the playlist and
/// the other pads. A looping pad plays until tapped again. Arranging it sets
/// the grid, reorders and removes pads. Mirrors the web's `SoundboardPanel`.
class SoundboardPanel extends ConsumerWidget {
  const SoundboardPanel({super.key});

  static const _padHeight = 64.0;

  Future<void> _tap(BuildContext context, WidgetRef ref, Pad pad) async {
    try {
      await ref.read(soundboardProvider.notifier).tap(pad);
    } on Object catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e is GrimoireException ? describeError(e) : "Couldn't play ${pad.title}.",
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(soundboardProvider);
    final board = ref.read(soundboardProvider.notifier);
    final rowsShown = b.layout.rows;
    return Material(
      key: const Key('soundboard'),
      elevation: 8,
      color: GrimoireColors.panel,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: math.min(
          math.max(380, 120.0 * b.layout.cols + 24),
          MediaQuery.sizeOf(context).width - 32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 2),
              child: Row(
                children: [
                  // The title is where the board is dragged from.
                  Expanded(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.move,
                      child: GestureDetector(
                        key: const Key('board-drag'),
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) => board.moveBy(d.delta),
                        child: Semantics(
                          header: true,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Soundboard',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('board-save'),
                    tooltip: 'Save soundboard',
                    onPressed: b.pads.isEmpty
                        ? null
                        : () => saveAudioSet(
                            context,
                            ref,
                            kind: 'soundboard',
                            pads: b.pads,
                            layout: b.layout,
                          ),
                    icon: const Icon(Icons.save_outlined, size: 18),
                  ),
                  IconButton(
                    key: const Key('board-stop'),
                    tooltip: 'Stop all sounds',
                    onPressed: b.playing.isEmpty ? null : board.stopAll,
                    icon: const Icon(Icons.stop, size: 18),
                  ),
                  IconButton(
                    key: const Key('board-configure'),
                    tooltip: b.editing ? 'Done configuring' : 'Configure board',
                    isSelected: b.editing,
                    onPressed: () => board.setEditing(!b.editing),
                    icon: const Icon(Icons.tune, size: 18),
                  ),
                  IconButton(
                    key: const Key('board-close'),
                    tooltip: 'Close soundboard',
                    onPressed: () => board.setOpen(false),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
            if (b.editing) _settings(b, board),
            const Divider(height: 1),
            if (b.pads.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No sounds yet. Add audio to the soundboard to build your board.',
                  key: Key('board-empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
              )
            else
              // As many rows as the grid says, then it scrolls; no taller than
              // the window allows.
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: rowsShown * (_padHeight + 8) + 16),
                  child: GridView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(8),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: b.layout.cols,
                      mainAxisExtent: _padHeight,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: b.pads.length,
                    itemBuilder: (context, i) => _pad(context, ref, b, board, b.pads[i], i),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _settings(BoardState b, SoundboardController board) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Set the grid size, move pads with their arrows, or use the × to remove one.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Columns'),
            const SizedBox(width: 6),
            DropdownButton<int>(
              key: const Key('board-cols'),
              value: b.layout.cols,
              items: [
                for (var i = 1; i <= BoardLayout.maxCols; i++)
                  DropdownMenuItem(value: i, child: Text('$i')),
              ],
              onChanged: (v) => board.setLayout(BoardLayout(cols: v!, rows: b.layout.rows)),
            ),
            const SizedBox(width: 16),
            const Text('Rows'),
            const SizedBox(width: 6),
            DropdownButton<int>(
              key: const Key('board-rows'),
              value: b.layout.rows,
              items: [
                for (var i = 1; i <= BoardLayout.maxRows; i++)
                  DropdownMenuItem(value: i, child: Text('$i')),
              ],
              onChanged: (v) => board.setLayout(BoardLayout(cols: b.layout.cols, rows: v!)),
            ),
            TextButton(
              key: const Key('board-clear'),
              onPressed: b.pads.isEmpty ? null : board.clear,
              child: const Text('Clear board', style: TextStyle(color: GrimoireColors.danger)),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _pad(
    BuildContext context,
    WidgetRef ref,
    BoardState b,
    SoundboardController board,
    Pad pad,
    int i,
  ) {
    final playing = b.playing.contains(pad.id);
    final name = pad.title.isEmpty ? 'Untitled' : pad.title;
    return Material(
      key: Key('pad-${pad.id}'),
      color: playing ? GrimoireColors.accent.withValues(alpha: 0.25) : GrimoireColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: playing ? GrimoireColors.accent : GrimoireColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: b.editing ? null : () => _tap(context, ref, pad),
        child: Semantics(
          button: true,
          label: '$name${pad.loop ? ', loops' : ''}${playing ? ', playing' : ''}',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: b.editing
                      ? [
                          _PadButton(
                            key: Key('pad-left-${pad.id}'),
                            tooltip: 'Move $name earlier',
                            icon: Icons.chevron_left,
                            onPressed: i == 0 ? null : () => board.move(i, i - 1),
                          ),
                          _PadButton(
                            key: Key('pad-right-${pad.id}'),
                            tooltip: 'Move $name later',
                            icon: Icons.chevron_right,
                            onPressed: i == b.pads.length - 1 ? null : () => board.move(i, i + 1),
                          ),
                          _PadButton(
                            key: Key('pad-remove-${pad.id}'),
                            tooltip: 'Remove $name from the soundboard',
                            icon: Icons.close,
                            onPressed: () => board.remove(pad.id),
                          ),
                        ]
                      : [
                          _PadButton(
                            key: Key('pad-loop-${pad.id}'),
                            tooltip: 'Loop $name: ${pad.loop ? 'on' : 'off'}',
                            icon: Icons.repeat,
                            selected: pad.loop,
                            onPressed: () => board.setLoop(pad.id, !pad.loop),
                          ),
                        ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small button along a pad's foot.
class _PadButton extends StatelessWidget {
  const _PadButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    isSelected: selected,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size.square(24),
      fixedSize: const Size.square(24),
      padding: EdgeInsets.zero,
    ),
    iconSize: 16,
    onPressed: onPressed,
    icon: Icon(icon),
    selectedIcon: Icon(icon, color: GrimoireColors.accent),
  );
}

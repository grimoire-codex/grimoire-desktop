import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

/// One folder's subfolders as the tree holds them.
typedef _Listing = ({List<BrowseEntry> folders, bool truncated, String? error});

/// A tree of the library's folders that opens one folder at a time, for
/// picking one. Folders [pickable] refuses are still shown, and open when
/// tapped, so a collection's own folder leads to the ones inside it.
/// Mirrors the web's FolderTree.
class FolderTree extends ConsumerStatefulWidget {
  const FolderTree({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.pickable,
    required this.blockedLabel,
    this.open = const {'', 'books'},
    this.height = 300,
  });

  final String? selected;
  final ValueChanged<String> onSelect;
  final bool Function(String path) pickable;

  /// Said over a folder that can't be picked.
  final String blockedLabel;

  /// The folders open at the start.
  final Set<String> open;
  final double height;

  @override
  ConsumerState<FolderTree> createState() => _FolderTreeState();
}

class _FolderTreeState extends ConsumerState<FolderTree> {
  final _listings = <String, _Listing?>{};
  late final _open = {...widget.open};

  @override
  void initState() {
    super.initState();
    for (final p in _open) {
      _load(p);
    }
  }

  Future<void> _load(String path) async {
    if (_listings.containsKey(path)) return;
    _listings[path] = null;
    _Listing listing;
    try {
      final page = await ref.read(activeClientProvider)!.browseFolder(path);
      listing = (
        folders: [
          for (final e in page.entries)
            if (e.isDir) e,
        ],
        truncated: page.truncated,
        error: null,
      );
    } on GrimoireException catch (e) {
      // A collection the library doesn't have (no armory/) just has nothing.
      listing = (
        folders: const [],
        truncated: false,
        error: e.isNotFound ? null : describeError(e),
      );
    }
    if (mounted) setState(() => _listings[path] = listing);
  }

  void _toggle(String path) => setState(() {
    if (!_open.remove(path)) {
      _open.add(path);
      _load(path);
    }
  });

  List<Widget> _rows(String path, int depth) {
    final listing = _listings[path];
    final indent = EdgeInsets.only(left: 12.0 + depth * 18);
    if (listing == null) {
      return [
        Padding(
          padding: indent.add(const EdgeInsets.symmetric(vertical: 6)),
          child: const Text('Loading…', style: TextStyle(color: GrimoireColors.textMuted)),
        ),
      ];
    }
    return [
      if (listing.error != null)
        Padding(
          padding: indent.add(const EdgeInsets.symmetric(vertical: 6)),
          child: Text(listing.error!, style: const TextStyle(color: GrimoireColors.danger)),
        ),
      for (final f in listing.folders) ...[
        _folder(f, depth),
        if (_open.contains(f.path)) ..._rows(f.path, depth + 1),
      ],
      if (listing.truncated)
        Padding(
          padding: indent.add(const EdgeInsets.symmetric(vertical: 6)),
          child: const Text(
            'Not every folder here is listed. Type the path below for one that isn\'t.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ),
    ];
  }

  Widget _folder(BrowseEntry f, int depth) {
    final pickable = widget.pickable(f.path);
    final row = InkWell(
      key: Key('folder-${f.path}'),
      onTap: pickable ? () => widget.onSelect(f.path) : () => _toggle(f.path),
      child: Container(
        color: widget.selected == f.path ? GrimoireColors.cardHover : null,
        padding: EdgeInsets.fromLTRB(4.0 + depth * 18, 4, 8, 4),
        child: Row(
          children: [
            IconButton(
              key: Key('expand-${f.path}'),
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              tooltip: _open.contains(f.path) ? 'Close ${f.name}' : 'Open ${f.name}',
              onPressed: () => _toggle(f.path),
              icon: Icon(_open.contains(f.path) ? Icons.expand_more : Icons.chevron_right),
            ),
            Icon(
              Icons.folder_outlined,
              size: 18,
              color: pickable ? GrimoireColors.accent : GrimoireColors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                f.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: pickable ? GrimoireColors.text : GrimoireColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
    return pickable ? row : Tooltip(message: widget.blockedLabel, child: row);
  }

  @override
  Widget build(BuildContext context) => Container(
    height: widget.height,
    decoration: BoxDecoration(
      color: GrimoireColors.input,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: _rows('', 0)),
  );
}

/// [text] as a library path: no slashes at either end.
String typedPath(String text) => text.trim().replaceAll(RegExp(r'^/+|/+$'), '');

/// Picks a library folder to restrict, and the level, from the tree or typed
/// for one the tree can't list. Pops `(path:, level:)`.
class FolderPickerDialog extends StatefulWidget {
  const FolderPickerDialog({super.key});

  @override
  State<FolderPickerDialog> createState() => _FolderPickerDialogState();
}

class _FolderPickerDialogState extends State<FolderPickerDialog> {
  final _path = TextEditingController();
  String _level = 'gm';

  @override
  void initState() {
    super.initState();
    _path.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = typedPath(_path.text);
    final ok = inBookCollection(path);
    return AlertDialog(
      key: const Key('folder-picker'),
      title: const Text('Restrict a folder'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pick a folder inside books/ or armory/. Everything beneath it is restricted.',
              style: TextStyle(color: GrimoireColors.textDim),
            ),
            const SizedBox(height: 12),
            FolderTree(
              selected: path,
              onSelect: (p) => _path.text = p,
              pickable: inBookCollection,
              blockedLabel: 'Only folders inside books/ or armory/ can be restricted',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('folder-path'),
              controller: _path,
              decoration: InputDecoration(
                labelText: 'Folder',
                hintText: 'books/<System>/<Folder>',
                errorText: path.isEmpty || ok
                    ? null
                    : 'Only folders inside books/ or armory/ can be restricted.',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('folder-new-level'),
              initialValue: _level,
              decoration: const InputDecoration(labelText: 'Who can see its books'),
              items: [
                for (final e in folderLevels.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _level = v ?? _level),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('folder-restrict'),
          onPressed: ok ? () => Navigator.pop(context, (path: path, level: _level)) : null,
          child: const Text('Restrict'),
        ),
      ],
    );
  }
}

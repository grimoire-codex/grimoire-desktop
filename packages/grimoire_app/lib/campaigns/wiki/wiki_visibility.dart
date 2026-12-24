import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';

/// The three levels a note can be shown at, in the order they're offered.
const visibilityLevels = ['gm', 'group', 'members'];

/// A level's glyph: never conveyed by colour alone.
IconData visibilityIcon(String? level) => switch (level) {
  'group' => Icons.groups_outlined,
  'members' => Icons.lock_outline,
  _ => Icons.shield_outlined,
};

Color visibilityColor(String? level) => switch (level) {
  'group' => GrimoireColors.text,
  'members' => GrimoireColors.accent,
  _ => GrimoireColors.danger,
};

/// Chooses a level in the editor.
class VisibilityPicker extends StatelessWidget {
  const VisibilityPicker({
    super.key,
    required this.value,
    required this.authorIsGm,
    required this.onChanged,
  });

  final String value;
  final bool authorIsGm;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Visibility', style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
      const SizedBox(width: 8),
      SegmentedButton<String>(
        key: const Key('editor-visibility'),
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          for (final level in visibilityLevels)
            ButtonSegment(
              value: level,
              icon: Icon(visibilityIcon(level), size: 15),
              label: Text(visibilityLabel(level, authorIsGm: authorIsGm)),
            ),
        ],
        selected: {visibilityLevels.contains(value) ? value : 'gm'},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    ],
  );
}

/// Who may read, and who may also edit, a private note: everyone else in the
/// campaign with a box for each. Editing implies reading, so ticking it ticks
/// and locks the other.
class ShareTable extends StatelessWidget {
  const ShareTable({
    super.key,
    required this.members,
    required this.read,
    required this.write,
    required this.onChanged,
  });

  final List<CampaignMemberOut> members;
  final Set<String> read;
  final Set<String> write;
  final void Function(Set<String> read, Set<String> write) onChanged;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const Text(
        'No members to share with.',
        style: TextStyle(fontSize: 13, color: GrimoireColors.textMuted),
      );
    }
    const head = TextStyle(
      fontSize: 11,
      color: GrimoireColors.textMuted,
      fontWeight: FontWeight.w600,
    );
    return Container(
      key: const Key('share-table'),
      constraints: const BoxConstraints(maxWidth: 420),
      decoration: BoxDecoration(
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(),
          1: IntrinsicColumnWidth(),
          2: IntrinsicColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          const TableRow(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Name', style: head),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('Can read', style: head),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('Can edit', style: head),
              ),
            ],
          ),
          for (final m in members) _row(m),
        ],
      ),
    );
  }

  TableRow _row(CampaignMemberOut m) {
    final id = m.userId;
    final name = memberName(m);
    final canWrite = write.contains(id);
    final canRead = canWrite || read.contains(id);
    return TableRow(
      children: [
        Text(name, overflow: TextOverflow.ellipsis),
        Tooltip(
          message: canWrite ? 'Read is included with write access' : 'Read access for $name',
          child: Checkbox(
            key: Key('share-read-$id'),
            value: canRead,
            onChanged: canWrite
                ? null
                : (v) => onChanged(v == true ? {...read, id} : ({...read}..remove(id)), write),
          ),
        ),
        Tooltip(
          message: 'Write access for $name',
          child: Checkbox(
            key: Key('share-write-$id'),
            value: canWrite,
            onChanged: (v) => onChanged(
              v == true ? {...read, id} : read,
              v == true ? {...write, id} : ({...write}..remove(id)),
            ),
          ),
        ),
      ],
    );
  }
}

/// A note's level as a badge; for its author, a menu to change it, and for a
/// private note, who it is shared with.
class VisibilityBadge extends StatelessWidget {
  const VisibilityBadge({
    super.key,
    required this.level,
    required this.authorIsGm,
    this.onChange,
    this.onShares,
  });

  final String? level;
  final bool authorIsGm;

  /// Null when the user may not change it.
  final ValueChanged<String>? onChange;

  /// Opens the share list of a private note.
  final VoidCallback? onShares;

  @override
  Widget build(BuildContext context) {
    final label = visibilityLabel(level, authorIsGm: authorIsGm);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(visibilityIcon(level), size: 13, color: visibilityColor(level)),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, color: visibilityColor(level))),
          if (onChange != null) ...[
            const SizedBox(width: 2),
            const Icon(Icons.arrow_drop_down, size: 16, color: GrimoireColors.textMuted),
          ],
        ],
      ),
    );
    final change = onChange;
    if (change == null) {
      return Semantics(label: 'Visibility: $label', child: badge);
    }
    return PopupMenuButton<String>(
      key: const Key('visibility-badge'),
      tooltip: 'Change visibility (currently $label)',
      onSelected: (v) => v == '_shares' ? onShares?.call() : change(v),
      itemBuilder: (_) => [
        for (final l in visibilityLevels)
          CheckedPopupMenuItem(
            key: Key('visibility-$l'),
            value: l,
            checked: l == level,
            child: Text(visibilityLabel(l, authorIsGm: authorIsGm)),
          ),
        if (level == 'members' && onShares != null) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            key: Key('visibility-shares'),
            value: '_shares',
            child: Text('Share with…'),
          ),
        ],
      ],
      child: badge,
    );
  }
}

/// Edits a private note's share list in a dialog; answers the new lists.
Future<({Set<String> read, Set<String> write})?> editShares(
  BuildContext context, {
  required List<CampaignMemberOut> members,
  required Set<String> read,
  required Set<String> write,
}) => showDialog(
  context: context,
  builder: (_) => _ShareDialog(members: members, read: read, write: write),
);

class _ShareDialog extends StatefulWidget {
  const _ShareDialog({required this.members, required this.read, required this.write});

  final List<CampaignMemberOut> members;
  final Set<String> read;
  final Set<String> write;

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  late Set<String> _read = {...widget.read};
  late Set<String> _write = {...widget.write};

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('share-dialog'),
    title: const Text('Share with'),
    content: SingleChildScrollView(
      child: ShareTable(
        members: widget.members,
        read: _read,
        write: _write,
        onChanged: (r, w) => setState(() {
          _read = r;
          _write = w;
        }),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('share-save'),
        onPressed: () => Navigator.pop(context, (read: {..._read, ..._write}, write: _write)),
        child: const Text('Save'),
      ),
    ],
  );
}

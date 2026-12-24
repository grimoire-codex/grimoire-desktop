import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import 'character_providers.dart';
import 'sheet_controller.dart';
import '../widgets/compact.dart';

/// The line under a character's name: its sheet, where it is played and how
/// it stands there, who may edit it, and - for a GM's own character at their
/// table - handing it to a player.
///
/// A player can have several characters in one campaign - when one falls,
/// they roll the next - so the old sheet is marked rather than deleted.
/// Where a character is played stays the owner's, even when they have let the
/// GM edit the sheet itself, so anyone else sees plain labels.
class CharacterPlacement extends ConsumerStatefulWidget {
  const CharacterPlacement({super.key, required this.controller});

  final SheetController controller;

  @override
  ConsumerState<CharacterPlacement> createState() => _CharacterPlacementState();
}

class _CharacterPlacementState extends ConsumerState<CharacterPlacement> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() change) async {
    setState(() => _busy = true);
    try {
      await change();
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _give(TransferCandidate player) async {
    final d = widget.controller.detail!;
    final name = d.name.isEmpty ? 'this character' : d.name;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Give $name to ${player.name}?'),
        content: const Text(
          'It becomes their character. You can keep editing it until they switch that off.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('give-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Give'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _run(() => widget.controller.transfer(player.userId));
    ref.invalidate(charactersProvider);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final d = c.detail!;
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: GrimoireColors.textMuted);
    final players = d.transferCandidates ?? const <TransferCandidate>[];
    final parts = <Widget>[
      if (d.schemaName.isNotEmpty) Text(d.schemaName, style: muted),
      if (d.owned) ...[
        _campaignPicker(d, muted),
        _statusPicker(d, muted),
      ] else ...[
        if ((d.campaignName ?? '').isNotEmpty) Text(d.campaignName!, style: muted),
        if (!isActiveStatus(d.status)) Text(statusLabel(d.status), style: muted),
        if (d.ownerName.isNotEmpty) Text('played by ${d.ownerName}', style: muted),
      ],
      if (d.owned && d.campaignHasGm)
        Tooltip(
          message:
              "Lets this campaign's GM edit the sheet too. Other players can still only read it. "
              'Turns off if the character moves to another campaign.',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: Checkbox(
                  key: const Key('gm-can-edit'),
                  value: d.gmCanEdit,
                  onChanged: _busy ? null : (v) => _run(() => c.place(gmCanEdit: v ?? false)),
                ),
              ),
              Text('Let the GM edit', style: muted),
            ],
          ),
        ),
      if (players.isNotEmpty)
        PopupMenuButton<TransferCandidate>(
          key: const Key('give-to-player'),
          enabled: !_busy,
          tooltip:
              'Hand this character to a player at your table. You can keep editing it until '
              'they switch that off.',
          onSelected: _give,
          itemBuilder: (_) => [
            for (final p in players)
              PopupMenuItem(key: Key('give-${p.userId}'), value: p, child: Text(p.name)),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Give to player…', style: muted),
              Icon(Icons.arrow_drop_down, size: 18, color: GrimoireColors.textMuted),
            ],
          ),
        ),
      if (!d.owned && d.editable)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_outlined, size: 14, color: GrimoireColors.textMuted),
            const SizedBox(width: 4),
            Flexible(child: Text("A player's character - you can edit it as GM", style: muted)),
          ],
        ),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: parts,
    );
  }

  Widget _campaignPicker(CharacterDetail d, TextStyle? style) {
    final campaigns = ref.watch(placeableCampaignsProvider).value ?? const <CampaignOut>[];
    final options = campaignOptions(
      campaigns,
      currentId: d.campaignId,
      currentName: d.campaignName,
    );
    final narrow = isCompact(context);
    return Tooltip(
      message: "Everyone in the campaign can read this character's sheet. Only you can edit it.",
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: narrow ? 210 : double.infinity),
        child: DropdownButton<String>(
          key: const Key('placement-campaign'),
          value: d.campaignId ?? '',
          isDense: true,
          // A long campaign name is cut short rather than pushed off a phone.
          isExpanded: narrow,
          underline: const SizedBox.shrink(),
          style: style,
          onChanged: _busy
              ? null
              : (v) {
                  if (v != null && v != (d.campaignId ?? '')) {
                    _run(() => widget.controller.place(campaignId: v));
                  }
                },
          items: [
            const DropdownMenuItem(value: '', child: Text('No campaign')),
            for (final o in options)
              DropdownMenuItem(
                value: o.id,
                child: Text(o.name, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusPicker(CharacterDetail d, TextStyle? style) {
    final current = characterStatuses.contains(d.status) ? d.status : 'active';
    return Tooltip(
      message: 'Mark a character retired or dead to keep their sheet beside the one you play next.',
      child: DropdownButton<String>(
        key: const Key('placement-status'),
        value: current,
        isDense: true,
        underline: const SizedBox.shrink(),
        style: style,
        onChanged: _busy
            ? null
            : (v) {
                if (v != null && v != current) _run(() => widget.controller.place(status: v));
              },
        items: [
          for (final s in characterStatuses)
            DropdownMenuItem(value: s, child: Text(statusLabel(s))),
        ],
      ),
    );
  }
}

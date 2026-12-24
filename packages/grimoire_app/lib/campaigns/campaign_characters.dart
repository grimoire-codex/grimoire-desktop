import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../characters/character_providers.dart';
import '../characters/portrait.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_members.dart' show CampaignSection;
import 'character_token.dart';
import 'campaign_providers.dart';
import 'campaigns_view.dart' show CampaignBadge;

/// The characters played in a campaign, under their players. A player's
/// retired and fallen characters fold away under the one they play now.
/// Nothing shows for a viewer with no characters to see and none to bring.
class CampaignCharacters extends ConsumerWidget {
  const CampaignCharacters({super.key, required this.rights});

  final CampaignRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = rights.campaign.id;
    final characters = ref.watch(campaignCharactersProvider(id));
    final text = Theme.of(context).textTheme;
    // A personal campaign's owner keeps their token on the campaign, shown here
    // with the characters they play in it.
    final owner = rights.campaign.members.where((m) => m.isOwner == true).firstOrNull;
    final ownerToken = !rights.isGroup && owner != null
        ? CharacterToken(
            campaignId: id,
            memberId: null,
            name: memberName(owner),
            hasToken: owner.hasToken == true,
            fromEditor: owner.tokenEditable == true,
            canEdit: rights.canEditOwnerToken,
          )
        : null;
    final showToken = ownerToken != null && (owner!.hasToken == true || rights.canEditOwnerToken);
    if (!rights.canAddCharacter && characters.value?.isEmpty == true && !showToken) {
      return const SizedBox.shrink();
    }
    return CampaignSection(
      key: const Key('campaign-characters'),
      title: 'Characters',
      icon: Icons.person_outline,
      action: rights.canAddCharacter
          ? OutlinedButton.icon(
              key: const Key('add-character'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _AttachDialog(campaignId: id),
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add character'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showToken)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Text(
                    owner.hasToken == true ? 'Your token' : 'Your token: none yet',
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
                  const SizedBox(width: 6),
                  ownerToken,
                ],
              ),
            ),
          _list(context, ref, characters, text),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<CharacterSummary>> characters,
    TextTheme text,
  ) => switch (characters) {
    AsyncValue(:final value?) when value.isEmpty => Text(
      'No characters in this campaign yet.',
      style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
    ),
    AsyncValue(:final value?) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in groupCharactersByOwner(
          value,
          gmId: rights.campaign.ownerId,
          viewerId: rights.userId,
        ))
          _Group(group: g, isViewer: g.userId == rights.userId),
      ],
    ),
    AsyncError(:final error) => Text(
      describeError(error),
      style: text.bodyMedium?.copyWith(color: GrimoireColors.danger),
    ),
    _ => const Center(child: CircularProgressIndicator()),
  };
}

class _Group extends StatefulWidget {
  const _Group({required this.group, required this.isViewer});

  final CharacterGroup group;
  final bool isViewer;

  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    Widget tiles(List<CharacterSummary> list) =>
        Wrap(spacing: 10, runSpacing: 8, children: [for (final c in list) _Tile(character: c)]);
    return Padding(
      key: Key('character-group-${g.userId}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                g.name,
                style: text.labelMedium?.copyWith(
                  color: GrimoireColors.textDim,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (g.isGm) ...[
                const SizedBox(width: 6),
                const CampaignBadge('GM', color: GrimoireColors.accent),
              ],
              if (widget.isViewer) ...[const SizedBox(width: 6), Text('(you)', style: muted)],
            ],
          ),
          const SizedBox(height: 6),
          if (g.active.isEmpty)
            Text('No active character', style: muted?.copyWith(fontStyle: FontStyle.italic))
          else
            tiles(g.active),
          if (g.inactive.isNotEmpty) ...[
            TextButton.icon(
              key: Key('past-${g.userId}'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => setState(() => _past = !_past),
              icon: Icon(_past ? Icons.expand_more : Icons.chevron_right, size: 16),
              label: Text(
                g.inactive.length == 1
                    ? '1 past character'
                    : '${g.inactive.length} past characters',
              ),
            ),
            if (_past) tiles(g.inactive),
          ],
        ],
      ),
    );
  }
}

class _Tile extends ConsumerWidget {
  const _Tile({required this.character});

  final CharacterSummary character;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = character;
    final client = ref.watch(activeClientProvider);
    final text = Theme.of(context).textTheme;
    final inactive = !isActiveStatus(c.status);
    final image = client == null
        ? null
        : portraitImage(client, c.id, c.portraitPath, c.portraitVersion);
    final detail = inactive
        ? statusLabel(c.status)
        : (c.schemaName.isNotEmpty ? c.schemaName : c.system);
    return InkWell(
      key: Key('campaign-character-${c.id}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => context.go('/characters/${Uri.encodeComponent(c.id)}'),
      child: Opacity(
        opacity: inactive ? 0.6 : 1,
        child: Container(
          width: 220,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: GrimoireColors.panel,
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: ColorFiltered(
                    colorFilter: inactive
                        ? const ColorFilter.matrix([
                            0.33, 0.33, 0.33, 0, 0, //
                            0.33, 0.33, 0.33, 0, 0,
                            0.33, 0.33, 0.33, 0, 0,
                            0, 0, 0, 1, 0,
                          ])
                        : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                    child: FramedPortrait(image: image, crop: c.portraitCrop),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name.isEmpty ? 'Untitled' : c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The viewer's own characters not here yet. One already in another campaign
/// moves, so each says where it is now.
class _AttachDialog extends ConsumerStatefulWidget {
  const _AttachDialog({required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<_AttachDialog> createState() => _AttachDialogState();
}

class _AttachDialogState extends ConsumerState<_AttachDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _attach(CharacterSummary c) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await client.updateCharacter(c.id, campaignId: widget.campaignId);
      campaignChanged(ref, widget.campaignId);
      if (mounted) Navigator.pop(context);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(charactersProvider);
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Bring one of your characters'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: AsyncBody(
          value: all,
          onRetry: () => ref.invalidate(charactersProvider),
          data: (list) {
            final options = attachableCharacters(list, widget.campaignId);
            if (options.isEmpty) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All of your characters are already here, or you have none yet.',
                    style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      context.go('/characters');
                    },
                    child: const Text('Go to Characters'),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null)
                  Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
                Expanded(
                  child: ListView(
                    children: [
                      for (final c in options)
                        ListTile(
                          key: Key('attach-${c.id}'),
                          enabled: !_busy,
                          title: Text(c.name.isEmpty ? 'Untitled' : c.name),
                          subtitle: Text(
                            [
                              c.schemaName.isNotEmpty ? c.schemaName : c.schemaRef,
                              ?c.campaignName,
                              if (!isActiveStatus(c.status)) statusLabel(c.status),
                            ].where((s) => s.isNotEmpty).join(' · '),
                          ),
                          onTap: () => _attach(c),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}

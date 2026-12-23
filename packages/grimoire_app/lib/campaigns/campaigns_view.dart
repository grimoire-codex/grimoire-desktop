import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/markdown_view.dart';
import 'campaign_editor.dart';
import 'campaign_format.dart';
import 'campaign_providers.dart';
import 'calendar_menu.dart';

/// The user's campaigns: invitations to answer, the tables they run, the ones
/// they joined, their personal ones, and - when asked for - the archived ones.
class CampaignsView extends ConsumerStatefulWidget {
  const CampaignsView({super.key});

  @override
  ConsumerState<CampaignsView> createState() => _CampaignsViewState();
}

class _CampaignsViewState extends ConsumerState<CampaignsView> {
  bool _archived = false;
  String? _answering;

  Future<void> _answer(CampaignOut campaign, String status, String userId) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _answering = campaign.id);
    try {
      await client.updateCampaignMember(campaign.id, userId, status: status);
      campaignChanged(ref, campaign.id);
    } on GrimoireException catch (e) {
      // The invitation stays listed, so it can be answered again.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _answering = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campaigns = ref.watch(campaignsProvider(_archived));
    final me = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    final canCreate = me?.campaignAccess != false;
    final guest = ref.watch(isGuestProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
          child: Row(
            children: [
              Text('Campaigns', style: text.headlineSmall),
              const Spacer(),
              const CalendarMenu(),
              const SizedBox(width: 8),
              FilterChip(
                key: const Key('show-archived'),
                label: const Text('Show archived'),
                avatar: const Icon(Icons.archive_outlined, size: 16),
                selected: _archived,
                onSelected: (v) => setState(() => _archived = v),
              ),
              const SizedBox(width: 8),
              if (guest)
                const SizedBox.shrink()
              else if (canCreate)
                FilledButton.icon(
                  key: const Key('new-campaign'),
                  onPressed: () => _create(me),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New campaign'),
                )
              else
                Tooltip(
                  message: 'An admin has turned off your campaign access.',
                  child: Text(
                    'Campaign access is off',
                    style: text.bodyMedium?.copyWith(
                      color: GrimoireColors.textDim,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: AsyncBody(
            value: campaigns,
            onRetry: () => ref.invalidate(campaignsProvider(_archived)),
            data: (all) {
              if (all.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.history_edu, size: 40, color: GrimoireColors.border),
                      const SizedBox(height: 12),
                      Text('No campaigns yet', style: text.titleMedium),
                      const SizedBox(height: 6),
                      Text(
                        guest
                            ? 'Your GM may have removed you from their campaign.'
                            : 'Start one with "New campaign", or wait for a GM to invite you.',
                        style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                      ),
                    ],
                  ),
                );
              }
              final groups = groupCampaigns(all, me?.id);
              return CustomScrollView(
                slivers: [
                  if (groups.invitations.isNotEmpty) ...[
                    _heading(context, 'Invitations', Icons.mark_email_unread_outlined),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      sliver: SliverList.separated(
                        itemCount: groups.invitations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) => _Invitation(
                          campaign: groups.invitations[i],
                          busy: _answering == groups.invitations[i].id,
                          onAnswer: me == null
                              ? null
                              : (status) => _answer(groups.invitations[i], status, me.id),
                        ),
                      ),
                    ),
                  ],
                  ..._grid(context, 'Campaigns you run', groups.running, (c) => c.gmTitle),
                  ..._grid(
                    context,
                    'Campaigns you joined',
                    groups.joined,
                    (c) => 'GM: ${c.ownerDisplayName.isEmpty ? 'unknown' : c.ownerDisplayName}',
                  ),
                  ..._grid(context, 'Personal campaigns', groups.personal, (_) => null),
                  if (_archived) ..._grid(context, 'Archived', groups.archived, (_) => null),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _create(AuthMeResponse? me) async {
    final made = await showDialog<CampaignOut>(
      context: context,
      builder: (_) => CampaignEditor(canRunGroups: me?.role == 'gm' || me?.role == 'admin'),
    );
    if (made == null || !mounted) return;
    campaignChanged(ref, made.id);
    context.go('/campaigns/${Uri.encodeComponent(made.id)}');
  }

  Widget _heading(BuildContext context, String title, [IconData? icon]) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(28, 16, 28, 10),
    sliver: SliverToBoxAdapter(
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: GrimoireColors.textMuted),
            const SizedBox(width: 6),
          ],
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    ),
  );

  List<Widget> _grid(
    BuildContext context,
    String title,
    List<CampaignOut> items,
    String? Function(CampaignOut) subtitle,
  ) => items.isEmpty
      ? const []
      : [
          _heading(context, title),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 360,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 0.95,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) =>
                  CampaignCard(campaign: items[i], subtitle: subtitle(items[i])),
            ),
          ),
        ];
}

class _Invitation extends StatelessWidget {
  const _Invitation({required this.campaign, required this.busy, required this.onAnswer});

  final CampaignOut campaign;
  final bool busy;
  final void Function(String status)? onAnswer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      key: Key('invitation-${campaign.id}'),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: GrimoireColors.accent),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            const Icon(Icons.history_edu, color: GrimoireColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(campaign.name, style: text.titleSmall, overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      if (campaign.ownerDisplayName.isNotEmpty) 'From ${campaign.ownerDisplayName}',
                      if ((campaign.description ?? '').isNotEmpty)
                        markdownToPlainText(campaign.description!).split('\n').first,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              key: Key('accept-${campaign.id}'),
              onPressed: busy || onAnswer == null ? null : () => onAnswer!('accepted'),
              child: const Text('Accept'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: Key('decline-${campaign.id}'),
              onPressed: busy || onAnswer == null ? null : () => onAnswer!('declined'),
              child: const Text('Decline'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A campaign in the grid: its banner, name and what kind of table it is.
class CampaignCard extends ConsumerWidget {
  const CampaignCard({super.key, required this.campaign, this.subtitle});

  final CampaignOut campaign;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final me = ref.watch(currentUserProvider).value;
    final c = campaign;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final banner = client == null ? null : bannerImage(client, c);
    final isOwner = c.ownerId == me?.id;
    return Card(
      key: Key('campaign-${c.id}'),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        onTap: () => context.go('/campaigns/${Uri.encodeComponent(c.id)}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 2,
              child: ColoredBox(
                color: GrimoireColors.panel,
                child: banner == null
                    ? const Icon(Icons.history_edu, size: 32, color: GrimoireColors.border)
                    : Image(
                        image: banner,
                        fit: BoxFit.cover,
                        alignment: Alignment(0, (c.bannerFocusY.clamp(0, 100) / 50) - 1),
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: text.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (c.isArchived || c.parentCampaignId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          children: [
                            if (c.isArchived)
                              const CampaignBadge('Archived', icon: Icons.archive_outlined),
                            if (c.parentCampaignId != null)
                              const CampaignBadge('Linked to a GM campaign', icon: Icons.link),
                          ],
                        ),
                      ),
                    const SizedBox(height: 6),
                    if ((c.description ?? '').isNotEmpty)
                      Expanded(
                        child: Text(
                          markdownToPlainText(c.description!),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                        ),
                      )
                    else
                      const Spacer(),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        if ((subtitle ?? '').isNotEmpty)
                          _Meta(Icons.person_outline, subtitle!, muted),
                        if (isOwner && c.isGmCampaign == true)
                          _Meta(Icons.group_outlined, _players(acceptedPlayers(c)), muted),
                        if ((c.nextSession ?? '').isNotEmpty)
                          Tooltip(
                            message: 'Next session',
                            child: _Meta(
                              Icons.event,
                              sessionDate(c.nextSession),
                              muted?.copyWith(color: GrimoireColors.accent),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _players(int n) => n == 1 ? '1 player' : '$n players';
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.label, this.style);

  final IconData icon;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: style?.color),
      const SizedBox(width: 4),
      Text(label, style: style),
    ],
  );
}

/// A small outlined label: Archived, Personal, Linked, GM, Guest.
class CampaignBadge extends StatelessWidget {
  const CampaignBadge(this.label, {super.key, this.icon, this.color = GrimoireColors.textMuted});

  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: color.withValues(alpha: 0.6)),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 11, color: color), const SizedBox(width: 3)],
        Text(label, style: TextStyle(fontSize: 11, color: color)),
      ],
    ),
  );
}

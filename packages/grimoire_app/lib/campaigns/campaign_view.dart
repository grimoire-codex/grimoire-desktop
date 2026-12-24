import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/markdown_view.dart';
import 'campaign_banner.dart';
import 'campaign_characters.dart';
import 'campaign_editor.dart';
import 'campaign_format.dart';
import 'campaign_members.dart';
import 'campaign_providers.dart';
import 'campaign_resources.dart';
import 'campaign_schedule.dart';
import 'campaigns_view.dart' show CampaignBadge;
import '../widgets/compact.dart';

/// One campaign's page: its banner and details, the people at the table, its
/// schedule and resources, and the characters played there.
class CampaignView extends ConsumerWidget {
  const CampaignView({super.key, required this.campaignId});

  final String campaignId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campaign = ref.watch(campaignProvider(campaignId));
    final me = ref.watch(currentUserProvider);
    return AsyncBody(
      value: campaign,
      onRetry: () => ref.invalidate(campaignProvider(campaignId)),
      data: (c) {
        if (me.isLoading && !me.hasValue) return const Center(child: CircularProgressIndicator());
        final user = me.value;
        final rights = CampaignRights(
          c,
          userId: user?.id,
          role: user?.role,
          campaignAccess: user?.campaignAccess,
        );
        final notice = rights.readOnlyNotice;
        return ListView(
          padding: EdgeInsets.fromLTRB(pageInset(context), 16, pageInset(context), 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go('/campaigns'),
                icon: const Icon(Icons.chevron_left, size: 18),
                label: const Text('Campaigns'),
              ),
            ),
            if (notice != null) ...[const SizedBox(height: 4), _Notice(notice)],
            const SizedBox(height: 12),
            _Header(rights: rights),
            const SizedBox(height: 24),
            if (rights.isGroup) ...[
              CampaignMembers(rights: rights),
              const SizedBox(height: 20),
              CampaignSchedule(rights: rights),
            ],
            CampaignResources(rights: rights),
            CampaignCharacters(rights: rights),
          ],
        );
      },
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('read-only-notice'),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: GrimoireColors.panel,
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        const Icon(Icons.lock_outline, size: 16, color: GrimoireColors.textDim),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: const TextStyle(color: GrimoireColors.textDim)),
        ),
      ],
    ),
  );
}

class _Header extends ConsumerStatefulWidget {
  const _Header({required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  bool _busy = false;

  CampaignOut get _c => widget.rights.campaign;

  Future<bool> _confirm(String title, String body, String action, {bool danger = false}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 420, child: Text(body)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm'),
              style: danger ? FilledButton.styleFrom(backgroundColor: GrimoireColors.danger) : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await action(client);
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final saved = await showDialog<CampaignOut>(
      context: context,
      builder: (_) => CampaignEditor(campaign: _c, onDelete: _delete),
    );
    if (saved != null) campaignChanged(ref, _c.id);
  }

  Future<void> _delete() async {
    if (!await _confirm(
      'Delete "${_c.name}"?',
      'Its notes, sessions, schedule and resources go with it. This cannot be undone.',
      'Delete',
      danger: true,
    )) {
      return;
    }
    await _run((client) async {
      await client.deleteCampaign(_c.id);
      campaignChanged(ref);
      if (mounted) context.go('/campaigns');
    });
  }

  Future<void> _archive() async {
    final archiving = !_c.isArchived;
    if (archiving &&
        !await _confirm(
          'Archive "${_c.name}"?',
          'It leaves the campaign lists and becomes read-only. You can unarchive it at any time.',
          'Archive',
        )) {
      return;
    }
    await _run((client) async {
      await client.archiveCampaign(_c.id, archived: archiving);
      campaignChanged(ref, _c.id);
    });
  }

  Future<void> _convert() async {
    if (!await _confirm(
      'Make "${_c.name}" a group campaign?',
      'You can then invite players and keep a schedule. This cannot be undone.',
      'Make it a group campaign',
    )) {
      return;
    }
    await _run((client) async {
      await client.convertCampaignToGroup(_c.id);
      campaignChanged(ref, _c.id);
    });
  }

  Future<void> _leave() async {
    final me = widget.rights.userId;
    if (me == null) return;
    if (!await _confirm(
      'Leave "${_c.name}"?',
      widget.rights.isGuest
          ? "You're here as a guest, so leaving deletes your guest account, with your "
                'character and notes here, unless you are in other campaigns too. Your GM '
                'can make you a new invite.'
          : 'You lose access to its resources, notes and schedule. The GM can invite you back.',
      'Leave',
      danger: true,
    )) {
      return;
    }
    await _run((client) async {
      await client.removeCampaignMember(_c.id, me);
      campaignChanged(ref, _c.id);
      if (mounted) context.go('/campaigns');
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rights;
    final c = _c;
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: GrimoireColors.textMuted);
    final dim = text.bodyMedium?.copyWith(color: GrimoireColors.textDim);
    // Only group campaigns keep a schedule; a paused one is not worth a line.
    final saved = r.isGroup ? ref.watch(campaignScheduleProvider(c.id)).value : null;
    final schedule = saved != null && saved.enabled ? scheduleDraftOf(saved) : null;
    // The server's next session can be one the GM has called off; say so.
    final chart = schedule != null ? ref.watch(campaignAvailabilityProvider(c.id)).value : null;
    final next = c.nextSession ?? '';
    final nextCancelled = chart != null && next.isNotEmpty && isCancelledDate(chart, next);
    final menu = <PopupMenuEntry<VoidCallback>>[
      if (r.canManage && !r.isGroup)
        PopupMenuItem(
          key: const Key('campaign-convert'),
          value: _convert,
          child: const Text('Make it a group campaign…'),
        ),
      if (r.canArchive)
        PopupMenuItem(
          key: const Key('campaign-archive'),
          value: _archive,
          child: Text(c.isArchived ? 'Unarchive' : 'Archive…'),
        ),
    ];
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(c.name, style: text.headlineSmall),
        if (!r.isGroup || c.parentCampaignId != null) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              if (!r.isGroup) const CampaignBadge('Personal campaign'),
              if (c.parentCampaignId != null)
                const CampaignBadge('Linked to a GM campaign', icon: Icons.link),
            ],
          ),
        ],
        if ((c.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: MarkdownView(c.description!, style: dim),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text.rich(
              TextSpan(
                text: 'Type: ',
                style: muted,
                children: [
                  TextSpan(text: r.isGroup ? 'Group campaign' : 'Personal campaign', style: dim),
                ],
              ),
            ),
            if ((c.systemId ?? '').isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('System: ', style: muted),
                  InkWell(
                    key: const Key('campaign-system-link'),
                    onTap: () => context.go('/system/${Uri.encodeComponent(c.systemId!)}'),
                    child: Text(
                      c.systemDisplayName.isEmpty ? 'Open' : c.systemDisplayName,
                      style: dim?.copyWith(color: GrimoireColors.accent),
                    ),
                  ),
                ],
              )
            else if (c.systemDisplayName.isNotEmpty || (c.systemName ?? '').isNotEmpty)
              Text.rich(
                TextSpan(
                  text: 'System: ',
                  style: muted,
                  children: [
                    TextSpan(
                      text: c.systemDisplayName.isNotEmpty ? c.systemDisplayName : c.systemName,
                      style: dim,
                    ),
                  ],
                ),
              ),
            if (schedule != null)
              Text.rich(
                key: const Key('header-schedule'),
                TextSpan(
                  text: 'Schedule: ',
                  style: muted,
                  children: [TextSpan(text: scheduleLine(context, schedule), style: dim)],
                ),
              ),
            if ((c.nextSession ?? '').isNotEmpty)
              Text.rich(
                TextSpan(
                  text: 'Next session: ',
                  style: muted,
                  children: [
                    TextSpan(
                      text: sessionDate(c.nextSession),
                      style: dim?.copyWith(color: GrimoireColors.accent),
                    ),
                    if (nextCancelled)
                      TextSpan(
                        text: ' (cancelled)',
                        style: dim?.copyWith(color: GrimoireColors.danger),
                      ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('campaign-notes'),
              onPressed: () => context.go('/campaigns/${Uri.encodeComponent(c.id)}/notes'),
              icon: const Icon(Icons.menu_book_outlined, size: 16),
              label: const Text('Notes'),
            ),
            if (r.canManage)
              OutlinedButton.icon(
                key: const Key('campaign-edit'),
                onPressed: _busy ? null : _edit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
              ),
            if (menu.isNotEmpty)
              PopupMenuButton<VoidCallback>(
                key: const Key('campaign-more'),
                tooltip: 'More',
                enabled: !_busy,
                itemBuilder: (_) => menu,
                onSelected: (action) => action(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Icon(Icons.more_horiz),
                ),
              ),
            if (r.canLeave)
              Tooltip(
                message: 'Remove yourself from this campaign. The GM keeps it and its notes.',
                child: OutlinedButton.icon(
                  key: const Key('campaign-leave'),
                  onPressed: _busy ? null : _leave,
                  icon: const Icon(Icons.logout, size: 16),
                  label: const Text('Leave'),
                ),
              ),
          ],
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final banner = CampaignBanner(campaign: c, canEdit: r.canManage);
        final showBanner = c.hasBanner || r.canManage;
        if (!showBanner) return details;
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [banner, const SizedBox(height: 16), details],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: (constraints.maxWidth * 0.45).clamp(320, 640), child: banner),
            const SizedBox(width: 24),
            Expanded(child: details),
          ],
        );
      },
    );
  }
}

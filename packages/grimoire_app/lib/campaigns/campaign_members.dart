import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'campaign_format.dart';
import 'campaign_guests.dart';
import 'character_token.dart';
import 'member_sheet.dart';
import 'campaign_providers.dart';
import 'campaigns_view.dart' show CampaignBadge;

/// The people at a group campaign's table: the GM, the players (invited or
/// joined) and any guests, with inviting for a GM who runs it.
class CampaignMembers extends ConsumerWidget {
  const CampaignMembers({super.key, required this.rights});

  final CampaignRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = campaignRoster(rights.campaign);
    final text = Theme.of(context).textTheme;
    final caption = text.labelSmall?.copyWith(
      color: GrimoireColors.textMuted,
      letterSpacing: 0.6,
      fontWeight: FontWeight.w600,
    );
    return CampaignSection(
      title: 'Members',
      icon: Icons.group_outlined,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rights.canAddPeople) ...[
            OutlinedButton.icon(
              key: const Key('invite-players'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _InviteDialog(campaignId: rights.campaign.id),
              ),
              icon: const Icon(Icons.person_add_alt, size: 16),
              label: const Text('Invite'),
            ),
            const SizedBox(width: 8),
          ],
          GuestsButton(rights: rights),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (roster.gm != null) ...[
            Text(
              (rights.campaign.gmTitle ?? '').isEmpty
                  ? 'GAME MASTER'
                  : rights.campaign.gmTitle!.toUpperCase(),
              style: caption,
            ),
            _MemberRow(member: roster.gm!, rights: rights),
            const SizedBox(height: 10),
          ],
          Text('PLAYERS (${roster.players.length})', style: caption),
          if (roster.players.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                rights.canAddPeople ? 'No players yet. Invite some above.' : 'No players yet.',
                style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
              ),
            ),
          for (final m in roster.players) _MemberRow(member: m, rights: rights),
          if (roster.guests.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('GUESTS (${roster.guests.length})', style: caption),
            for (final m in roster.guests) _MemberRow(member: m, rights: rights),
          ],
        ],
      ),
    );
  }
}

/// The frame every section of the campaign page shares.
class CampaignSection extends StatelessWidget {
  const CampaignSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.action,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: GrimoireColors.textDim),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
            ?action,
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

class _MemberRow extends ConsumerStatefulWidget {
  const _MemberRow({required this.member, required this.rights});

  final CampaignMemberOut member;
  final CampaignRights rights;

  @override
  ConsumerState<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends ConsumerState<_MemberRow> {
  bool _busy = false;

  /// Bumped when the art changes, so the new picture is fetched past the cache.
  String _artVersion = '';

  CampaignMemberOut get _m => widget.member;
  String get _campaignId => widget.rights.campaign.id;

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await action(client);
      campaignChanged(ref, _campaignId);
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(who: memberName(_m), initial: _m.characterName ?? ''),
    );
    if (name == null) return;
    await _run(
      (client) => client.updateCampaignMember(_campaignId, _m.userId, characterName: name.trim()),
    );
  }

  Future<void> _remove() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${memberName(_m)} from this campaign?'),
        content: Text(
          _m.isGuest == true
              ? 'Their guest account goes, with their character and session notes, unless an '
                    'admin merged them into other campaigns. You can make them a new invite.'
              : 'Their characters leave the campaign with them. You can invite them back.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _run((client) => client.removeCampaignMember(_campaignId, _m.userId));
  }

  Future<void> _art(String choice) async {
    if (choice == 'remove') {
      await _run((client) => client.deleteCampaignMemberArt(_campaignId, _m.id!));
    } else {
      final picked = await ref.read(imagePickerProvider)();
      if (picked == null) return;
      await _run((client) => client.uploadCampaignMemberArt(_campaignId, _m.id!, picked));
    }
    if (mounted) setState(() => _artVersion = '${DateTime.now().millisecondsSinceEpoch}');
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rights;
    final m = _m;
    final isOwner = m.isOwner == true;
    final isMe = m.userId == r.userId;
    final text = Theme.of(context).textTheme;
    final client = ref.watch(activeClientProvider);
    final art = client == null
        ? null
        : memberArtImage(client, _campaignId, m, version: _artVersion);
    final avatar = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: art == null
          ? const Icon(Icons.person_outline, size: 20, color: GrimoireColors.textMuted)
          : Image(
              image: art,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
    final name = (m.characterName ?? '').trim();
    return Padding(
      key: Key('member-${m.userId}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (r.canEditMedia(m))
            PopupMenuButton<String>(
              key: Key('art-${m.userId}'),
              tooltip: 'Character art',
              enabled: !_busy,
              onSelected: _art,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'upload',
                  child: Text(m.hasArt == true ? 'Replace art…' : 'Add art…'),
                ),
                if (m.hasArt == true)
                  const PopupMenuItem(value: 'remove', child: Text('Remove art')),
              ],
              child: avatar,
            )
          else
            avatar,
          // The player's VTT token, beside their art. The GM's row has no
          // membership to hold one.
          if (!isOwner && m.id != null) ...[
            const SizedBox(width: 6),
            CharacterToken(
              campaignId: _campaignId,
              memberId: m.id,
              name: name.isEmpty ? memberName(m) : name,
              hasToken: m.hasToken == true,
              fromEditor: m.tokenEditable == true,
              canEdit: r.canEditMedia(m),
            ),
          ],
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isOwner
                            ? memberName(m)
                            : name.isEmpty
                            ? 'No character name'
                            : name,
                        overflow: TextOverflow.ellipsis,
                        style: name.isEmpty && !isOwner
                            ? text.bodyMedium?.copyWith(
                                color: GrimoireColors.textMuted,
                                fontStyle: FontStyle.italic,
                              )
                            : text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (r.canRename(m))
                      IconButton(
                        key: Key('rename-${m.userId}'),
                        tooltip: 'Character name',
                        visualDensity: VisualDensity.compact,
                        iconSize: 14,
                        onPressed: _busy ? null : _rename,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (!isOwner)
                      Text(
                        memberName(m),
                        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                    if (isOwner) const CampaignBadge('GM', color: GrimoireColors.accent),
                    if (m.isGuest == true) const CampaignBadge('Guest'),
                    if (isMe)
                      Text(
                        '(you)',
                        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                    if (m.campaignAccess == false)
                      const CampaignBadge('Access disabled', color: GrimoireColors.danger),
                  ],
                ),
                // An invitation not yet answered has no sheet to keep.
                if (!isOwner && m.status == 'accepted')
                  MemberSheet(
                    campaignId: _campaignId,
                    member: m,
                    name: name.isEmpty ? memberName(m) : name,
                    canEdit: r.canEditMedia(m),
                  ),
              ],
            ),
          ),
          if (!isOwner && m.status == 'invited')
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: CampaignBadge('Invited', color: GrimoireColors.accent),
            ),
          if (isMe && m.status == 'invited') ...[
            const SizedBox(width: 8),
            IconButton(
              key: const Key('member-accept'),
              tooltip: 'Accept',
              onPressed: _busy
                  ? null
                  : () => _run(
                      (client) =>
                          client.updateCampaignMember(_campaignId, m.userId, status: 'accepted'),
                    ),
              icon: const Icon(Icons.check, color: Colors.green),
            ),
            IconButton(
              key: const Key('member-decline'),
              tooltip: 'Decline',
              onPressed: _busy
                  ? null
                  : () => _run(
                      (client) =>
                          client.updateCampaignMember(_campaignId, m.userId, status: 'declined'),
                    ),
              icon: const Icon(Icons.close, color: GrimoireColors.danger),
            ),
          ],
          if (r.canRemove(m))
            IconButton(
              key: Key('remove-${m.userId}'),
              tooltip: 'Remove ${memberName(m)}',
              onPressed: _busy ? null : _remove,
              icon: const Icon(Icons.person_remove_outlined, size: 18),
            ),
        ],
      ),
    );
  }
}

/// Asks for a member's character name; pops with what was typed.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.who, required this.initial});

  final String who;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Character name for ${widget.who}'),
    content: SizedBox(
      width: 360,
      child: TextField(
        key: const Key('character-name'),
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Character name'),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('character-name-save'),
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('Save'),
      ),
    ],
  );
}

/// The users a GM can invite, searchable once the list is long.
class _InviteDialog extends ConsumerStatefulWidget {
  const _InviteDialog({required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<_InviteDialog> {
  final _search = TextEditingController();
  String? _inviting;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _invite(EligibleMemberOut user) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _inviting = user.id;
      _error = null;
    });
    try {
      await client.inviteToCampaign(widget.campaignId, user.id);
      campaignChanged(ref, widget.campaignId);
      ref.invalidate(eligibleMembersProvider(widget.campaignId));
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _inviting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(eligibleMembersProvider(widget.campaignId));
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Invite players'),
      content: SizedBox(
        width: 440,
        height: 380,
        child: AsyncBody(
          value: users,
          onRetry: () => ref.invalidate(eligibleMembersProvider(widget.campaignId)),
          data: (all) {
            final open = [
              for (final u in all)
                if (!u.alreadyInvited) u,
            ];
            if (open.isEmpty) {
              return Center(
                child: Text(
                  'Everyone has been invited already.',
                  style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                ),
              );
            }
            final q = _search.text.trim().toLowerCase();
            final shown = [
              for (final u in open)
                if (q.isEmpty || '${u.displayName ?? ''} ${u.username}'.toLowerCase().contains(q))
                  u,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (open.length > 5) ...[
                  TextField(
                    key: const Key('invite-search'),
                    controller: _search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search, size: 18),
                      hintText: 'Search users',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
                    ),
                  ),
                Expanded(
                  child: shown.isEmpty
                      ? Text(
                          'No one matches.',
                          style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                        )
                      : ListView(
                          children: [
                            for (final u in shown)
                              ListTile(
                                key: Key('eligible-${u.id}'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  (u.displayName ?? '').isEmpty ? u.username : u.displayName!,
                                ),
                                subtitle: Text(
                                  [
                                    u.role ?? '',
                                    if (!u.campaignAccess) 'Campaign access disabled',
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                ),
                                trailing: OutlinedButton(
                                  key: Key('invite-${u.id}'),
                                  onPressed: _inviting != null || !u.campaignAccess
                                      ? null
                                      : () => _invite(u),
                                  child: const Text('Invite'),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

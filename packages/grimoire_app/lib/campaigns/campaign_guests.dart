import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/open_url.dart';
import 'campaign_providers.dart';

/// A group campaign's guests, for its GM.
final campaignGuestsProvider = FutureProvider.autoDispose.family<List<GuestOut>, String>(
  (ref, id) async => sortedGuests(await campaignClient(ref).campaignGuests(id)),
);

/// The roster's Guests button: shown to the GM while the server allows guests.
class GuestsButton extends ConsumerWidget {
  const GuestsButton({super.key, required this.rights});

  final CampaignRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(uiSettingsProvider).value?.guestAccessEnabled ?? false;
    if (!rights.canManageGuests || !allowed) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: const Key('campaign-guests'),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => GuestsDialog(campaignId: rights.campaign.id, canAdd: rights.canAddGuests),
      ),
      icon: const Icon(Icons.how_to_reg_outlined, size: 16),
      label: const Text('Guests'),
    );
  }
}

/// Make guests, share their invites, give them new codes, remove them.
///
/// A guest is an account with no password: whoever holds the code signs in
/// as them, to this campaign only. An owner who is no longer a GM or an admin
/// keeps the guests they have but adds no more ([canAdd]).
class GuestsDialog extends ConsumerStatefulWidget {
  const GuestsDialog({super.key, required this.campaignId, required this.canAdd});

  final String campaignId;
  final bool canAdd;

  @override
  ConsumerState<GuestsDialog> createState() => _GuestsDialogState();
}

class _GuestsDialogState extends ConsumerState<GuestsDialog> {
  final _nickname = TextEditingController();

  /// The guest an action is running for, or `new` while adding one.
  String? _busy;
  String? _error;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  /// Runs [action] for the guest [key], then reloads the list unless it only read.
  Future<T?> _run<T>(
    String key,
    Future<T> Function(GrimoireClient client) action, {
    bool reload = true,
  }) async {
    final client = ref.read(activeClientProvider);
    if (client == null || _busy != null) return null;
    setState(() {
      _busy = key;
      _error = null;
    });
    try {
      final result = await action(client);
      if (reload) ref.invalidate(campaignGuestsProvider(widget.campaignId));
      return result;
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _add() async {
    final made = await _run(
      'new',
      (client) => client.createGuest(widget.campaignId, _nickname.text.trim()),
    );
    if (made == null) return;
    _nickname.clear();
    campaignChanged(ref, widget.campaignId);
    if (mounted) await _share(made);
  }

  Future<bool> _confirm(String title, String body, String action, {bool danger = false}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 380, child: Text(body)),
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
      ) ??
      false;

  Future<void> _regenerate(GuestOut guest) async {
    final name = guestName(guest);
    if (!await _confirm(
      'Give $name a new code?',
      'The old code stops working, and $name is signed out until they use the new one. '
          'Send them the new invite afterwards.',
      'New code',
    )) {
      return;
    }
    final updated = await _run(guest.id, (c) => c.regenerateGuestCode(widget.campaignId, guest.id));
    if (updated != null && mounted) await _share(updated);
  }

  Future<void> _remove(GuestOut guest) async {
    final name = guestName(guest);
    if (!await _confirm(
      'Remove $name?',
      'Their guest account goes, with their character and their session notes. Wiki pages they '
          'wrote for others stay. A guest an admin merged into other campaigns only leaves this one.',
      'Remove',
      danger: true,
    )) {
      return;
    }
    await _run(guest.id, (c) => c.removeGuest(widget.campaignId, guest.id));
    campaignChanged(ref, widget.campaignId);
  }

  Future<void> _share(GuestOut guest) async {
    final template = await _run(
      guest.id,
      (c) => c.guestShareTemplate(widget.campaignId, guest.id),
      reload: false,
    );
    if (template == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => GuestShareDialog(name: guestName(guest), share: template),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final client = ref.watch(activeClientProvider);
    // The server keeps invite codes from API keys: they are logins.
    final byKey = client?.credentials.usesApiKey ?? false;
    final guests = byKey ? null : ref.watch(campaignGuestsProvider(widget.campaignId));
    return AlertDialog(
      title: const Text('Guests'),
      content: SizedBox(
        width: 480,
        child: byKey
            ? Text(
                'Grimoire only shows invite codes to a signed-in session, not to an API key. '
                'Sign in to this server with your password to manage guests here, or use the '
                'web app.',
                style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'A guest joins this campaign with an invite code instead of an account. '
                    'They see only this campaign.',
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                  ),
                  const SizedBox(height: 12),
                  if (widget.canAdd)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('guest-nickname'),
                            controller: _nickname,
                            maxLength: 100,
                            decoration: const InputDecoration(
                              labelText: 'Nickname',
                              hintText: 'Who is this for?',
                              counterText: '',
                            ),
                            onSubmitted: (_) => _add(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          key: const Key('guest-add'),
                          onPressed: _busy == null ? _add : null,
                          icon: const Icon(Icons.person_add_alt, size: 16),
                          label: const Text('Add guest'),
                        ),
                      ],
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
                  ],
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: AsyncBody(
                      value: guests!,
                      onRetry: () => ref.invalidate(campaignGuestsProvider(widget.campaignId)),
                      data: (all) => all.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No guests yet.',
                                style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              children: [for (final g in all) _row(g, text)],
                            ),
                    ),
                  ),
                ],
              ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }

  Widget _row(GuestOut g, TextTheme text) {
    final busy = _busy != null;
    final name = guestName(g);
    final character = (g.characterName ?? '').trim();
    return Padding(
      key: Key('guest-${g.id}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                if (character.isNotEmpty)
                  Text(
                    'Plays $character',
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
              ],
            ),
          ),
          SelectableText(
            g.guestCode ?? '',
            key: Key('guest-code-${g.id}'),
            style: text.bodyMedium?.copyWith(
              color: GrimoireColors.accentBright,
              letterSpacing: 1.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            key: Key('guest-share-${g.id}'),
            tooltip: 'Share invite',
            onPressed: busy ? null : () => _share(g),
            icon: const Icon(Icons.ios_share, size: 18),
          ),
          IconButton(
            key: Key('guest-regenerate-${g.id}'),
            tooltip: 'New code',
            onPressed: busy ? null : () => _regenerate(g),
            icon: const Icon(Icons.refresh, size: 18),
          ),
          IconButton(
            key: Key('guest-remove-${g.id}'),
            tooltip: 'Remove $name',
            onPressed: busy ? null : () => _remove(g),
            icon: const Icon(Icons.person_remove_outlined, size: 18),
          ),
        ],
      ),
    );
  }
}

/// A guest's invite, ready to copy or email.
class GuestShareDialog extends ConsumerStatefulWidget {
  const GuestShareDialog({super.key, required this.name, required this.share});

  final String name;
  final GuestShareTemplateOut share;

  @override
  ConsumerState<GuestShareDialog> createState() => _GuestShareDialogState();
}

class _GuestShareDialogState extends ConsumerState<GuestShareDialog> {
  String? _copied;
  String? _error;

  Future<void> _copy(String which, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) setState(() => _copied = which);
  }

  Future<void> _email() async {
    final opened = await openLink(ref.read(openUrlProvider), widget.share.mailtoUrl);
    if (!opened && mounted) {
      setState(() => _error = 'No mail app took the message. Copy it and send it yourself.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = widget.share;
    Widget copyButton(String which, String label, String value) => OutlinedButton.icon(
      key: Key('share-copy-$which'),
      onPressed: () => _copy(which, value),
      icon: Icon(_copied == which ? Icons.check : Icons.copy, size: 16),
      label: Text(_copied == which ? 'Copied' : label),
    );
    return AlertDialog(
      title: Text('Invite ${widget.name}'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GrimoireColors.panel,
                border: Border.all(color: GrimoireColors.border),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                s.message,
                key: const Key('share-message'),
                style: text.bodySmall,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Anyone with the code can sign in as ${widget.name}, so send it to them alone.',
              style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                copyButton('message', 'Copy message', s.message),
                copyButton('discord', 'Copy for Discord', s.discordMessage),
                copyButton('link', 'Copy link', s.link),
                OutlinedButton.icon(
                  key: const Key('share-email'),
                  onPressed: _email,
                  icon: const Icon(Icons.mail_outline, size: 16),
                  label: const Text('Email…'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
            ],
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

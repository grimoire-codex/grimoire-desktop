import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import '../widgets/pick_image.dart';
import '../widgets/save_file.dart';
import 'campaign_providers.dart';

/// A character's VTT token in a campaign: a picture apart from their art, for
/// dropping into a virtual tabletop. Mirrors the web's `CharacterToken.tsx`.
///
/// A player's token is on their membership ([memberId]); a personal
/// campaign's owner has none, so theirs is on the campaign ([memberId] null).
/// The token itself can be saved by anyone who sees it; [canEdit] (matching
/// the server) adds one from a file, replaces it or removes it. With no token
/// and no right to add one, nothing shows.
class CharacterToken extends ConsumerStatefulWidget {
  const CharacterToken({
    super.key,
    required this.campaignId,
    required this.memberId,
    required this.name,
    required this.hasToken,
    required this.canEdit,
    this.fromEditor = false,
  });

  final String campaignId;
  final String? memberId;

  /// Who the token is for, to name the saved file and the controls.
  final String name;
  final bool hasToken;
  final bool canEdit;

  /// Made in the web's token editor, which can reopen it until it is replaced.
  final bool fromEditor;

  @override
  ConsumerState<CharacterToken> createState() => _CharacterTokenState();
}

class _CharacterTokenState extends ConsumerState<CharacterToken> {
  bool _busy = false;

  /// Bumped when the token changes, so the new one is fetched past the cache.
  String _version = '';

  String get _key => widget.memberId ?? 'owner';

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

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

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await action(client);
      campaignChanged(ref, widget.campaignId);
      if (mounted) setState(() => _version = '${DateTime.now().millisecondsSinceEpoch}');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    if (widget.hasToken &&
        widget.fromEditor &&
        !await _confirm(
          'Replace ${widget.name}’s token?',
          'This token was made in the token editor, which can reopen it. A picture from a file '
              "can't be reopened there.",
          'Replace',
        )) {
      return;
    }
    final picked = await ref.read(imagePickerProvider)();
    if (picked == null) return;
    if (picked.bytes.length > maxImageBytes) {
      _tell('${picked.filename} is too big for a token: the limit is 5 MB.');
      return;
    }
    await _run(
      (client) => widget.memberId == null
          ? client.uploadCampaignOwnerToken(widget.campaignId, picked)
          : client.uploadCampaignMemberToken(widget.campaignId, widget.memberId!, picked),
    );
  }

  Future<void> _remove() async {
    if (!await _confirm(
      'Remove ${widget.name}’s token?',
      "It's gone from this campaign. A copy you saved stays where you saved it.",
      'Remove',
      danger: true,
    )) {
      return;
    }
    await _run(
      (client) => widget.memberId == null
          ? client.deleteCampaignOwnerToken(widget.campaignId)
          : client.deleteCampaignMemberToken(widget.campaignId, widget.memberId!),
    );
  }

  Future<void> _save() async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    try {
      final bytes = await _load(client);
      final path = await ref.read(saveBytesProvider)(tokenFileName(widget.name, bytes), bytes);
      if (path != null && mounted) _tell('Saved to $path');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    }
  }

  Future<Uint8List> _load(GrimoireClient client) => widget.memberId == null
      ? client.campaignOwnerToken(widget.campaignId, version: _version.isEmpty ? null : _version)
      : client.campaignMemberToken(
          widget.campaignId,
          widget.memberId!,
          version: _version.isEmpty ? null : _version,
        );

  @override
  Widget build(BuildContext context) {
    if (!widget.hasToken && !widget.canEdit) return const SizedBox.shrink();
    final client = ref.watch(activeClientProvider);
    if (!widget.hasToken) {
      return IconButton(
        key: Key('token-add-$_key'),
        tooltip: 'Add a token for ${widget.name}',
        onPressed: _busy ? null : _upload,
        icon: const Icon(Icons.add_circle_outline, size: 20, color: GrimoireColors.textMuted),
      );
    }
    final image = client == null
        ? null
        : GrimoireImage('campaign/${widget.campaignId}/token/$_key/$_version', () => _load(client));
    final disc = Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: GrimoireColors.panel),
      clipBehavior: Clip.antiAlias,
      child: image == null
          ? null
          : Image(
              image: image,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.broken_image_outlined,
                size: 18,
                color: GrimoireColors.textMuted,
              ),
            ),
    );
    return PopupMenuButton<String>(
      key: Key('token-$_key'),
      tooltip: '${widget.name}’s token',
      enabled: !_busy,
      onSelected: (choice) => switch (choice) {
        'save' => _save(),
        'replace' => _upload(),
        _ => _remove(),
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'save', child: Text('Save a copy…')),
        if (widget.canEdit) ...[
          const PopupMenuItem(value: 'replace', child: Text('Replace with a file…')),
          const PopupMenuItem(value: 'remove', child: Text('Remove token')),
        ],
      ],
      child: disc,
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart' show uiSettingsProvider;
import '../library/browse_providers.dart' show onServerProvider;
import '../settings/settings_common.dart' show whenText;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';

// Share links: a public link to one item, for people without an account.
// Mirrors the web's components/share.

/// Whether the signed-in user may make share links on this server right now
/// (never a guest: [canShareLinks] says no to that role).
final canShareProvider = Provider<bool>(
  (ref) =>
      ref.watch(onServerProvider) &&
      canShareLinks(ref.watch(currentUserProvider).value, ref.watch(uiSettingsProvider).value),
);

/// Whose links, or which item's: an item's ([type] and [id]), a user's
/// ([userId], for admins), or with neither the signed-in user's own.
typedef ShareListQuery = ({String? type, String? id, String? userId});

const ownShareLinks = (type: null, id: null, userId: null);

final shareLinksProvider = FutureProvider.autoDispose.family<List<ShareLinkOut>, ShareListQuery>((
  ref,
  q,
) {
  final client = ref.watch(activeClientProvider)!;
  return q.userId != null
      ? client.userShareLinks(q.userId!)
      : client.shareLinks(resourceType: q.type, resourceId: q.id);
});

/// How long a share link's password must be at least.
final sharePasswordMinProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.watch(activeClientProvider)!.authStatus()).shareLinkPasswordMinLength,
);

/// Opens the share dialog for item [id] of [type] (book, map, token, audio).
Future<void> showShareDialog(
  BuildContext context, {
  required String type,
  required String id,
  String? title,
}) => showDialog<void>(
  context: context,
  builder: (_) => ShareLinkDialog(resourceType: type, resourceId: id, title: title),
);

/// The Share button of an item's page. Nothing for anyone who may not share,
/// so there is never a button that only fails.
class ShareButton extends ConsumerWidget {
  const ShareButton({super.key, required this.type, required this.id, this.title});

  final String type;
  final String id;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canShareProvider)) return const SizedBox.shrink();
    return IconButton(
      key: Key('$type-share'),
      tooltip: 'Share link',
      onPressed: () => showShareDialog(context, type: type, id: id, title: title),
      icon: const Icon(Icons.share_outlined),
    );
  }
}

/// Share one item: make a new link, and see, copy, revoke or delete the links
/// already made for it.
class ShareLinkDialog extends ConsumerWidget {
  const ShareLinkDialog({
    super.key,
    required this.resourceType,
    required this.resourceId,
    this.title,
  });

  final String resourceType;
  final String resourceId;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = (type: resourceType, id: resourceId, userId: null);
    return Dialog(
      key: const Key('share-dialog'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          children: [
            Row(
              children: [
                Expanded(child: Text('Share link', style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                  key: const Key('share-close'),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (title case final t? when t.isNotEmpty)
              Text(t, style: const TextStyle(color: GrimoireColors.textMuted)),
            const SizedBox(height: 10),
            const Text(
              'Anyone with a share link can open this item without an account, until it expires '
              'or you revoke it.',
            ),
            const SizedBox(height: 18),
            _CreateForm(resourceType: resourceType, resourceId: resourceId),
            const SizedBox(height: 24),
            const Text(
              'YOUR LINKS FOR THIS ITEM',
              style: TextStyle(fontSize: 12, letterSpacing: 0.8, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 10),
            ShareLinkList(query: query, emptyText: "You haven't shared this yet."),
          ],
        ),
      ),
    );
  }
}

class _CreateForm extends ConsumerStatefulWidget {
  const _CreateForm({required this.resourceType, required this.resourceId});

  final String resourceType;
  final String resourceId;

  @override
  ConsumerState<_CreateForm> createState() => _CreateFormState();
}

class _CreateFormState extends ConsumerState<_CreateForm> {
  final _label = TextEditingController();
  final _password = TextEditingController();
  int? _expiry = defaultShareExpiry;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _problem =>
      sharePasswordProblem(_password.text, ref.read(sharePasswordMinProvider).value ?? 0);

  Future<void> _create() async {
    if (_problem != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(activeClientProvider)!
          .createShareLink(
            resourceType: widget.resourceType,
            resourceId: widget.resourceId,
            label: _label.text.trim(),
            expiresInDays: _expiry,
            password: _password.text,
          );
      _label.clear();
      _password.clear();
      ref.invalidate(shareLinksProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = "Couldn't create the link: ${describeError(e)}");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sharePasswordMinProvider);
    final problem = _problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('share-label'),
                controller: _label,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'e.g. Session 12 handout',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<int?>(
                key: const Key('share-expiry'),
                initialValue: _expiry,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Expires after'),
                items: [
                  for (final c in shareExpiryChoices)
                    DropdownMenuItem(value: c.days, child: Text(c.label)),
                ],
                onChanged: (v) => setState(() => _expiry = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('share-password'),
          controller: _password,
          obscureText: true,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Password (optional)',
            hintText: 'Leave empty for no password',
            counterText: '',
            errorText: problem,
            helperText:
                'People opening the link must enter it. Tools that load the file directly '
                "can't, so leave it empty for VTTs and Discord.",
            helperMaxLines: 3,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('share-create-error'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('share-create'),
          onPressed: _busy || problem != null ? null : _create,
          child: const Text('Create link'),
        ),
      ],
    );
  }
}

/// A list of share links, each with its copy, revoke and delete actions.
/// [showItem] names what each points at (lists spanning many items).
class ShareLinkList extends ConsumerStatefulWidget {
  const ShareLinkList({
    super.key,
    required this.query,
    required this.emptyText,
    this.showItem = false,
  });

  final ShareListQuery query;
  final String emptyText;
  final bool showItem;

  @override
  ConsumerState<ShareLinkList> createState() => _ShareLinkListState();
}

class _ShareLinkListState extends ConsumerState<ShareLinkList> {
  String? _busy;
  String? _confirming;
  String? _copied;
  String? _error;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  Future<void> _copy(String key, String url) async {
    await Clipboard.setData(ClipboardData(text: publicShareUrl(url, _client.baseUrl)));
    if (!mounted) return;
    setState(() => _copied = key);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _copied = null);
    });
  }

  Future<void> _act(ShareLinkOut link, Future<void> Function() call, String failed) async {
    setState(() {
      _busy = link.id;
      _error = null;
    });
    try {
      await call();
      ref.invalidate(shareLinksProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = '$failed: ${describeError(e)}');
    } finally {
      if (mounted) {
        setState(() {
          _busy = null;
          _confirming = null;
        });
      }
    }
  }

  Widget _row(ShareLinkOut link) {
    final revoked = link.state == 'revoked';
    final busy = _busy != null;
    final subtitle = widget.showItem && link.label.isNotEmpty ? link.label : null;
    Widget action(
      String key,
      IconData icon,
      String text,
      VoidCallback? onPressed, {
      bool danger = false,
    }) => TextButton.icon(
      key: Key('share-$key-${link.id}'),
      onPressed: busy ? null : onPressed,
      style: danger ? TextButton.styleFrom(foregroundColor: GrimoireColors.danger) : null,
      icon: Icon(icon, size: 16),
      label: Text(text),
    );
    return Container(
      key: Key('share-link-${link.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 6,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      shareLinkTitle(link, showItem: widget.showItem),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    ShareStateBadge(link.state),
                    if (link.hasPassword)
                      const Tooltip(
                        message: 'Password protected',
                        child: Icon(Icons.lock_outline, size: 14, color: GrimoireColors.textDim),
                      ),
                  ],
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                  ),
                Text(
                  shareLinkFacts(link, showItem: widget.showItem, when: whenText),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 2,
            children: [
              if (canCopyShareLink(link))
                action(
                  'copy',
                  _copied == 'page-${link.id}' ? Icons.check_circle_outline : Icons.link,
                  _copied == 'page-${link.id}' ? 'Copied' : 'Copy link',
                  () => _copy('page-${link.id}', link.url!),
                ),
              if (canCopyShareFile(link))
                Tooltip(
                  message: 'The file itself, for VTTs, OTFBM and Discord',
                  child: action(
                    'copy-file',
                    _copied == 'file-${link.id}'
                        ? Icons.check_circle_outline
                        : Icons.image_outlined,
                    _copied == 'file-${link.id}' ? 'Copied' : 'Copy file URL',
                    () => _copy('file-${link.id}', link.fileUrl!),
                  ),
                ),
              if (!revoked)
                action(
                  'revoke',
                  Icons.block,
                  'Revoke',
                  () => _act(
                    link,
                    () => _client.revokeShareLink(link.id),
                    "Couldn't revoke the link",
                  ),
                  danger: true,
                )
              else if (_confirming == link.id) ...[
                action(
                  'delete-confirm',
                  Icons.delete_forever_outlined,
                  'Delete for good',
                  () => _act(
                    link,
                    () => _client.deleteShareLink(link.id),
                    "Couldn't delete the link",
                  ),
                  danger: true,
                ),
                action(
                  'delete-cancel',
                  Icons.close,
                  'Cancel',
                  () => setState(() => _confirming = null),
                ),
              ] else
                action(
                  'delete',
                  Icons.delete_outline,
                  'Delete',
                  () => setState(() => _confirming = link.id),
                  danger: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AsyncBody<List<ShareLinkOut>>(
    value: ref.watch(shareLinksProvider(widget.query)),
    onRetry: () => ref.invalidate(shareLinksProvider(widget.query)),
    data: (links) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              key: const Key('share-list-error'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
        if (links.isEmpty)
          Text(
            widget.emptyText,
            key: const Key('share-none'),
            style: const TextStyle(color: GrimoireColors.textMuted),
          ),
        for (final link in links) _row(link),
      ],
    ),
  );
}

/// A link's state, with why it does not work as its tooltip.
class ShareStateBadge extends StatelessWidget {
  const ShareStateBadge(this.state, {super.key});

  final String state;

  Color get _tone => switch (state) {
    'active' => GrimoireColors.success,
    'suspended' || 'unavailable' => GrimoireColors.warning,
    'revoked' || 'lost' => GrimoireColors.danger,
    _ => GrimoireColors.textMuted,
  };

  @override
  Widget build(BuildContext context) => Tooltip(
    message: shareStateHints[state] ?? '',
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _tone),
      ),
      child: Text(
        shareStateLabels[state] ?? state,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _tone),
      ),
    ),
  );
}

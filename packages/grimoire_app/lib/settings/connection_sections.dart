import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'api_key_dialog.dart';
import 'server_settings.dart';
import 'settings_common.dart';

final opdsProvider = FutureProvider.autoDispose<OpdsStatusResponse>(
  (ref) => ref.watch(activeClientProvider)!.opds(),
);

/// A personal OPDS feed for e-reader apps: on, its URL, a new URL, off.
class OpdsSection extends ConsumerStatefulWidget {
  const OpdsSection({super.key});

  @override
  ConsumerState<OpdsSection> createState() => _OpdsSectionState();
}

class _OpdsSectionState extends ConsumerState<OpdsSection> {
  String _version = 'v2';
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function(GrimoireClient c) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(activeClientProvider)!);
      ref.invalidate(opdsProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    if (!await confirmAction(
      context,
      title: 'Turn the feed off?',
      message:
          'Its URL stops working at once, and any app using it loses access. Turning it on '
          'again makes a new URL.',
      action: 'Yes, turn it off',
    )) {
      return;
    }
    await _run((c) => c.disableOpds());
  }

  @override
  Widget build(BuildContext context) {
    final opds = ref.watch(opdsProvider);
    return SettingsSection(
      key: const Key('section-opds'),
      title: 'OPDS feed',
      description:
          'Connect e-reader apps (Kavita, Panels, Chunky and others) straight to your library '
          'with a feed URL of your own. A new URL, or turning it off, cuts off apps using the '
          'old one.',
      child: AsyncBody(
        value: opds,
        onRetry: () => ref.invalidate(opdsProvider),
        data: (o) {
          if (!o.opdsEnabled) {
            return const Text(
              'The OPDS feed is turned off on this server.',
              style: TextStyle(color: GrimoireColors.textMuted),
            );
          }
          final urls = {for (final u in o.feedUrls ?? const <OpdsFeedUrl>[]) u.version: u.url};
          final url = urls[_version] ?? o.feedUrl;
          if (o.hasToken != true || url == null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FilledButton(
                  key: const Key('opds-enable'),
                  onPressed: _busy ? null : () => _run((c) => c.regenerateOpds()),
                  child: Text(_busy ? 'Making a URL…' : 'Turn on the OPDS feed'),
                ),
                SettingsError(_error),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (urls.length > 1)
                DropdownButton<String>(
                  key: const Key('opds-version'),
                  value: urls.containsKey(_version) ? _version : urls.keys.first,
                  items: [
                    for (final v in urls.keys)
                      DropdownMenuItem(
                        value: v,
                        child: Text(switch (v) {
                          'v2' => 'v2 - sorted by game system',
                          'v1' => 'v1 - all books (the original)',
                          _ => v,
                        }),
                      ),
                  ],
                  onChanged: (v) => setState(() => _version = v!),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      url,
                      key: const Key('opds-url'),
                      style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
                    ),
                  ),
                  IconButton(
                    key: const Key('opds-copy'),
                    tooltip: 'Copy the feed URL',
                    onPressed: () => copyText(context, url, what: 'Feed URL copied.'),
                    icon: const Icon(Icons.copy, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    key: const Key('opds-regenerate'),
                    onPressed: _busy ? null : () => _run((c) => c.regenerateOpds()),
                    child: const Text('Make a new URL'),
                  ),
                  TextButton(
                    key: const Key('opds-disable'),
                    onPressed: _busy ? null : _disable,
                    child: const Text('Turn off', style: TextStyle(color: GrimoireColors.danger)),
                  ),
                ],
              ),
              SettingsError(_error),
            ],
          );
        },
      ),
    );
  }
}

final apiKeysProvider = FutureProvider.autoDispose.family<List<ApiKeyOut>, bool>(
  (ref, all) => ref.watch(activeClientProvider)!.apiKeys(all: all),
);

final apiKeyPermissionsProvider = FutureProvider.autoDispose<List<ApiKeyPermissionOut>>(
  (ref) => ref.watch(activeClientProvider)!.apiKeyPermissions(),
);

/// API keys: made, edited, given a new secret and revoked. [all] lists every
/// user's, for an admin, who can only revoke them.
class ApiKeysSection extends ConsumerStatefulWidget {
  const ApiKeysSection({super.key, this.all = false});

  final bool all;

  @override
  ConsumerState<ApiKeysSection> createState() => _ApiKeysSectionState();
}

class _ApiKeysSectionState extends ConsumerState<ApiKeysSection> {
  String? _busy;
  String? _error;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _changed() => ref.invalidate(apiKeysProvider);

  Future<void> _edit(List<ApiKeyPermissionOut> permissions, [ApiKeyOut? key]) async {
    final secret = await showDialog<ApiKeyWithSecret>(
      context: context,
      builder: (_) => ApiKeyDialog(permissions: permissions, editing: key),
    );
    _changed();
    if (secret != null && mounted) await _reveal(secret);
  }

  Future<void> _reveal(ApiKeyWithSecret secret) {
    final mcp = ref.read(uiSettingsProvider).value?.mcpEnabled ?? false;
    final server = _client.baseUrl.toString().replaceAll(RegExp(r'/$'), '');
    return showDialog<void>(
      context: context,
      builder: (_) => ApiKeyReveal(secret: secret, server: server, mcp: mcp),
    );
  }

  Future<void> _regenerate(ApiKeyOut key) async {
    if (!await confirmAction(
      context,
      title: 'Regenerate "${key.name}"?',
      message:
          'A new key is issued with the same name and permissions. The current key stops '
          'working at once, so anything using it must be updated.',
      action: 'Regenerate',
    )) {
      return;
    }
    setState(() => _busy = key.id);
    try {
      final secret = await _client.regenerateApiKey(key.id);
      _changed();
      if (mounted) await _reveal(secret);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _revoke(ApiKeyOut key) async {
    if (!await confirmAction(
      context,
      title: 'Revoke "${key.name}"?',
      message: key.kind == 'app'
          ? 'The app is disconnected at once. It will ask to sign in again before it can use '
                'the library.'
          : 'The key is deleted and stops working at once. This can\'t be undone.',
      action: 'Revoke',
    )) {
      return;
    }
    setState(() => _busy = key.id);
    try {
      await _client.revokeApiKey(key.id);
      _changed();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _row(ApiKeyOut k, List<ApiKeyPermissionOut> permissions) {
    final granted = grantedPermissions(k.permissions, permissions);
    final expires = whenText(k.expiresAt);
    final facts = [
      if (widget.all && k.username != null) 'Owner: ${k.username}',
      if (k.kind == 'app' && k.redirectHost != null) 'via ${k.redirectHost}',
      if (whenText(k.createdAt) case final c?) 'Created $c',
      if (whenText(k.lastUsedAt) case final u?) 'Last used $u' else 'Never used',
      k.expired
          ? 'Expired ${expires ?? ''}'.trim()
          : expires == null
          ? 'Never expires'
          : 'Expires $expires',
    ];
    final busy = _busy != null;
    return Container(
      key: Key('key-${k.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: k.expired ? GrimoireColors.danger : GrimoireColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: k.kind == 'app' ? (k.clientName ?? k.name) : k.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: '   ${k.prefix}…',
                        style: const TextStyle(
                          fontFamily: 'Menlo',
                          fontSize: 12,
                          color: GrimoireColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  granted.isEmpty
                      ? 'No permissions'
                      : [
                          for (final g in granted)
                            '${permissionLabel(g.id)}: ${apiKeyLevels[g.level] ?? g.level}',
                        ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                ),
                Text(
                  facts.join(' · '),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          if (!widget.all && k.kind != 'app') ...[
            TextButton(
              key: Key('key-edit-${k.id}'),
              onPressed: busy ? null : () => _edit(permissions, k),
              child: const Text('Edit'),
            ),
            TextButton(
              key: Key('key-regenerate-${k.id}'),
              onPressed: busy ? null : () => _regenerate(k),
              child: const Text('Regenerate'),
            ),
          ],
          TextButton(
            key: Key('key-revoke-${k.id}'),
            onPressed: busy ? null : () => _revoke(k),
            child: const Text('Revoke', style: TextStyle(color: GrimoireColors.danger)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The server never lets a key manage keys, so a keyed app doesn't ask.
    final keyed = ref.watch(usesApiKeyProvider);
    final keys = keyed
        ? const AsyncLoading<List<ApiKeyOut>>()
        : ref.watch(apiKeysProvider(widget.all));
    final permissions = keyed
        ? const AsyncLoading<List<ApiKeyPermissionOut>>()
        : ref.watch(apiKeyPermissionsProvider);
    return SettingsSection(
      key: Key(widget.all ? 'section-all-keys' : 'section-api-keys'),
      title: widget.all ? 'All API keys' : 'API keys',
      description: widget.all
          ? 'Every user\'s API keys. Revoke any that shouldn\'t be in use; each user manages '
                'their own from their settings.'
          : 'Let scripts and apps (a dashboard widget, a command-line tool) use Grimoire as you, '
                'without your password, by sending a key in the X-API-Key header. A key reaches '
                'only the areas you give it, and never more than your own account can.',
      child: keyed
          ? const Text(
              'This app is connected with an API key, which can\'t list or change API keys. '
              'Manage them on the web, or sign in here with your password.',
              key: Key('keys-need-session'),
              style: TextStyle(color: GrimoireColors.textMuted),
            )
          : AsyncBody(
              value: keys,
              onRetry: () => ref.invalidate(apiKeysProvider(widget.all)),
              data: (list) {
                final perms = permissions.value ?? const <ApiKeyPermissionOut>[];
                final own = [
                  for (final k in list)
                    if (k.kind != 'app') k,
                ];
                final apps = [
                  for (final k in list)
                    if (k.kind == 'app') k,
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.all)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FilledButton.icon(
                          key: const Key('key-create'),
                          onPressed: permissions.hasValue ? () => _edit(perms) : null,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Create API key'),
                        ),
                      ),
                    if (own.isEmpty)
                      const Text(
                        'No API keys yet.',
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    for (final k in own) _row(k, perms),
                    if (apps.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text('Connected apps', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        widget.all
                            ? 'Apps people on this server allowed to sign in to their accounts. Revoke '
                                  'one to disconnect it.'
                            : 'Apps you allowed to sign in to your account, such as Claude. Revoke one '
                                  'to disconnect it.',
                        style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                      ),
                      const SizedBox(height: 8),
                      for (final k in apps) _row(k, perms),
                    ],
                    SettingsError(_error),
                  ],
                );
              },
            ),
    );
  }
}

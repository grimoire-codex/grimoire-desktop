import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/open_url.dart';
import 'server_settings.dart';
import 'settings_common.dart';

final addonsProvider = FutureProvider.autoDispose<AddonListResponse>(
  (ref) => ref.watch(activeClientProvider)!.addons(),
);

/// An add-on as a card shows it, installed or not.
class AddonView {
  AddonView.installed(InstalledAddon a)
    : id = a.id,
      name = a.name,
      version = a.version,
      kind = a.kind,
      description = a.description,
      author = a.author,
      authorUrl = a.authorUrl,
      requiresScript = a.requiresScript,
      scriptEnv = a.scriptEnv,
      scriptSha256 = '',
      changelog = a.changelog ?? const [],
      sourceUrl = a.sourceUrl ?? '',
      indexUrl = a.indexUrl ?? '',
      sources = addonSources(a.availableIn),
      installed = true,
      enabled = a.enabled,
      runnable = a.runnable,
      blockedReason = a.blockedReason,
      updateAvailable = a.updateAvailable,
      availableVersion = a.availableVersion;

  AddonView.available(AvailableAddon a)
    : id = a.id,
      name = a.name,
      version = a.version,
      kind = a.kind,
      description = a.description,
      author = a.author,
      authorUrl = a.authorUrl,
      requiresScript = a.requiresScript,
      scriptEnv = a.scriptEnv,
      scriptSha256 = a.scriptSha256,
      changelog = a.changelog ?? const [],
      sourceUrl = a.sourceUrl ?? '',
      indexUrl = a.indexUrl ?? '',
      sources = addonSources(a.availableIn),
      installed = false,
      enabled = false,
      runnable = true,
      blockedReason = '',
      updateAvailable = false,
      availableVersion = '';

  final String id, name, version, kind, description, author, authorUrl;
  final bool requiresScript;
  final List<String>? scriptEnv;
  final String scriptSha256;
  final List<ChangelogEntry> changelog;
  final String sourceUrl, indexUrl;
  final List<String> sources;
  final bool installed, enabled, runnable, updateAvailable;
  final String blockedReason, availableVersion;
}

/// Asks before installing or updating an add-on that runs code or has
/// changes to read: its changelog, and for a script what it may do, with
/// the risk to be acknowledged. Pops true to go ahead.
class AddonInstallDialog extends StatefulWidget {
  const AddonInstallDialog({
    super.key,
    required this.addon,
    required this.updating,
    required this.indexUrl,
    required this.trusted,
    this.scriptEnv,
  });

  final AddonView addon;
  final bool updating;

  /// The source it comes from.
  final String indexUrl;
  final List<String>? trusted;

  /// What the version being installed reads; for an update, the source's.
  final List<String>? scriptEnv;

  @override
  State<AddonInstallDialog> createState() => _AddonInstallDialogState();
}

class _AddonInstallDialogState extends State<AddonInstallDialog> {
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.addon;
    final verified = widget.indexUrl.isEmpty || isTrustedSource(widget.indexUrl, widget.trusted);
    final ready = !a.requiresScript || _understood;
    return AlertDialog(
      key: const Key('addon-dialog'),
      title: Text(widget.updating ? 'Update ${a.name}?' : 'Install ${a.name}?'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (a.author.isNotEmpty)
                Text('by ${a.author}', style: const TextStyle(color: GrimoireColors.textDim)),
              if (a.description.isNotEmpty) ...[const SizedBox(height: 6), Text(a.description)],
              if (a.changelog.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('What\'s new', style: TextStyle(fontWeight: FontWeight.w600)),
                for (final c in a.changelog) ...[
                  const SizedBox(height: 6),
                  Text('v${c.version}', style: const TextStyle(fontWeight: FontWeight.w500)),
                  for (final line in c.changes) Text('• $line'),
                ],
              ],
              if (a.requiresScript) ...[
                const SizedBox(height: 14),
                Container(
                  key: const Key('addon-script-warning'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: GrimoireColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: GrimoireColors.danger.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.updating
                            ? 'This update changes the add-on\'s script. Because the code has '
                                  'changed, it needs your approval again before Grimoire will run '
                                  'it.'
                            : 'This add-on runs Python code on your server as the same user as '
                                  'Grimoire, with network access. It can read and change anything '
                                  'Grimoire can, its database included, so approving it gives it '
                                  'as much power as an admin account. Only install add-ons from '
                                  'sources you trust, and read the script first.',
                      ),
                      if (!verified) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Caution: this add-on comes from a source that isn\'t verified. Be sure '
                          'you trust it before letting scripts run on your server.',
                          key: Key('addon-unverified'),
                          style: TextStyle(color: GrimoireColors.warning),
                        ),
                      ],
                      if (widget.indexUrl.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'From ${sourceName(widget.indexUrl)}',
                          style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                        ),
                      ],
                      if (a.scriptSha256.isNotEmpty)
                        SelectableText(
                          'sha256: ${a.scriptSha256}',
                          style: const TextStyle(fontSize: 11, fontFamily: 'Menlo'),
                        ),
                      const SizedBox(height: 6),
                      Text(scriptEnvText(widget.scriptEnv), key: const Key('addon-script-env')),
                      if (a.sourceUrl.isNotEmpty)
                        TextButton.icon(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => openLink(openUrl, a.sourceUrl),
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('Read the script'),
                        ),
                    ],
                  ),
                ),
                CheckboxListTile(
                  key: const Key('addon-understand'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I understand this add-on runs code on my server with the same power as an '
                    'admin.',
                  ),
                  value: _understood,
                  onChanged: (v) => setState(() => _understood = v ?? false),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('addon-confirm'),
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          child: Text(widget.updating ? 'Update' : 'Install'),
        ),
      ],
    );
  }
}

/// The token sent to a private add-on source. Pops the answer when saved
/// or removed.
class SourceTokenDialog extends ConsumerStatefulWidget {
  const SourceTokenDialog({super.key, required this.url, this.info});

  final String url;
  final SourceCredentialInfo? info;

  @override
  ConsumerState<SourceTokenDialog> createState() => _SourceTokenDialogState();
}

class _SourceTokenDialogState extends ConsumerState<SourceTokenDialog> {
  late final _header = TextEditingController(text: widget.info?.header ?? 'Authorization');
  final _token = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _header.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _run(Future<SourceCredentialsResponse> Function(GrimoireClient c) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final answer = await action(ref.read(activeClientProvider)!);
      if (mounted) Navigator.pop(context, answer);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = refusal(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pinned = widget.info?.envLocked ?? false;
    final token = _token.text.trim();
    return AlertDialog(
      key: const Key('token-dialog'),
      title: Text('Access token for ${sourceName(widget.url)}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'For a private repository. Grimoire sends the token only to files inside this '
              'source, never to other sites, and doesn\'t show it again once saved.',
              style: TextStyle(color: GrimoireColors.textDim),
            ),
            const SizedBox(height: 12),
            if (pinned)
              const Text(
                'This source\'s token is set on the server with ADDON_INDEX_CREDENTIALS and can\'t '
                'be changed here.',
                key: Key('token-pinned'),
              )
            else ...[
              if (widget.info?.unreadable ?? false)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'The saved token can no longer be read because the server\'s SECRET_KEY '
                    'changed. Enter it again.',
                    style: TextStyle(color: GrimoireColors.warning),
                  ),
                ),
              TextField(
                key: const Key('token-value'),
                controller: _token,
                obscureText: true,
                autocorrect: false,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Token',
                  hintText: widget.info != null ? 'Saved - enter a new token to replace it' : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('token-header'),
                controller: _header,
                autocorrect: false,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Header',
                  helperText:
                      'Authorization sends Bearer <token>. Change it if your host wants another '
                      'header, such as PRIVATE-TOKEN.',
                  helperMaxLines: 3,
                ),
              ),
            ],
            SettingsError(_error),
          ],
        ),
      ),
      actions: [
        if (widget.info != null && !pinned)
          TextButton(
            key: const Key('token-remove'),
            onPressed: _busy ? null : () => _run((c) => c.clearSourceCredential(widget.url)),
            child: const Text('Remove token', style: TextStyle(color: GrimoireColors.danger)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(pinned ? 'Close' : 'Cancel'),
        ),
        if (!pinned)
          FilledButton(
            key: const Key('token-save'),
            onPressed: _busy || token.isEmpty
                ? null
                : () => _run(
                    (c) => c.setSourceCredential(
                      widget.url,
                      token,
                      header: _header.text.trim().isEmpty ? null : _header.text.trim(),
                    ),
                  ),
            child: const Text('Save token'),
          ),
      ],
    );
  }
}

/// Community add-ons: metadata scrapers and character importers, the
/// sources they come from, and whether add-ons may run code.
class AddonsSection extends ConsumerStatefulWidget {
  const AddonsSection({super.key});

  @override
  ConsumerState<AddonsSection> createState() => _AddonsSectionState();
}

class _AddonsSectionState extends ConsumerState<AddonsSection> {
  final _newSource = TextEditingController();
  bool _busy = false;

  /// The last outcome and where it is shown: `shared`, `metadata` or `importers`.
  ({String scope, String? notice, String? error})? _status;
  String? _sourceError;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void dispose() {
    _newSource.dispose();
    super.dispose();
  }

  String _scopeOf(AddonView a) => isImporter(a.kind) ? 'importers' : 'metadata';

  Future<void> _run(
    Future<String?> Function(GrimoireClient c) action, {
    String scope = 'shared',
    bool sources = false,
  }) async {
    setState(() {
      _busy = true;
      _status = null;
      _sourceError = null;
    });
    try {
      final notice = await action(_client);
      if (mounted && notice != null) {
        setState(() => _status = (scope: scope, notice: notice, error: null));
      }
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          if (sources) {
            _sourceError = refusal(e);
          } else {
            _status = (scope: scope, notice: null, error: refusal(e));
          }
        });
      }
    } finally {
      ref.invalidate(addonsProvider);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _run((c) async {
    final r = await c.refreshAddons();
    final failed = [
      for (final e in r.errors ?? const <Map<String, Object?>>[]) '${e['url']}: ${e['error']}',
    ];
    return ['Add-on index refreshed.', ...failed].join(' ');
  });

  Future<void> _install(AddonView a, {required bool updating, String? from}) async {
    final indexUrl = from ?? a.indexUrl;
    var approve = false;
    // Code, or a changelog to read, is asked about first; a plain one goes in.
    if (a.requiresScript || a.changelog.isNotEmpty) {
      final data = ref.read(addonsProvider).value;
      // Consent is to what the version being installed reads: the source's.
      final listed = data?.available
          .where((x) => x.id == a.id && (indexUrl.isEmpty || x.indexUrl == indexUrl))
          .firstOrNull;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AddonInstallDialog(
          addon: a,
          updating: updating,
          indexUrl: indexUrl,
          trusted: data?.trustedIndexUrls,
          scriptEnv: updating ? listed?.scriptEnv : a.scriptEnv,
        ),
      );
      if (ok != true) return;
      approve = a.requiresScript;
    }
    await _run((c) async {
      await c.installAddon(a.id, approveScript: approve, indexUrl: indexUrl);
      return updating ? 'Updated ${a.name}.' : 'Installed ${a.name}.';
    }, scope: _scopeOf(a));
  }

  Future<void> _remove(AddonView a) async {
    if (!await confirmAction(
      context,
      title: 'Remove ${a.name}?',
      message: 'It stops being offered when fetching metadata or importing characters.',
      action: 'Remove',
    )) {
      return;
    }
    await _run((c) async {
      await c.removeAddon(a.id);
      return 'Removed ${a.name}.';
    }, scope: _scopeOf(a));
  }

  Future<void> _saveSources(List<String> urls) => _run((c) async {
    await c.saveAddonSettings(AddonSettingsUpdate(indexUrls: urls));
    return null;
  }, sources: true);

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  );

  Widget _sourcePill(String url, List<String>? trusted) {
    final verified = isTrustedSource(url, trusted);
    return Tooltip(
      message: verified ? 'Verified source' : 'From $url',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (verified) ...[
            const Icon(Icons.verified_outlined, size: 13, color: GrimoireColors.accent),
            const SizedBox(width: 3),
          ],
          Text(
            sourceName(url),
            style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
          ),
        ],
      ),
    );
  }

  /// Picks which source to install or update from, when there are several.
  Widget _fromMenu(AddonView a, List<String>? trusted, {required bool updating}) =>
      PopupMenuButton<String>(
        key: Key('addon-from-${a.id}'),
        tooltip: updating ? 'Update from a particular source' : 'Install from a particular source',
        enabled: !_busy,
        icon: const Icon(Icons.more_vert, size: 18),
        itemBuilder: (_) => [
          for (final url in a.sources)
            PopupMenuItem(
              value: url,
              child: Row(
                children: [
                  Flexible(child: Text(sourceName(url), overflow: TextOverflow.ellipsis)),
                  if (isTrustedSource(url, trusted)) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.verified_outlined, size: 14, color: GrimoireColors.accent),
                  ],
                ],
              ),
            ),
        ],
        onSelected: (url) => _install(a, updating: updating, from: url),
      );

  Widget _card(AddonView a, List<String>? trusted) => Container(
    key: Key('addon-${a.id}'),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('v${a.version}', style: const TextStyle(color: GrimoireColors.textMuted)),
                  if (a.indexUrl.isNotEmpty) _sourcePill(a.indexUrl, trusted),
                  if (a.installed && a.updateAvailable)
                    _badge('v${a.availableVersion} available', GrimoireColors.accent),
                  if (!a.installed && a.requiresScript) _badge('Runs code', GrimoireColors.warning),
                ],
              ),
              if (a.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(a.description, style: const TextStyle(color: GrimoireColors.textDim)),
                ),
              if (a.author.isNotEmpty)
                Text(
                  'by ${a.author}',
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              if (a.installed && a.requiresScript && (a.scriptEnv?.isNotEmpty ?? false))
                Text(
                  scriptEnvText(a.scriptEnv),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              if (a.installed && !a.runnable && a.blockedReason.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    a.blockedReason,
                    key: Key('addon-blocked-${a.id}'),
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.warning),
                  ),
                ),
            ],
          ),
        ),
        if (a.installed) ...[
          if (a.updateAvailable)
            TextButton(
              key: Key('addon-update-${a.id}'),
              onPressed: _busy ? null : () => _install(a, updating: true),
              child: const Text('Update'),
            ),
          if (a.updateAvailable && a.sources.length > 1) _fromMenu(a, trusted, updating: true),
          Tooltip(
            message: a.enabled ? 'Turn ${a.name} off' : 'Turn ${a.name} on',
            child: Switch(
              key: Key('addon-enabled-${a.id}'),
              value: a.enabled,
              onChanged: _busy
                  ? null
                  : (on) => _run((c) async {
                      await c.setAddonEnabled(a.id, on);
                      return null;
                    }, scope: _scopeOf(a)),
            ),
          ),
          IconButton(
            key: Key('addon-remove-${a.id}'),
            tooltip: 'Remove ${a.name}',
            onPressed: _busy ? null : () => _remove(a),
            icon: const Icon(Icons.delete_outline, size: 19),
          ),
        ] else ...[
          FilledButton(
            key: Key('addon-install-${a.id}'),
            onPressed: _busy ? null : () => _install(a, updating: false),
            child: const Text('Install'),
          ),
          if (a.sources.length > 1) _fromMenu(a, trusted, updating: false),
        ],
      ],
    ),
  );

  Widget _statusLine(String scope) {
    final s = _status;
    if (s == null || s.scope != scope) return const SizedBox.shrink();
    return Padding(
      key: Key('addon-status-$scope'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        s.error ?? s.notice ?? '',
        style: TextStyle(color: s.error != null ? GrimoireColors.danger : GrimoireColors.success),
      ),
    );
  }

  Widget _group(
    String scope,
    String title,
    String description,
    List<AddonView> installed,
    List<AddonView> available,
    List<String>? trusted,
  ) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text(description, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
        const SizedBox(height: 8),
        _statusLine(scope),
        const Text('Installed', style: TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        if (installed.isEmpty)
          const Text('None installed yet.', style: TextStyle(color: GrimoireColors.textMuted)),
        for (final a in installed) _card(a, trusted),
        const SizedBox(height: 10),
        const Text('Available', style: TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        if (available.isEmpty)
          const Text(
            'Nothing new in the sources. Try refreshing.',
            style: TextStyle(color: GrimoireColors.textMuted),
          ),
        for (final a in available) _card(a, trusted),
      ],
    ),
  );

  Widget _sourceRow(String url, int i, AddonListResponse data, List<String> urls) {
    final info = data.sourceCredentials?[url];
    final verified = isTrustedSource(url, data.trustedIndexUrls);
    return Container(
      key: Key('source-$i'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(sourceName(url), style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (verified)
                      const Tooltip(
                        message: 'Verified source',
                        child: Icon(
                          Icons.verified_outlined,
                          size: 15,
                          color: GrimoireColors.accent,
                        ),
                      ),
                    if (info != null)
                      _badge(
                        info.unreadable ? 'Token needs entering again' : 'Private',
                        info.unreadable ? GrimoireColors.warning : GrimoireColors.textMuted,
                      ),
                    Text(
                      [for (final c in sourceContents(url, data)) sourceContentNames[c] ?? c]
                          .join(' · '),
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                  ],
                ),
                SelectableText(
                  url,
                  style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('source-token-$i'),
            tooltip: 'Access token',
            onPressed: _busy
                ? null
                : () async {
                    final saved = await showDialog<SourceCredentialsResponse>(
                      context: context,
                      builder: (_) => SourceTokenDialog(url: url, info: info),
                    );
                    if (saved != null) ref.invalidate(addonsProvider);
                  },
            icon: const Icon(Icons.key_outlined, size: 18),
          ),
          IconButton(
            key: Key('source-remove-$i'),
            tooltip: 'Remove this source',
            onPressed: _busy
                ? null
                : () async {
                    if (await confirmAction(
                      context,
                      title: 'Remove this source?',
                      message:
                          'Grimoire stops looking for add-ons in ${sourceName(url)}. Add-ons '
                          'already installed from it stay.',
                      action: 'Remove',
                    )) {
                      await _saveSources([...urls]..removeAt(i));
                    }
                  },
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _sources(AddonListResponse data) {
    final urls = data.indexUrls ?? [if (data.indexUrl case final u? when u.isNotEmpty) u];
    final custom = urls.length != 1 || urls.first != data.defaultIndexUrl;
    return ExpansionTile(
      key: const Key('addon-sources'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: const Text('Add-on sources'),
      subtitle: Text(
        custom
            ? 'Using ${urls.length} ${urls.length == 1 ? 'source' : 'sources'}'
            : 'Using the community add-on index',
        style: const TextStyle(fontSize: 12),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Where Grimoire looks for add-ons, themes, note templates and character sheets.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 8),
        for (final (i, url) in urls.indexed) _sourceRow(url, i, data, urls),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('source-new'),
                controller: _newSource,
                autocorrect: false,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Add an index address (https://…/index.json or index.yaml)',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('source-add'),
              onPressed: _busy || _newSource.text.trim().isEmpty
                  ? null
                  : () async {
                      await _saveSources([...urls, _newSource.text.trim()]);
                      if (_sourceError == null) _newSource.clear();
                    },
              child: const Text('Add'),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const Key('source-reset'),
              onPressed: _busy || !custom
                  ? null
                  : () async {
                      if (await confirmAction(
                        context,
                        title: 'Go back to the community index?',
                        message: 'Every other source is removed from the list.',
                        action: 'Reset',
                        danger: false,
                      )) {
                        await _saveSources([data.defaultIndexUrl]);
                      }
                    },
              child: const Text('Reset'),
            ),
          ],
        ),
        if (_sourceError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _sourceError!,
              key: const Key('source-error'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-addons'),
    title: 'Community add-ons',
    description:
        'Metadata scrapers and character importers contributed by the community, from the '
        'sources below.',
    child: AsyncBody(
      value: ref.watch(addonsProvider),
      onRetry: () => ref.invalidate(addonsProvider),
      data: (data) {
        final trusted = data.trustedIndexUrls;
        final installed = [for (final a in data.installed) AddonView.installed(a)];
        final ids = <String>{for (final a in installed) a.id};
        // Each once: one offered by several sources picks its source from a menu.
        final available = [
          for (final a in data.available)
            if (ids.add(a.id)) AddonView.available(a),
        ];
        final pending = installed.where((a) => a.updateAvailable).length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('addons-refresh'),
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh'),
                ),
                if (pending > 0)
                  FilledButton.icon(
                    key: const Key('addons-update-all'),
                    onPressed: _busy
                        ? null
                        : () => _run((c) async => updateAllSummary(await c.updateAllAddons())),
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    label: Text('Update all ($pending)'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _statusLine('shared'),
            SwitchListTile(
              key: const Key('addons-scripts'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Allow add-on scripts'),
              subtitle: const Text(
                'Off by default. Even when on, each add-on that runs code must also be approved '
                'when you install it.',
              ),
              value: data.allowScripts,
              onChanged: _busy
                  ? null
                  : (on) => _run((c) async {
                      await c.saveAddonSettings(AddonSettingsUpdate(allowScripts: on));
                      return null;
                    }),
            ),
            _sources(data),
            _group(
              'metadata',
              'Metadata scrapers',
              'Fill in game system and book details from other sources.',
              [
                for (final a in installed)
                  if (!isImporter(a.kind)) a,
              ],
              [
                for (final a in available)
                  if (!isImporter(a.kind)) a,
              ],
              trusted,
            ),
            _group(
              'importers',
              'Character importers',
              'Read characters from other tools - character builders and their export files - '
                  'for Characters → Import.',
              [
                for (final a in installed)
                  if (isImporter(a.kind)) a,
              ],
              [
                for (final a in available)
                  if (isImporter(a.kind)) a,
              ],
              trusted,
            ),
          ],
        );
      },
    ),
  );
}

final contentPacksProvider = FutureProvider.autoDispose<List<PackSummary>>(
  (ref) => ref.watch(activeClientProvider)!.contentPacks(),
);

/// The character content packs installed on the server: classes, spells,
/// items. Uninstalling one takes it away for everyone.
class ContentPacksSection extends ConsumerStatefulWidget {
  const ContentPacksSection({super.key});

  @override
  ConsumerState<ContentPacksSection> createState() => _ContentPacksSectionState();
}

class _ContentPacksSectionState extends ConsumerState<ContentPacksSection> {
  bool _busy = false;
  String? _error;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _client.reloadContentPacks();
      ref.invalidate(contentPacksProvider);
      if (mounted) settingsTell(context, 'Content packs read again.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = refusal(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall(PackSummary p) async {
    if (!await confirmAction(
      context,
      title: 'Uninstall content pack?',
      message:
          'Uninstall "${p.name}" from this server? Characters keep their references and show '
          'them as not installed until it comes back. Rulesets that imported it keep their own '
          'copy.',
      action: 'Uninstall',
    )) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _client.uninstallContentPack(p.packId);
      ref.invalidate(contentPacksProvider);
      if (mounted) settingsTell(context, 'Uninstalled ${p.name}.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not uninstalled - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(PackSummary p) => Container(
    key: Key('pack-${p.packId}'),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                'v${p.version} · ${p.schemaId} · '
                '${p.entryCount == 1 ? '1 entry' : '${p.entryCount} entries'}',
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
              if (p.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(p.description, style: const TextStyle(color: GrimoireColors.textDim)),
                ),
              if (p.attribution.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        p.attribution,
                        style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                      ),
                      if (p.licenseUrl.isNotEmpty)
                        TextButton(
                          onPressed: () => openLink(ref.read(openUrlProvider), p.licenseUrl),
                          child: Text(p.license.isEmpty ? 'Licence' : p.license),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          key: Key('pack-uninstall-${p.packId}'),
          tooltip: 'Uninstall ${p.name}',
          onPressed: _busy ? null : () => _uninstall(p),
          icon: const Icon(Icons.delete_outline, size: 19),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-content-packs'),
    title: 'Content packs',
    description:
        'Character content installed on the server - classes, spells, items. A pack is added by '
        'putting its folder in the character-content folder of the data directory; read them '
        'again after adding or changing one.',
    child: AsyncBody(
      value: ref.watch(contentPacksProvider),
      onRetry: () => ref.invalidate(contentPacksProvider),
      data: (packs) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            key: const Key('packs-reload'),
            onPressed: _busy ? null : _reload,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Read packs again'),
          ),
          const SizedBox(height: 10),
          if (packs.isEmpty)
            const Text(
              'No content packs installed.',
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          for (final p in packs) _row(p),
          SettingsError(_error),
        ],
      ),
    ),
  );
}

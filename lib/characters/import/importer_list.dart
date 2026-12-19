import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../widgets/async_body.dart';

/// The import dialog's importers: the ones this user can run, then the ones
/// the catalogue offers that they do not have yet.
///
/// What a missing importer offers depends on who is asking, which the server
/// works out (`install_as`): a file-only importer anyone may install for
/// themselves; an admin installs the rest for everyone, here or - for one that
/// runs a script and needs consent - in Grimoire's settings; anyone else is
/// told to ask.
class ImporterList extends StatefulWidget {
  const ImporterList({
    super.key,
    required this.client,
    required this.listing,
    required this.onChanged,
  });

  final GrimoireClient client;

  /// Null while the listing loads.
  final ImporterListResponse? listing;

  final Future<void> Function() onChanged;

  @override
  State<ImporterList> createState() => _ImporterListState();
}

class _ImporterListState extends State<ImporterList> {
  /// Whether the installed list is open, kept while the app runs.
  static bool _openBefore = false;

  late bool _open = _openBefore;
  String _working = '';
  String? _error;

  @override
  void didUpdateWidget(ImporterList old) {
    super.didUpdateWidget(old);
    // One of your own importers with an update waiting: show its button.
    if (!_open && _updateWaiting) setState(() => _open = true);
  }

  @override
  void initState() {
    super.initState();
    if (_updateWaiting) _open = true;
  }

  bool get _updateWaiting {
    final l = widget.listing;
    return l != null &&
        l.downloadsEnabled &&
        l.importers.any((i) => i.scope == 'user' && i.availableVersion.isNotEmpty);
  }

  Future<void> _act(String id, Future<void> Function() request) async {
    setState(() {
      _working = id;
      _error = null;
    });
    try {
      await request();
      await widget.onChanged();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _working = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    if (listing == null) {
      return const Center(
        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final text = Theme.of(context).textTheme;
    final label = text.labelLarge?.copyWith(color: GrimoireColors.textDim);
    final help = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final importers = listing.importers;
    final available = listing.available ?? const <AvailableImporter>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
          const SizedBox(height: 8),
        ],
        if (importers.isEmpty) ...[
          Text('Installed importers', style: label),
          const SizedBox(height: 4),
          Text(
            "None installed yet, so only Grimoire's own character files can be imported.",
            style: help,
          ),
        ] else ...[
          InkWell(
            key: const Key('importers-toggle'),
            onTap: () => setState(() => _open = _openBefore = !_open),
            child: Row(
              children: [
                Icon(_open ? Icons.expand_more : Icons.chevron_right, size: 18),
                const SizedBox(width: 4),
                Text('Installed importers (${importers.length})', style: label),
              ],
            ),
          ),
          if (_open) ...[
            const SizedBox(height: 8),
            for (final i in importers)
              _InstalledImporter(
                importer: i,
                downloads: listing.downloadsEnabled,
                working: _working.isNotEmpty,
                onUpdate: () => _act(i.id, () => widget.client.installCharacterImporter(i.id)),
                onRemove: () => _act(i.id, () => widget.client.removeCharacterImporter(i.id)),
              ),
          ],
        ],
        if (available.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('More importers', style: label),
          if (!listing.downloadsEnabled) ...[
            const SizedBox(height: 4),
            Text('Installing importers is turned off on this server.', style: help),
          ],
          const SizedBox(height: 8),
          for (final item in available)
            _Card(
              child: Row(
                children: [
                  Icon(Icons.extension_outlined, size: 18, color: GrimoireColors.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: text.titleSmall),
                        Text(
                          [
                            if (item.version.isNotEmpty) 'v${item.version}',
                            if (item.sheet.isNotEmpty)
                              'builds on ${item.sheetName.isEmpty ? item.sheet : item.sheetName}',
                          ].join(' · '),
                          style: help,
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(item.description, style: help),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (_working == item.id)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (listing.downloadsEnabled)
                    _offer(item, help),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _offer(AvailableImporter item, TextStyle? help) => switch (item.installAs) {
    'admin' => Text('Ask an admin to install this', style: help),
    'settings' => Text("Install in Grimoire's Settings → Add-ons", style: help),
    _ => FilledButton.tonalIcon(
      key: Key('install-${item.id}'),
      onPressed: _working.isNotEmpty
          ? null
          : () => _act(
              item.id,
              () => item.installAs == 'server'
                  ? widget.client.installAddon(item.id, indexUrl: item.indexUrl)
                  : widget.client.installCharacterImporter(item.id),
            ),
      icon: const Icon(Icons.download, size: 16),
      label: Text(item.installAs == 'server' ? 'Install for everyone' : 'Install'),
    ),
  };
}

/// One installed importer: its name and what it reads, with the rest - what
/// it is, who made the source, an example of the links it takes, its website
/// - a click away.
class _InstalledImporter extends StatefulWidget {
  const _InstalledImporter({
    required this.importer,
    required this.downloads,
    required this.working,
    required this.onUpdate,
    required this.onRemove,
  });

  final ImporterSummary importer;
  final bool downloads;
  final bool working;
  final VoidCallback onUpdate;
  final VoidCallback onRemove;

  @override
  State<_InstalledImporter> createState() => _InstalledImporterState();
}

class _InstalledImporterState extends State<_InstalledImporter> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final i = widget.importer;
    final text = Theme.of(context).textTheme;
    final help = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final example = i.acceptsUrl ? safeLink(i.urlHint) : null;
    final website = safeLink(i.homepage);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: Key('importer-${i.id}'),
                  onTap: () => setState(() => _open = !_open),
                  child: Row(
                    children: [
                      Icon(_open ? Icons.expand_more : Icons.chevron_right, size: 16),
                      const SizedBox(width: 4),
                      Icon(Icons.extension_outlined, size: 18, color: GrimoireColors.textMuted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(i.name, style: text.titleSmall),
                            Text(
                              importerSummary(i),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: help,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i.scope == 'user') ...[
                if (i.availableVersion.isNotEmpty && widget.downloads)
                  TextButton.icon(
                    key: Key('update-${i.id}'),
                    onPressed: widget.working ? null : widget.onUpdate,
                    icon: const Icon(Icons.arrow_upward, size: 14),
                    label: Text('Update to v${i.availableVersion}'),
                  ),
                IconButton(
                  key: Key('remove-${i.id}'),
                  tooltip: 'Remove ${i.name}',
                  iconSize: 18,
                  onPressed: widget.working ? null : widget.onRemove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 0, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (i.description.isNotEmpty) Text(i.description, style: help),
                  if (i.attribution.isNotEmpty)
                    Text(i.attribution, style: help?.copyWith(fontStyle: FontStyle.italic)),
                  if (example != null) _Link(label: 'Example link:', url: example),
                  if (website != null) _Link(label: 'Website:', url: website),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(
        spacing: 4,
        children: [
          Text(label, style: style?.copyWith(color: GrimoireColors.textMuted)),
          InkWell(
            onTap: () => launchUrl(Uri.parse(url)),
            child: Text(url, style: style?.copyWith(color: GrimoireColors.accent)),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );
}

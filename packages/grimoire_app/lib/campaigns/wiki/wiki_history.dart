import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import '../campaign_format.dart';
import 'campaign_icons.dart';
import 'wiki_providers.dart';

String _when(String? iso) {
  final at = DateTime.tryParse(iso ?? '');
  return at == null ? '' : formatDateTime(at.toLocal());
}

/// A note's earlier versions: who changed it and when, each one's text or
/// what has changed since, and restoring one.
class WikiHistoryDialog extends ConsumerStatefulWidget {
  const WikiHistoryDialog({super.key, required this.campaignId, required this.page});

  final String campaignId;
  final WikiPageDetailOut page;

  @override
  ConsumerState<WikiHistoryDialog> createState() => _WikiHistoryDialogState();
}

class _WikiHistoryDialogState extends ConsumerState<WikiHistoryDialog> {
  String? _selected;
  bool _changes = true;
  bool _restoring = false;
  String? _error;

  WikiPageKey get _key => (campaignId: widget.campaignId, pageId: widget.page.id);

  Future<void> _restore(WikiRevisionSummaryOut r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          'Restore the version from ${_when(r.updatedAt)}? '
          'The page as it is now stays in its history.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _restoring = true;
      _error = null;
    });
    try {
      await ref
          .read(activeClientProvider)!
          .restoreWikiRevision(widget.campaignId, widget.page.id, r.id);
      if (!mounted) return;
      wikiChanged(ref, widget.campaignId, pageId: widget.page.id);
      Navigator.pop(context, true);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _restoring = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(wikiHistoryProvider(_key));
    return Dialog(
      key: const Key('history-dialog'),
      insetPadding: const EdgeInsets.all(40),
      child: SizedBox(
        width: 900,
        height: 600,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.history, size: 18, color: GrimoireColors.textDim),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'History of "${widget.page.title}"',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: AsyncBody(
                value: history,
                onRetry: () => ref.invalidate(wikiHistoryProvider(_key)),
                data: (h) {
                  if (h.revisions.isEmpty) {
                    return const Center(
                      child: Text(
                        'This page has no earlier versions yet.',
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    );
                  }
                  final selected =
                      h.revisions.where((r) => r.id == _selected).firstOrNull ??
                      h.revisions.where((r) => !r.isCurrent).firstOrNull ??
                      h.revisions.first;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 260,
                        child: ListView(
                          children: [
                            for (final r in h.revisions)
                              ListTile(
                                key: Key('revision-${r.id}'),
                                dense: true,
                                selected: r.id == selected.id,
                                selectedTileColor: GrimoireColors.card,
                                title: Text(_when(r.updatedAt) + (r.isCurrent ? ' (current)' : '')),
                                subtitle: Text(r.editedByName ?? 'Unknown editor'),
                                onTap: () => setState(() => _selected = r.id),
                              ),
                          ],
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: _detail(h, selected)),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(WikiHistoryOut h, WikiRevisionSummaryOut selected) {
    final revision = ref.watch(
      wikiRevisionProvider((
        campaignId: widget.campaignId,
        pageId: widget.page.id,
        revisionId: selected.id,
      )),
    );
    return AsyncBody(
      value: revision,
      onRetry: () => ref.invalidate(wikiRevisionProvider),
      data: (r) {
        final now = widget.page.body ?? '';
        final diff = _changes ? diffLines(r.body, now) : null;
        const mono = TextStyle(
          fontFamily: 'Menlo',
          fontFamilyFallback: ['Courier New', 'monospace'],
          fontSize: 13,
        );
        Widget body;
        if (!_changes) {
          body = SelectableText(r.body.isEmpty ? '(empty)' : r.body, style: mono);
        } else if (selected.isCurrent || r.body == now) {
          body = const Text(
            'This version reads the same as the page does now.',
            style: TextStyle(color: GrimoireColors.textMuted),
          );
        } else if (diff == null) {
          body = const Text(
            'These versions are too long to compare. Switch to Full text to read this one.',
            style: TextStyle(color: GrimoireColors.textMuted),
          );
        } else {
          body = Column(
            key: const Key('history-diff'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Lines marked − are in this version but not on the page now; '
                  'lines marked + were added since.',
                  style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ),
              for (final line in diff)
                Container(
                  decoration: BoxDecoration(
                    color: switch (line.kind) {
                      DiffKind.add => const Color(0x245AA469),
                      DiffKind.remove => GrimoireColors.danger.withValues(alpha: 0.14),
                      DiffKind.same => null,
                    },
                    border: Border(
                      left: BorderSide(
                        width: 3,
                        color: switch (line.kind) {
                          DiffKind.add => iconColorPresets['green']!,
                          DiffKind.remove => GrimoireColors.danger,
                          DiffKind.same => Colors.transparent,
                        },
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    '${switch (line.kind) {
                      DiffKind.add => '+ ',
                      DiffKind.remove => '− ',
                      DiffKind.same => '  ',
                    }}${line.text}',
                    style: mono,
                  ),
                ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('Changes')),
                    ButtonSegment(value: false, label: Text('Full text')),
                  ],
                  selected: {_changes},
                  onSelectionChanged: (s) => setState(() => _changes = s.first),
                ),
                if (h.canRestore && !selected.isCurrent)
                  FilledButton.icon(
                    key: const Key('history-restore'),
                    onPressed: _restoring ? null : () => _restore(selected),
                    icon: const Icon(Icons.restore, size: 18),
                    label: const Text('Restore this version'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (r.title != widget.page.title)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Title in this version: ${r.title}'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
              ),
            body,
          ],
        );
      },
    );
  }
}

/// The wiki's deleted notes, kept for 30 days: restore one, or delete it for good.
class WikiTrashDialog extends ConsumerStatefulWidget {
  const WikiTrashDialog({super.key, required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<WikiTrashDialog> createState() => _WikiTrashDialogState();
}

class _WikiTrashDialogState extends ConsumerState<WikiTrashDialog> {
  String? _busy;
  String? _error;

  Future<void> _run(String id, Future<void> Function(GrimoireClient c) action) async {
    setState(() {
      _busy = id;
      _error = null;
    });
    try {
      await action(ref.read(activeClientProvider)!);
      wikiChanged(ref, widget.campaignId);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _purge(WikiTrashItemOut item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text('Delete "${item.title}" for good? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete forever', style: TextStyle(color: GrimoireColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) await _run(item.id, (c) => c.purgeWikiTrash(widget.campaignId, item.id));
  }

  @override
  Widget build(BuildContext context) {
    final trash = ref.watch(wikiTrashProvider(widget.campaignId));
    return AlertDialog(
      key: const Key('trash-dialog'),
      title: const Text('Trash'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Deleted pages stay here for 30 days. Whoever could delete a page can put it back '
              'or delete it for good.',
              style: TextStyle(fontSize: 13, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 10),
            if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
            Expanded(
              child: AsyncBody(
                value: trash,
                onRetry: () => ref.invalidate(wikiTrashProvider(widget.campaignId)),
                data: (items) => items.isEmpty
                    ? const Center(
                        child: Text(
                          'The trash is empty.',
                          style: TextStyle(color: GrimoireColors.textMuted),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final item in items)
                            ListTile(
                              key: Key('trash-${item.id}'),
                              leading: CampaignIcon(
                                item.icon,
                                color: item.iconColor,
                                fallback: item.pageType == 'map'
                                    ? Icons.map_outlined
                                    : Icons.description_outlined,
                              ),
                              title: Text(item.title),
                              subtitle: Text(
                                [
                                  item.deletedByName != null
                                      ? 'Deleted by ${item.deletedByName}, ${_when(item.deletedAt)}'
                                      : 'Deleted ${_when(item.deletedAt)}',
                                  if (item.expiresAt != null)
                                    'gone for good ${_when(item.expiresAt)}',
                                ].join(' · '),
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (item.canRestore)
                                    TextButton(
                                      key: Key('trash-restore-${item.id}'),
                                      onPressed: _busy == null
                                          ? () => _run(
                                              item.id,
                                              (c) => c.restoreWikiTrash(widget.campaignId, item.id),
                                            )
                                          : null,
                                      child: const Text('Restore'),
                                    ),
                                  if (item.canPurge)
                                    IconButton(
                                      key: Key('trash-purge-${item.id}'),
                                      tooltip: 'Delete forever',
                                      onPressed: _busy == null ? () => _purge(item) : null,
                                      icon: const Icon(
                                        Icons.delete_forever_outlined,
                                        color: GrimoireColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

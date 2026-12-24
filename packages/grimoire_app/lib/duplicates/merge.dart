import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

// Merging copies into one: what a merge will do (from its dry run), the dialog
// for a handful of copies, and the one for every group of identical files.
// Mirrors the web's components/duplicates.

/// The most copies merged at once: the keeper and the server's limit of 20.
const maxMergeSelection = 21;

/// What a merge or link came to: [removedIds] no longer stand on their own.
typedef MergeOutcome = ({String action, String keepId, List<String> removedIds});

/// Why [count] picked items can't be merged yet, or null when they can.
String? mergeSelectionProblem(int count) {
  if (count < 2) return 'Select two or more copies of the same item to merge them.';
  if (count > maxMergeSelection) {
    return 'Select at most $maxMergeSelection copies to merge at once.';
  }
  return null;
}

/// A merge's dry run in words: what moves, what is filled in, what leaves the disk.
class MergeSummaryView extends StatelessWidget {
  const MergeSummaryView({super.key, required this.results});

  final List<MergeResult> results;

  @override
  Widget build(BuildContext context) {
    final lines = mergeSummary(results);
    Color tone(String t) => switch (t) {
      'danger' => GrimoireColors.danger,
      'warning' => GrimoireColors.warning,
      _ => GrimoireColors.textDim,
    };
    return Column(
      key: const Key('merge-summary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (l.tone == 'warning')
                      const Padding(
                        padding: EdgeInsets.only(right: 6, top: 1),
                        child: Icon(Icons.warning_amber, size: 16, color: GrimoireColors.warning),
                      ),
                    Expanded(
                      child: Text(l.text, style: TextStyle(fontSize: 13, color: tone(l.tone))),
                    ),
                  ],
                ),
                for (final item in l.items)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 2),
                    child: Text(
                      '• $item',
                      style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Opens the merge dialog for copies [ids] of [type], starting on [keepId]
/// (the server's pick when null). Returns what was done, or null.
Future<MergeOutcome?> showMergeDialog(
  BuildContext context, {
  required String type,
  required List<String> ids,
  String? keepId,
}) => showDialog<MergeOutcome>(
  context: context,
  barrierDismissible: false,
  builder: (_) => MergeDialog(type: type, ids: ids, keepId: keepId),
);

/// Merge copies into one. Opens on the suggested keeper with the dry run's
/// summary, so what will move is seen before anything does; another keeper or
/// deleting the other files runs it again. "Link as versions" is the other way
/// out, for copies that turn out to be different editions.
class MergeDialog extends ConsumerStatefulWidget {
  const MergeDialog({super.key, required this.type, required this.ids, this.keepId});

  final String type;
  final List<String> ids;
  final String? keepId;

  @override
  ConsumerState<MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends ConsumerState<MergeDialog> {
  String? _keeper;
  bool _deleteFiles = false;
  MergeResult? _report;
  List<MergeItem> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  var _run = 0;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  List<String> get _others => [
    for (final id in widget.ids)
      if (id != _keeper) id,
  ];

  @override
  void initState() {
    super.initState();
    _keeper = widget.keepId;
    _preview();
  }

  Future<void> _preview() async {
    final run = ++_run;
    setState(() => _loading = true);
    try {
      final res = await _client.mergeDuplicates(
        widget.type,
        keepId: _keeper,
        mergeIds: _keeper == null ? widget.ids : _others,
        deleteFiles: _deleteFiles,
        dryRun: true,
      );
      if (!mounted || run != _run) return;
      setState(() {
        _report = res;
        _keeper = res.keepId;
        if (_items.isEmpty) {
          final byId = {for (final i in res.items) i.id: i};
          _items = [for (final id in widget.ids) ?byId[id]];
        }
        _error = null;
      });
    } on GrimoireException catch (e) {
      if (mounted && run == _run) setState(() => _error = describeError(e));
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  Future<void> _finish(Future<MergeOutcome> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final outcome = await action();
      if (mounted) Navigator.of(context).pop(outcome);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  Future<void> _merge() => _finish(() async {
    final others = _others;
    await _client.mergeDuplicates(
      widget.type,
      keepId: _keeper,
      mergeIds: others,
      deleteFiles: _deleteFiles,
    );
    return (action: 'merged', keepId: _keeper!, removedIds: others);
  });

  Future<void> _link() => _finish(() async {
    final res = await _client.linkVersions(widget.type, _keeper!, [
      for (final id in _others) {'id': id, 'kind': 'version', 'label': ''},
    ]);
    if (res.errors.isNotEmpty) {
      // Those linked stay linked; say which could not be.
      throw GrimoireException(
        [for (final e in res.errors) '${e['detail'] ?? ''}'].join(' '),
        statusCode: 422,
      );
    }
    return (action: 'linked', keepId: _keeper!, removedIds: res.linked);
  });

  @override
  Widget build(BuildContext context) {
    final ready = _report != null && _keeper != null && !_loading && !_busy;
    final n = widget.ids.length - 1;
    return AlertDialog(
      key: const Key('merge-dialog'),
      title: Text('Merge ${widget.ids.length} copies'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose the copy to keep. Everything that points at the others - bookmarks, '
                'favorites, tags, campaign links and share links - moves to it.',
                style: TextStyle(color: GrimoireColors.textDim),
              ),
              const SizedBox(height: 12),
              if (_items.isEmpty && _loading) const Center(child: CircularProgressIndicator()),
              RadioGroup<String>(
                groupValue: _keeper,
                onChanged: (v) {
                  if (_busy || v == null || v == _keeper) return;
                  setState(() => _keeper = v);
                  _preview();
                },
                child: Column(children: [for (final item in _items) _choice(item)]),
              ),
              CheckboxListTile(
                key: const Key('merge-delete-files'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _deleteFiles,
                title: const Text('Also delete the other files from disk'),
                onChanged: _busy
                    ? null
                    : (v) {
                        setState(() => _deleteFiles = v ?? false);
                        _preview();
                      },
              ),
              const SizedBox(height: 8),
              AnimatedOpacity(
                opacity: _loading ? 0.5 : 1,
                duration: const Duration(milliseconds: 150),
                child: _report == null
                    ? const SizedBox.shrink()
                    : MergeSummaryView(results: [_report!]),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    key: const Key('merge-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('merge-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        Tooltip(
          message:
              'Keep every copy and file the others as versions of this one - for different '
              'editions or printings',
          child: OutlinedButton.icon(
            key: const Key('merge-link'),
            onPressed: ready ? _link : null,
            icon: const Icon(Icons.layers_outlined, size: 18),
            label: const Text('Link as versions'),
          ),
        ),
        FilledButton.icon(
          key: const Key('merge-confirm'),
          onPressed: ready ? _merge : null,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.merge, size: 18),
          label: Text(n == 1 ? 'Merge 1 copy into this one' : 'Merge $n copies into this one'),
        ),
      ],
    );
  }

  Widget _choice(MergeItem item) {
    final selected = item.id == _keeper;
    return Padding(
      key: Key('merge-item-${item.id}'),
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? GrimoireColors.cardHover : GrimoireColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: selected ? GrimoireColors.accent : GrimoireColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: RadioListTile<String>(
          value: item.id,
          enabled: !_busy,
          dense: true,
          title: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(item.title?.isNotEmpty == true ? item.title! : item.filename),
              if (item.id == _report?.suggestedKeepId) const _Badge('Suggested'),
              if (item.isMissing) const _Badge('File missing', color: GrimoireColors.danger),
            ],
          ),
          subtitle: Text(
            [
              item.relativePath,
              formatFileSize(item.fileSize),
              if ((item.pageCount ?? 0) > 0) '${item.pageCount} pages',
            ].join(' · '),
            style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.color = GrimoireColors.accent});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  );
}

/// The most groups one batch merges.
const maxMergeBatch = 200;

/// Merge every group of byte-identical files into its keeper, behind one
/// confirmation: the batch's dry run, summed. Returns (merged, failed).
class MergeExactDialog extends ConsumerStatefulWidget {
  const MergeExactDialog({super.key, required this.groups});

  final List<DuplicateGroupOut> groups;

  @override
  ConsumerState<MergeExactDialog> createState() => _MergeExactDialogState();
}

class _MergeExactDialogState extends ConsumerState<MergeExactDialog> {
  late final _merges = [for (final g in widget.groups.take(maxMergeBatch)) groupMerge(g)];
  bool _deleteFiles = false;
  MergeBatchResult? _preview;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  var _run = 0;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void initState() {
    super.initState();
    _dryRun();
  }

  Future<void> _dryRun() async {
    final run = ++_run;
    setState(() => _loading = true);
    try {
      final res = await _client.mergeDuplicatesBatch(
        _merges,
        deleteFiles: _deleteFiles,
        dryRun: true,
      );
      if (mounted && run == _run) setState(() => _preview = res);
    } on GrimoireException catch (e) {
      if (mounted && run == _run) setState(() => _error = describeError(e));
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await _client.mergeDuplicatesBatch(_merges, deleteFiles: _deleteFiles);
      if (mounted) Navigator.of(context).pop((merged: res.merged, failed: res.failed));
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = [
      for (final r in _preview?.results ?? const <MergeBatchOutcome>[])
        if (r.ok && r.result != null) r.result!,
    ];
    final failures = [
      for (final r in _preview?.results ?? const <MergeBatchOutcome>[])
        if (!r.ok) r,
    ];
    final copies = _merges.fold<int>(0, (n, m) => n + (m['merge_ids'] as List).length);
    final groups = _merges.length;
    final ready = _preview != null && results.isNotEmpty && !_loading && !_busy;
    return AlertDialog(
      key: const Key('merge-exact-dialog'),
      title: Text(
        groups == 1
            ? 'Merge 1 group of identical files'
            : 'Merge $groups groups of identical files',
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'The copies in each group are byte-identical, so each group merges into its '
                'suggested keeper - ${copies == 1 ? '1 copy' : '$copies copies'} in all.',
                style: const TextStyle(color: GrimoireColors.textDim),
              ),
              CheckboxListTile(
                key: const Key('merge-delete-files'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _deleteFiles,
                title: const Text('Also delete the other files from disk'),
                onChanged: _busy
                    ? null
                    : (v) {
                        setState(() => _deleteFiles = v ?? false);
                        _dryRun();
                      },
              ),
              const SizedBox(height: 8),
              if (_preview == null && _loading) const Center(child: CircularProgressIndicator()),
              AnimatedOpacity(
                opacity: _loading ? 0.5 : 1,
                duration: const Duration(milliseconds: 150),
                child: results.isEmpty
                    ? const SizedBox.shrink()
                    : MergeSummaryView(results: results),
              ),
              if (failures.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  failures.length == 1
                      ? '1 group cannot be merged and will be skipped:'
                      : '${failures.length} groups cannot be merged and will be skipped:',
                  key: const Key('merge-exact-skipped'),
                  style: const TextStyle(color: GrimoireColors.warning),
                ),
                for (final f in failures)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 2),
                    child: Text('• ${f.detail}', style: const TextStyle(fontSize: 13)),
                  ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    key: const Key('merge-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('merge-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const Key('merge-exact-confirm'),
          onPressed: ready ? _confirm : null,
          icon: const Icon(Icons.merge, size: 18),
          label: Text(groups == 1 ? 'Merge 1 group' : 'Merge $groups groups'),
        ),
      ],
    );
  }
}

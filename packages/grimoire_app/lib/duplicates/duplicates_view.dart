import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../library/browse_providers.dart' show onServerProvider;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'merge.dart';
import '../widgets/compact.dart';

/// Whether the signed-in user may manage duplicates: admins on a server.
final canManageDuplicatesProvider = Provider<bool>(
  (ref) => ref.watch(onServerProvider) && ref.watch(currentUserProvider).value?.role == 'admin',
);

/// How often the scan is asked after while it runs, and while it doesn't.
const duplicateScanPollActive = Duration(seconds: 1);
const duplicateScanPollIdle = Duration(seconds: 30);

/// Where the review queue opens: on [group] of [type], walking the list
/// filtered by [filterType] and [match].
String duplicateReviewPath(
  String type, {
  String? group,
  List<String>? ids,
  String filterType = '',
  String match = '',
}) => Uri(
  path: '/duplicates/review/$type',
  queryParameters: {
    'group': ?group,
    if (ids != null) 'ids': ids.join(','),
    if (filterType.isNotEmpty) 'type': filterType,
    if (match.isNotEmpty) 'match': match,
  },
).toString();

/// The list of duplicates: [filterType] and [match] filter it.
String duplicatesPath({String filterType = '', String match = ''}) => Uri(
  path: '/duplicates',
  queryParameters: {
    if (filterType.isNotEmpty) 'type': filterType,
    if (match.isNotEmpty) 'match': match,
  },
).toString().replaceFirst(RegExp(r'\?$'), '');

/// Duplicate detection: scan for copies, then merge them, review them side by
/// side, or mark them as not duplicates. Nothing is deleted automatically. A
/// page of its own rather than a settings section, so a stray click while
/// changing a setting can never remove a file. Mirrors the web's DuplicatesView.
class DuplicatesView extends ConsumerStatefulWidget {
  const DuplicatesView({super.key, this.filterType = '', this.match = ''});

  final String filterType;
  final String match;

  @override
  ConsumerState<DuplicatesView> createState() => _DuplicatesViewState();
}

class _DuplicatesViewState extends ConsumerState<DuplicatesView> {
  ScanStatus _status = const ScanStatus();
  List<DuplicateGroupOut>? _groups;
  String? _error;
  String? _scanError;
  String? _notice;
  String _accuracy = 'high';
  final _types = <String>{};
  bool _starting = false;
  bool _stopping = false;

  /// Set when Stop cleared a scan the server judged dead: without Valkey
  /// another worker may still claim it runs, and that claim is stale.
  bool _cleared = false;
  bool _showDismissed = false;
  List<DismissalOut>? _dismissals;
  String? _restoring;
  Timer? _poll;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void initState() {
    super.initState();
    if (ref.read(canManageDuplicatesProvider)) {
      _loadGroups();
      _tick();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _schedule() {
    _poll?.cancel();
    _poll = Timer(_status.running ? duplicateScanPollActive : duplicateScanPollIdle, _tick);
  }

  Future<void> _tick() async {
    try {
      final next = await _client.duplicateScanStatus();
      if (!mounted) return;
      if (!(next.running && _cleared)) {
        final finished = _status.running && !next.running;
        setState(() {
          _scanError = next.error;
          if (next.error != null) _error = next.error;
          _status = next;
        });
        if (finished) _loadGroups();
      }
    } on GrimoireException {
      // Asked again on the next tick.
    }
    if (mounted) _schedule();
  }

  Future<void> _loadGroups() async {
    try {
      final r = await _client.duplicateGroups();
      if (!mounted) return;
      setState(() {
        _groups = r.groups;
        // A load failure is cleared; a failed scan's error stays.
        if (_error != _scanError) _error = null;
      });
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _groups = const [];
          _error = "Couldn't load duplicate groups: ${describeError(e)}";
        });
      }
    }
  }

  Future<void> _loadDismissals() async {
    try {
      final d = await _client.duplicateDismissals();
      if (mounted) setState(() => _dismissals = d);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _dismissals = const [];
          _error = "Couldn't load dismissed groups: ${describeError(e)}";
        });
      }
    }
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
      _scanError = null;
      _cleared = false;
    });
    try {
      await _client.startDuplicateScan([..._types], _accuracy);
      if (!mounted) return;
      setState(() => _status = ScanStatus(running: true, phase: 'hashing', accuracy: _accuracy));
      _schedule();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = "The scan could not be started: ${describeError(e)}");
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    setState(() => _stopping = true);
    try {
      final r = await _client.cancelDuplicateScan();
      if (!mounted) return;
      if (r.status == 'cleared_stale' || r.status == 'not_running') {
        setState(() {
          _cleared = true;
          _status = ScanStatus(finishedAt: _status.finishedAt);
        });
        _loadGroups();
      }
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = "The scan could not be stopped: ${describeError(e)}");
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  Future<void> _restore(DismissalOut d) async {
    setState(() => _restoring = d.id);
    try {
      await _client.undismissDuplicates(d.id);
      // It comes back only with the next scan: what is listed was grouped
      // with this dismissal still in force.
      if (mounted) setState(() => _dismissals = [..._dismissals!]..remove(d));
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _restoring = null);
    }
  }

  void _filter({String? type, String? match}) => context.replace(
    duplicatesPath(filterType: type ?? widget.filterType, match: match ?? widget.match),
  );

  /// Into the review queue at [g]; what it settled is gone on the way back.
  Future<void> _review(DuplicateGroupOut g) async {
    await context.push(
      duplicateReviewPath(
        g.resourceType,
        group: g.id,
        filterType: widget.filterType,
        match: widget.match,
      ),
    );
    if (mounted) _loadGroups();
  }

  Future<void> _merge(DuplicateGroupOut g) async {
    final done = await showMergeDialog(
      context,
      type: g.resourceType,
      ids: [for (final m in g.members) m.id],
      keepId: pickKeeper(g)?.id,
    );
    if (done != null && mounted) setState(() => _groups = [..._groups!]..remove(g));
  }

  Future<void> _mergeExact(List<DuplicateGroupOut> exact) async {
    final done = await showDialog<({int merged, int failed})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MergeExactDialog(groups: exact),
    );
    if (done == null || !mounted) return;
    setState(
      () => _notice = done.merged == 1
          ? 'Merged 1 group (${done.failed} skipped).'
          : 'Merged ${done.merged} groups (${done.failed} skipped).',
    );
    _loadGroups();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(canManageDuplicatesProvider)) {
      return const Center(
        child: Text(
          'Only administrators can manage duplicates.',
          key: Key('dupes-admin-only'),
          style: TextStyle(color: GrimoireColors.textDim),
        ),
      );
    }
    final groups = _groups;
    final shown = filterGroups(groups ?? const [], type: widget.filterType, match: widget.match);
    final exact = shown.where(isExactGroup).toList();
    final present = {for (final g in groups ?? const <DuplicateGroupOut>[]) g.resourceType};
    final running = _status.running;
    return ListView(
      key: const Key('duplicates-view'),
      padding: EdgeInsets.fromLTRB(pageInset(context), 18, pageInset(context), 40),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('dupes-back'),
            onPressed: () => context.go('/settings/library'),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Back to settings'),
          ),
        ),
        Text('Duplicate detection', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text(
          'Find files that look like copies of each other, then decide what to do with them. '
          'Nothing is ever deleted automatically.',
          style: TextStyle(color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 18),
        _scanPanel(running),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              key: const Key('dupes-error'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _notice!,
              key: const Key('dupes-notice'),
              style: const TextStyle(color: GrimoireColors.textDim),
            ),
          ),
        const SizedBox(height: 16),
        if (groups == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          if (groups.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _menu<String>(
                  key: 'dupes-filter-type',
                  value: widget.filterType,
                  items: {'': 'All types', for (final t in present) t: duplicateTypeNames[t] ?? t},
                  onChanged: (v) => _filter(type: v),
                ),
                _menu<String>(
                  key: 'dupes-filter-match',
                  value: widget.match,
                  items: {'': 'All matches', ...matchStrengths},
                  onChanged: (v) => _filter(match: v),
                ),
                if (exact.isNotEmpty && !running)
                  OutlinedButton.icon(
                    key: const Key('dupes-merge-exact'),
                    onPressed: () => _mergeExact(exact),
                    icon: const Icon(Icons.merge, size: 18),
                    label: Text('Merge all exact matches (${exact.length})'),
                  ),
                if (shown.isNotEmpty && !running)
                  FilledButton.icon(
                    key: const Key('dupes-start-review'),
                    onPressed: () => _review(shown.first),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Start review'),
                  ),
              ],
            ),
          if (!running)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                shown.isNotEmpty
                    ? (shown.length == 1 ? '1 group found' : '${shown.length} groups found')
                    : groups.isNotEmpty
                    ? 'No groups match these filters.'
                    : _status.finishedAt != null
                    ? 'No duplicates found.'
                    : 'No scan has been run yet.',
                key: const Key('dupes-count'),
                style: const TextStyle(color: GrimoireColors.textDim),
              ),
            ),
          for (final g in shown) _GroupRow(group: g, onMerge: _merge, onReview: _review),
        ],
        const Divider(height: 40),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('dupes-dismissed-toggle'),
            onPressed: () {
              setState(() => _showDismissed = !_showDismissed);
              if (_showDismissed) _loadDismissals();
            },
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            label: Text(_showDismissed ? 'Hide dismissed' : 'Show dismissed'),
          ),
        ),
        if (_showDismissed) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Pairs you marked as not duplicates. They stay hidden from future scans until you '
              'restore them.',
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          ),
          if (_dismissals == null)
            const Center(child: CircularProgressIndicator())
          else if (_dismissals!.isEmpty)
            const Text(
              'Nothing has been dismissed.',
              key: Key('dupes-no-dismissals'),
              style: TextStyle(color: GrimoireColors.textDim),
            )
          else
            for (final d in _dismissals!) _dismissal(d),
        ],
      ],
    );
  }

  Widget _scanPanel(bool running) {
    final locked = running || _starting;
    final hint = duplicateAccuracies.firstWhere((a) => a.id == _accuracy).hint;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _labelled(
            'Search accuracy',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _menu<String>(
                  key: 'dupes-accuracy',
                  value: _accuracy,
                  items: {for (final a in duplicateAccuracies) a.id: a.label},
                  onChanged: locked ? null : (v) => setState(() => _accuracy = v),
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  key: const Key('dupes-accuracy-hint'),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _labelled(
            'Collections',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  children: [
                    for (final t in duplicateTypes)
                      FilterChip(
                        key: Key('dupes-type-$t'),
                        label: Text(duplicateTypeNames[t]!),
                        selected: _types.contains(t),
                        onSelected: locked
                            ? null
                            : (on) => setState(() => on ? _types.add(t) : _types.remove(t)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _types.isEmpty
                      ? 'Nothing ticked: every collection is scanned.'
                      : 'Scanning ${_types.length} of ${duplicateTypes.length} collections.',
                  key: const Key('dupes-types-hint'),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton.icon(
                key: const Key('dupes-scan'),
                onPressed: locked ? null : _start,
                icon: locked
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search, size: 18),
                label: Text(running ? 'Scanning…' : 'Scan for duplicates'),
              ),
              if (running) ...[
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  key: const Key('dupes-stop'),
                  onPressed: _stopping ? null : _stop,
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('Stop scan'),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        scanProgressText(_status),
                        key: const Key('dupes-progress'),
                        style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: _status.total > 0
                            ? (_status.scanned / _status.total).clamp(0, 1).toDouble()
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _labelled(String label, Widget child) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 140,
        child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(label, style: const TextStyle(color: GrimoireColors.textDim)),
        ),
      ),
      Expanded(child: child),
    ],
  );

  Widget _menu<T>({
    required String key,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T>? onChanged,
  }) => DropdownButton<T>(
    key: Key(key),
    value: items.containsKey(value) ? value : items.keys.first,
    isDense: true,
    items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
    onChanged: onChanged == null ? null : (v) => v == null ? null : onChanged(v),
  );

  Widget _dismissal(DismissalOut d) {
    final labels = [
      for (var i = 0; i < d.memberIds.length; i++)
        i < d.memberNames.length && d.memberNames[i].isNotEmpty ? d.memberNames[i] : d.memberIds[i],
    ];
    return Container(
      key: Key('dismissal-${d.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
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
                Text(
                  [
                    duplicateTypeNames[d.resourceType] ?? d.resourceType,
                    d.note,
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
                for (final l in labels) Text(l),
              ],
            ),
          ),
          OutlinedButton.icon(
            key: Key('dismissal-restore-${d.id}'),
            onPressed: _restoring != null ? null : () => _restore(d),
            icon: const Icon(Icons.undo, size: 18),
            label: const Text('Restore'),
          ),
        ],
      ),
    );
  }
}

/// One group, to skim: every copy by its full name (the difference is often
/// a suffix), the one a merge keeps marked, and Merge or Review.
class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, required this.onMerge, required this.onReview});

  final DuplicateGroupOut group;
  final ValueChanged<DuplicateGroupOut> onMerge;
  final ValueChanged<DuplicateGroupOut> onReview;

  @override
  Widget build(BuildContext context) {
    final keeper = pickKeeper(group);
    final exact = isExactGroup(group);
    return Container(
      key: Key('dupe-group-${group.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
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
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: GrimoireColors.accent),
                      ),
                      child: Text(
                        exact ? 'Identical files' : group.reasonText,
                        style: const TextStyle(fontSize: 11, color: GrimoireColors.accent),
                      ),
                    ),
                    Text(
                      '${duplicateTypeNames[group.resourceType] ?? group.resourceType} · '
                      'Confidence: ${(group.confidence * 100).round()}%',
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final m in group.members)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      key: Key('dupe-member-${m.id}'),
                      TextSpan(
                        children: [
                          TextSpan(
                            text: m.title?.isNotEmpty == true ? m.title : m.filename,
                            style: TextStyle(
                              color: m.id == keeper?.id
                                  ? GrimoireColors.text
                                  : GrimoireColors.textDim,
                            ),
                          ),
                          TextSpan(
                            text:
                                ' · ${copyFacts(fileSize: m.fileSize, pageCount: m.pageCount, missing: m.isMissing)}',
                            style: const TextStyle(color: GrimoireColors.textMuted),
                          ),
                          if (m.id == keeper?.id)
                            const TextSpan(
                              text: '   Kept',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: GrimoireColors.accent,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            key: Key('dupe-merge-${group.id}'),
            onPressed: () => onMerge(group),
            icon: const Icon(Icons.merge, size: 18),
            label: const Text('Merge…'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: Key('dupe-review-${group.id}'),
            onPressed: () => onReview(group),
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: const Text('Review'),
          ),
        ],
      ),
    );
  }
}

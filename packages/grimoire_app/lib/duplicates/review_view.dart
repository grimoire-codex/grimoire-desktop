import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import 'duplicates_view.dart';
import 'merge.dart';
import '../widgets/compact.dart';

/// The most copies shown side by side: the keeper and three others.
const _maxColumns = 4;

/// The review queue: every copy in a group side by side, and one decision
/// that settles the whole group - merge, link as versions, or not duplicates -
/// then straight on to the next group. Keys: 1-4 pick the keeper, M merges,
/// L links, D dismisses, S or → skips, ← goes back, ? lists them.
///
/// Opened with [ids] instead of [group] it compares just those copies, outside
/// the queue, and goes back to the list afterwards. Mirrors the web's
/// DuplicateCompareView.
class DuplicateReviewView extends ConsumerStatefulWidget {
  const DuplicateReviewView({
    super.key,
    required this.type,
    this.group,
    this.ids = const [],
    this.filterType = '',
    this.match = '',
  });

  final String type;
  final String? group;
  final List<String> ids;
  final String filterType;
  final String match;

  @override
  ConsumerState<DuplicateReviewView> createState() => _DuplicateReviewViewState();
}

class _DuplicateReviewViewState extends ConsumerState<DuplicateReviewView> {
  // The queue: loaded once, walked in place; settled groups drop out here.
  List<DuplicateGroupOut>? _groups;
  final _resolved = <String>{};
  String? _queueError;
  String? _groupId;

  /// The collection of the group in front: the queue walks every kind.
  late String _type = widget.type;

  // The group in front of the reviewer.
  String _keeper = '';
  final _excluded = <String>{};
  int _memberPage = 0;
  int _page = 1;
  final _kinds = <String, ({String kind, String label})>{};
  String? _parentKind;
  bool _deleteFiles = false;
  String _sourceId = '';
  final _copyFields = <String>{};
  CompareResult? _data;
  MergeResult? _report;
  bool _reportLoading = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _showHelp = false;
  bool _finished = false;
  var _compareRun = 0;
  var _reportRun = 0;
  String _reportKey = '';
  final _focus = FocusNode(debugLabel: 'duplicate review');

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  bool get _inQueue => widget.group != null;

  @override
  void initState() {
    super.initState();
    _groupId = widget.group;
    if (_inQueue) {
      _loadQueue();
    } else {
      _compare();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- the queue

  Future<void> _loadQueue() async {
    try {
      final r = await _client.duplicateGroups();
      if (!mounted) return;
      setState(() {
        _groups = r.groups;
        _keeper = _group == null ? '' : pickKeeper(_group!)?.id ?? '';
      });
      _compare();
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _groups = const [];
          _queueError = "Couldn't load duplicate groups: ${describeError(e)}";
          _loading = false;
        });
      }
    }
  }

  List<DuplicateGroupOut> get _queue => [
    for (final g in filterGroups(_groups ?? const [], type: widget.filterType, match: widget.match))
      if (!_resolved.contains(g.id)) g,
  ];

  DuplicateGroupOut? get _group => _groups?.where((g) => g.id == _groupId).firstOrNull;

  int get _index => _queue.indexWhere((g) => g.id == _groupId);

  DuplicateGroupOut? get _next {
    final q = _queue, i = _index;
    return i >= 0 && i + 1 < q.length ? q[i + 1] : null;
  }

  DuplicateGroupOut? get _prev {
    final i = _index;
    return i > 0 ? _queue[i - 1] : null;
  }

  /// The group to show once this one is settled: the one now in its place.
  DuplicateGroupOut? _afterResolve() {
    final rest = [
      for (final g in _queue)
        if (g.id != _groupId) g,
    ];
    if (rest.isEmpty) return null;
    final i = _index;
    return i >= 0 && i < rest.length ? rest[i] : rest.first;
  }

  void _open(DuplicateGroupOut g) {
    setState(() {
      _groupId = g.id;
      _type = g.resourceType;
      _keeper = pickKeeper(g)?.id ?? '';
      _excluded.clear();
      _memberPage = 0;
      _page = 1;
      _kinds.clear();
      _parentKind = null;
      _sourceId = '';
      _copyFields.clear();
      _data = null;
      _report = null;
      _reportKey = '';
      _error = null;
    });
    _compare();
  }

  /// Back where the review was opened from: the list, or the queue a
  /// side comparison was opened from. Opened directly, to the list.
  void _backToList() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(duplicatesPath(filterType: widget.filterType, match: widget.match));
    }
  }

  void _advance() {
    if (!_inQueue) {
      _backToList();
      return;
    }
    final after = _afterResolve();
    setState(() => _resolved.add(_groupId!));
    if (after != null) {
      _open(after);
    } else {
      setState(() => _finished = true);
    }
  }

  void _skip() {
    if (!_inQueue || _busy) return;
    final target = _next ?? _afterResolve();
    if (target != null && target.id != _groupId) _open(target);
  }

  void _goBack() {
    if (_inQueue && !_busy && _prev != null) _open(_prev!);
  }

  // ------------------------------------------------------------ the group

  List<String> get _memberIds =>
      _inQueue ? [for (final m in _group?.members ?? const <GroupMember>[]) m.id] : widget.ids;

  String get _validKeeper => _memberIds.contains(_keeper) ? _keeper : '';

  List<String> get _others => [
    for (final id in _memberIds)
      if (id != _validKeeper) id,
  ];

  List<String> get _included => [
    for (final id in _others)
      if (!_excluded.contains(id)) id,
  ];

  bool get _paged => _memberIds.length > _maxColumns;

  int get _pageCount => _paged ? (_others.length / (_maxColumns - 1)).ceil() : 1;

  List<String> get _visibleIds {
    if (!_paged || _validKeeper.isEmpty) return _memberIds.take(_maxColumns).toList();
    final start = _memberPage.clamp(0, _pageCount - 1) * (_maxColumns - 1);
    return [_validKeeper, ..._others.skip(start).take(_maxColumns - 1)];
  }

  CompareItem? _item(String id) => _data?.items.where((i) => i.id == id).firstOrNull;

  GroupMember? _member(String id) => _group?.members.where((m) => m.id == id).firstOrNull;

  ({String kind, String label}) _kindFor(String id) {
    final chosen = _kinds[id];
    if (chosen != null) return chosen;
    final item = _item(id);
    final options = versionKindsFor(_type, item?.variantKind ?? '');
    final suggested = _member(id)?.suggestedKind ?? item?.suggestedKind ?? '';
    return (
      kind: options.contains(suggested) ? suggested : 'other',
      label: _member(id)?.suggestedLabel ?? item?.suggestedLabel ?? '',
    );
  }

  String get _shownParentKind {
    if (_parentKind != null) return _parentKind!;
    final keeper = _item(_validKeeper);
    final hint = _member(_validKeeper)?.suggestedKind ?? keeper?.suggestedKind ?? '';
    final own = keeper != null && keeper.variantParentId == null ? keeper.variantKind : '';
    return own.isNotEmpty ? own : (hint == 'other' ? '' : hint);
  }

  Future<void> _compare() async {
    final ids = _visibleIds;
    if (ids.length < 2) {
      setState(() => _loading = false);
      return;
    }
    final run = ++_compareRun;
    setState(() => _loading = true);
    try {
      final res = await _client.compareDuplicates(_type, ids);
      if (!mounted || run != _compareRun) return;
      setState(() {
        _data = res;
        if (_keeper.isEmpty) _keeper = res.suggestedParentId ?? ids.first;
        _error = null;
      });
      _preview();
    } on GrimoireException catch (e) {
      if (mounted && run == _compareRun) {
        setState(() => _error = "Couldn't load the copies: ${describeError(e)}");
      }
    } finally {
      if (mounted && run == _compareRun) setState(() => _loading = false);
    }
  }

  /// The dry run of merging what is included into the keeper, kept on screen
  /// so what M will do is seen before it is pressed.
  Future<void> _preview({bool force = false}) async {
    final keeper = _validKeeper;
    final included = _included;
    final key = '$keeper|${included.join(',')}|$_deleteFiles';
    if (keeper.isEmpty || included.isEmpty) {
      setState(() {
        _report = null;
        _reportKey = key;
      });
      return;
    }
    if (key == _reportKey && !force) return;
    _reportKey = key;
    final run = ++_reportRun;
    setState(() => _reportLoading = true);
    try {
      final res = await _client.mergeDuplicates(
        _type,
        keepId: keeper,
        mergeIds: included,
        deleteFiles: _deleteFiles,
        dryRun: true,
      );
      if (mounted && run == _reportRun) setState(() => _report = res);
    } on GrimoireException catch (e) {
      if (mounted && run == _reportRun) setState(() => _error = describeError(e));
    } finally {
      if (mounted && run == _reportRun) setState(() => _reportLoading = false);
    }
  }

  void _setKeeper(String id) {
    if (_busy || id == _keeper) return;
    final wasVisible = _visibleIds;
    setState(() {
      _keeper = id;
      _sourceId = '';
      _parentKind = null;
    });
    if (_visibleIds.join(',') != wasVisible.join(',')) {
      _compare();
    } else {
      _preview();
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() => _busy = false);
      _advance();
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  bool get _canAct => _validKeeper.isNotEmpty && _included.isNotEmpty && !_busy;

  Future<void> _merge() async {
    if (!_canAct) return;
    await _act(
      () => _client.mergeDuplicates(
        _type,
        keepId: _validKeeper,
        mergeIds: _included,
        deleteFiles: _deleteFiles,
      ),
    );
  }

  Future<void> _link() async {
    if (!_canAct) return;
    final keeper = _validKeeper;
    final keeperItem = _item(keeper);
    bool hasFamily(String id) => (_item(id)?.variants ?? const []).isNotEmpty;
    final plain = [
      for (final id in _included)
        if (!hasFamily(id)) id,
    ];
    final families = [
      for (final id in _included)
        if (hasFamily(id)) id,
    ];
    final parentKind = _shownParentKind;
    final parentLabel = keeperItem?.variantLabel ?? '';
    await _act(() async {
      if (plain.isNotEmpty) {
        final res = await _client.linkVersions(
          _type,
          keeper,
          [
            for (final id in plain)
              {'id': id, 'kind': _kindFor(id).kind, 'label': _kindFor(id).label},
          ],
          parentKind: parentKind,
          parentLabel: parentLabel,
        );
        if (res.errors.isNotEmpty) {
          throw GrimoireException(
            [for (final e in res.errors) '${e['detail'] ?? ''}'].join(' '),
            statusCode: 422,
          );
        }
      }
      // A copy that heads its own family can't go under another (versions are
      // one level deep): its whole family moves across instead.
      for (final id in families) {
        await _client.promoteVersion(
          _type,
          newMainId: keeper,
          oldMainId: id,
          kind: _kindFor(id).kind,
          label: _kindFor(id).label,
        );
      }
      if (plain.isEmpty && parentKind != (keeperItem?.variantKind ?? '')) {
        await _client.describeVersion(_type, keeper, parentKind, parentLabel);
      }
    });
  }

  Future<void> _dismiss() async {
    if (_busy || _memberIds.length < 2) return;
    await _act(() async => _client.dismissDuplicates(_type, _memberIds));
  }

  Future<void> _promoteOverFamily(CompareItem item) => _act(
    () => _client.promoteVersion(
      _type,
      newMainId: _validKeeper,
      oldMainId: item.variantMain?.id ?? '',
      kind: _kindFor(item.id).kind,
      label: _kindFor(item.id).label,
    ),
  );

  Future<void> _copyMetadata(String source) async {
    setState(() => _busy = true);
    try {
      await _client.copyDuplicateMetadata(
        _type,
        sourceId: source,
        targetId: _validKeeper,
        fields: [..._copyFields],
      );
      final res = await _client.compareDuplicates(_type, _visibleIds);
      if (!mounted) return;
      setState(() {
        _data = res;
        _copyFields.clear();
        _error = null;
      });
      _preview(force: true);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isMetaPressed || keys.isControlPressed || keys.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (e.character == '?') {
      setState(() => _showHelp = !_showHelp);
      return KeyEventResult.handled;
    }
    if (_busy || _finished) return KeyEventResult.ignored;
    final n = int.tryParse(e.character ?? '');
    final visible = _visibleIds;
    if (n != null && n >= 1 && n <= visible.length) {
      _setKeeper(visible[n - 1]);
      return KeyEventResult.handled;
    }
    switch (e.logicalKey) {
      case LogicalKeyboardKey.keyM:
        _merge();
      case LogicalKeyboardKey.keyL:
        _link();
      case LogicalKeyboardKey.keyD:
        _dismiss();
      case LogicalKeyboardKey.keyS || LogicalKeyboardKey.arrowRight:
        _skip();
      case LogicalKeyboardKey.arrowLeft:
        _goBack();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------- drawing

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
    if (_finished) {
      return _centred([
        const Text("That's the whole queue.", key: Key('review-finished')),
        const SizedBox(height: 6),
        const Text(
          'Every group in it has been merged, linked, dismissed or skipped.',
          style: TextStyle(color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 14),
        _backButton(),
      ]);
    }
    final ids = _visibleIds;
    final items = [for (final id in ids) ?_item(id)];
    final ready = _memberIds.length >= 2 && items.length == ids.length;
    if (!ready) {
      final loading = (_inQueue && _groups == null) || _loading;
      return _centred([
        if (loading)
          const CircularProgressIndicator()
        else ...[
          Text(
            _error ??
                _queueError ??
                (_inQueue
                    ? 'This group has already been resolved, or is no longer in the list.'
                    : "Couldn't load the copies."),
            key: const Key('review-unavailable'),
          ),
          const SizedBox(height: 12),
          _backButton(),
        ],
      ]);
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _focus.requestFocus(),
        child: SingleChildScrollView(
          key: const Key('duplicate-review'),
          padding: EdgeInsets.fromLTRB(pageInset(context), 14, pageInset(context), 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _topBar(),
              Text(
                'Review ${_memberIds.length} copies',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  children: [
                    if (_group?.reasonText case final r? when r.isNotEmpty)
                      TextSpan(
                        text: '$r   ',
                        style: const TextStyle(color: GrimoireColors.accent),
                      ),
                    const TextSpan(
                      text:
                          'Every copy side by side. Pick the one to keep, then merge the others into '
                          'it, link them as versions, or mark them as not duplicates.',
                    ),
                  ],
                ),
                style: const TextStyle(color: GrimoireColors.textDim),
              ),
              if (_showHelp) _shortcuts(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    key: const Key('review-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
              const SizedBox(height: 14),
              AnimatedOpacity(
                opacity: _loading ? 0.6 : 1,
                duration: const Duration(milliseconds: 150),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(child: _column(items[i], i + 1)),
                      ],
                    ],
                  ),
                ),
              ),
              if (_paged && _pageCount > 1) _copiesPager(),
              if ((_data?.pageCountMin ?? 0) > 1) _pageFlipper(_data!.pageCountMin),
              _diffTable(),
              _copyPanel(),
              _decision(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _centred(List<Widget> children) => Center(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );

  Widget _backButton() => TextButton.icon(
    key: const Key('review-back-to-list'),
    onPressed: _backToList,
    icon: const Icon(Icons.arrow_back, size: 18),
    label: Text(_inQueue || !context.canPop() ? 'Back to duplicates' : 'Back'),
  );

  Widget _topBar() {
    final index = _index;
    final compact = isCompact(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _backButton(),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_inQueue && index >= 0) ...[
              Text(
                '${index + 1} of ${_queue.length}',
                key: const Key('review-counter'),
                style: const TextStyle(color: GrimoireColors.textDim),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                key: const Key('review-prev'),
                onPressed: _prev == null || _busy ? null : _goBack,
                icon: const Icon(Icons.chevron_left, size: 18),
                label: const Text('Back'),
              ),
              TextButton.icon(
                key: const Key('review-skip'),
                onPressed: _queue.length < 2 || _busy ? null : _skip,
                icon: const Icon(Icons.chevron_right, size: 18),
                label: const Text('Skip'),
              ),
            ],
            // A phone has no keyboard to use them with.
            if (!compact)
              TextButton.icon(
                key: const Key('review-shortcuts'),
                onPressed: () => setState(() => _showHelp = !_showHelp),
                icon: const Icon(Icons.keyboard_outlined, size: 18),
                label: const Text('Shortcuts'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _shortcuts() {
    const rows = [
      ('1–4', 'Choose the copy to keep'),
      ('M', 'Merge into the keeper'),
      ('L', 'Link as versions'),
      ('D', 'Not duplicates'),
      ('S  →', 'Skip to the next group'),
      ('←', 'Back to the previous group'),
      ('?', 'Show or hide this list'),
    ];
    return Container(
      key: const Key('review-shortcut-help'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (keys, what) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(width: 70, child: _Kbd(keys)),
                  Text(what),
                ],
              ),
            ),
        ],
      ),
    );
  }

  ImageProvider? _imageFor(CompareItem item) {
    final client = _client;
    final id = item.id;
    if (_type == 'book' && (item.pageCount ?? 0) > 0) {
      final page = _page.clamp(1, item.pageCount!);
      return GrimoireImage(
        'dupe/book/$id/${item.contentHash ?? ''}/$page',
        () => client.pageImage(id, page, width: 400),
      );
    }
    return switch (_type) {
      'book' => GrimoireImage('dupe/book/$id/thumb', () => client.bookThumbnail(id)),
      'map' => GrimoireImage('dupe/map/$id/thumb', () => client.mapThumbnail(id)),
      'token' => GrimoireImage('dupe/token/$id/thumb', () => client.tokenThumbnail(id)),
      'audio' => GrimoireImage('dupe/audio/$id/art', () => client.audioArtwork(id)),
      _ => null,
    };
  }

  Widget _column(CompareItem item, int position) {
    final keeper = item.id == _validKeeper;
    final included = !_excluded.contains(item.id);
    final kind = _kindFor(item.id);
    final keeperItem = _item(_validKeeper);
    final image = _imageFor(item);
    final refs = referenceCountsText(item.referenceCounts);
    return AnimatedOpacity(
      key: Key('review-column-${item.id}'),
      opacity: !keeper && !included ? 0.55 : 1,
      duration: const Duration(milliseconds: 150),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: keeper ? GrimoireColors.cardHover : GrimoireColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: keeper ? GrimoireColors.accent : GrimoireColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  key: Key('review-keep-${item.id}'),
                  onTap: _busy ? null : () => _setKeeper(item.id),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        keeper ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        size: 18,
                        color: keeper ? GrimoireColors.accent : GrimoireColors.textDim,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          keeper ? 'Keeping this copy' : 'Keep this copy',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _Kbd('$position'),
                    ],
                  ),
                ),
                if (!keeper)
                  InkWell(
                    key: Key('review-include-${item.id}'),
                    onTap: _busy
                        ? null
                        : () {
                            setState(
                              () => included ? _excluded.add(item.id) : _excluded.remove(item.id),
                            );
                            _preview();
                          },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          included ? Icons.check_box : Icons.check_box_outline_blank,
                          size: 18,
                          color: GrimoireColors.textDim,
                        ),
                        const SizedBox(width: 4),
                        const Text('Include'),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 0.75,
              child: Container(
                color: GrimoireColors.input,
                alignment: Alignment.center,
                child: image == null
                    ? const Icon(Icons.description_outlined, color: GrimoireColors.textMuted)
                    : Image(
                        image: image,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: GrimoireColors.textMuted,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(item.title?.isNotEmpty == true ? item.title! : item.filename),
            Text(
              item.relativePath,
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              copyFacts(
                fileSize: item.fileSize,
                pageCount: item.pageCount,
                system: item.gameSystemName,
                missing: item.isMissing,
              ),
              key: Key('review-facts-${item.id}'),
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            if (refs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  refs,
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.accent),
                ),
              ),
            if (!keeper && included) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: Key('review-kind-${item.id}'),
                initialValue: kind.kind,
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(labelText: 'The other copy is a…'),
                items: [
                  for (final k in versionKindsFor(_type, item.variantKind))
                    DropdownMenuItem(value: k, child: Text(variantKindNames[k] ?? k)),
                ],
                onChanged: _busy
                    ? null
                    : (v) =>
                          setState(() => _kinds[item.id] = (kind: v ?? 'other', label: kind.label)),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: Key('review-label-${item.id}'),
                initialValue: kind.label,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Label (optional)',
                  hintText: 'e.g. v1.0.1',
                  isDense: true,
                ),
                onChanged: (v) => _kinds[item.id] = (kind: _kindFor(item.id).kind, label: v),
              ),
            ],
            if (!keeper && item.variantMain != null && keeperItem != null)
              _familyNotice(item, item.variantMain!, keeperItem),
          ],
        ),
      ),
    );
  }

  Widget _familyNotice(CompareItem item, VariantMain main, CompareItem keeper) {
    final name = main.title?.isNotEmpty == true ? main.title! : main.filename;
    final keeperName = keeper.title?.isNotEmpty == true ? keeper.title! : keeper.filename;
    return Container(
      key: Key('review-family-${item.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.warning),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This copy already belongs to another version group',
            style: TextStyle(color: GrimoireColors.accent, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'It is filed as a variant of $name, so it cannot be filed here as well - versions '
            'are only ever one level deep.',
            style: const TextStyle(color: GrimoireColors.textDim, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'Promoting moves $name and its ${main.variantCount} version(s) under $keeperName, '
            'this copy included.',
            style: const TextStyle(color: GrimoireColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonal(
                key: Key('review-promote-${item.id}'),
                onPressed: _busy ? null : () => _promoteOverFamily(item),
                child: const Text('Move that group here'),
              ),
              OutlinedButton(
                key: Key('review-compare-main-${item.id}'),
                onPressed: _busy
                    ? null
                    : () => context.push(duplicateReviewPath(_type, ids: [_validKeeper, main.id])),
                child: const Text('Compare with the main version first'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _copiesPager() {
    final per = _maxColumns - 1;
    final shown = _memberPage.clamp(0, _pageCount - 1);
    final total = _others.length;
    void go(int p) {
      setState(() => _memberPage = p);
      _compare();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          IconButton(
            key: const Key('review-copies-prev'),
            tooltip: 'Previous copies',
            onPressed: shown == 0 ? null : () => go(shown - 1),
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            'Copies ${shown * per + 1}–${((shown + 1) * per).clamp(0, total)} of $total besides '
            'the keeper',
            key: const Key('review-copies-page'),
            style: const TextStyle(color: GrimoireColors.textDim),
          ),
          IconButton(
            key: const Key('review-copies-next'),
            tooltip: 'Next copies',
            onPressed: shown >= _pageCount - 1 ? null : () => go(shown + 1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  Widget _pageFlipper(int maxPage) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          key: const Key('review-page-prev'),
          tooltip: 'Previous page',
          onPressed: _page <= 1 ? null : () => setState(() => _page--),
          icon: const Icon(Icons.chevron_left),
        ),
        SizedBox(
          width: 120,
          child: Text(
            'Page $_page of $maxPage',
            key: const Key('review-page'),
            textAlign: TextAlign.center,
          ),
        ),
        IconButton(
          key: const Key('review-page-next'),
          tooltip: 'Next page',
          onPressed: _page >= maxPage ? null : () => setState(() => _page++),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    ),
  );

  /// Field by field, the differences first: they decide the call.
  Widget _diffTable() {
    final rows = [...?_data?.differences]..sort((a, b) => (a.same ? 1 : 0) - (b.same ? 1 : 0));
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('review-diff'),
      margin: const EdgeInsets.only(top: 16),
      child: Table(
        columnWidths: const {0: FixedColumnWidth(130)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          for (final d in rows)
            TableRow(
              key: ValueKey('diff-${d.field}'),
              decoration: BoxDecoration(
                color: d.same ? null : GrimoireColors.mark.withValues(alpha: 0.18),
                border: const Border(bottom: BorderSide(color: GrimoireColors.border)),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Text(
                    duplicateFieldName(d.field),
                    style: const TextStyle(color: GrimoireColors.textDim, fontSize: 13),
                  ),
                ),
                for (final v in d.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Text(
                      v == null || v.isEmpty ? '—' : v,
                      style: TextStyle(
                        fontSize: 13,
                        color: d.same ? GrimoireColors.textDim : GrimoireColors.text,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Keeping the better file shouldn't mean keeping the worse record: copy
  /// chosen fields, the ones that differ, from another copy onto the keeper.
  Widget _copyPanel() {
    final others = [
      for (final id in _visibleIds)
        if (id != _validKeeper) id,
    ];
    final source = others.contains(_sourceId) ? _sourceId : others.firstOrNull;
    final sourceItem = source == null ? null : _item(source);
    final target = _item(_validKeeper);
    final differing = {
      for (final d in _data?.differences ?? const <CompareDifference>[])
        if (!d.same) d.field,
    };
    final offered = [
      for (final f in _data?.mergeableFields ?? const <String>[])
        if (differing.contains(f)) f,
    ];
    if (offered.isEmpty || sourceItem == null || target == null) return const SizedBox.shrink();
    final picked = _copyFields.where(offered.contains).toList();
    return Container(
      key: const Key('review-copy-panel'),
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Copy metadata', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          if (others.length > 1)
            Row(
              children: [
                const Text('Copy metadata from  '),
                DropdownButton<String>(
                  key: const Key('review-copy-source'),
                  value: source,
                  isDense: true,
                  items: [
                    for (final id in others)
                      DropdownMenuItem(
                        value: id,
                        child: Text(
                          _item(id)?.title?.isNotEmpty == true
                              ? _item(id)!.title!
                              : _item(id)?.filename ?? id,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _sourceId = v ?? ''),
                ),
              ],
            ),
          Text(
            'Copy fields from ${sourceItem.filename} onto ${target.filename}, the copy you are '
            'keeping.',
            style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final f in offered)
                FilterChip(
                  key: Key('review-copy-field-$f'),
                  label: Text(duplicateFieldName(f)),
                  selected: _copyFields.contains(f),
                  onSelected: (on) =>
                      setState(() => on ? _copyFields.add(f) : _copyFields.remove(f)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('review-copy'),
            onPressed: _busy || picked.isEmpty ? null : () => _copyMetadata(source!),
            icon: const Icon(Icons.copy, size: 18),
            label: Text('Copy ${picked.length} field(s)'),
          ),
        ],
      ),
    );
  }

  Widget _decision() {
    final included = _included;
    final kinds = ['', ...versionKindsFor(_type, _item(_validKeeper)?.variantKind ?? '')];
    final shownParent = _shownParentKind;
    return Padding(
      key: const Key('review-decision'),
      padding: const EdgeInsets.only(top: 18),
      child: Material(
        color: GrimoireColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: GrimoireColors.accent.withValues(alpha: 0.6)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('If you merge', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              AnimatedOpacity(
                opacity: _reportLoading ? 0.5 : 1,
                duration: const Duration(milliseconds: 150),
                child: included.isEmpty
                    ? const Text(
                        'Every other copy is left out, so there is nothing to merge.',
                        key: Key('review-nothing-included'),
                        style: TextStyle(color: GrimoireColors.textDim),
                      )
                    : _report == null
                    ? const SizedBox(height: 20)
                    : MergeSummaryView(results: [_report!]),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 24,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 320,
                    child: CheckboxListTile(
                      key: const Key('review-delete-files'),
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
                  ),
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('review-parent-kind-$_validKeeper'),
                      initialValue: kinds.contains(shownParent) ? shownParent : '',
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'The kept copy is a…'),
                      items: [
                        for (final k in kinds)
                          DropdownMenuItem(
                            value: k,
                            child: Text(k.isEmpty ? 'Main version' : variantKindNames[k] ?? k),
                          ),
                      ],
                      onChanged: _busy ? null : (v) => setState(() => _parentKind = v ?? ''),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('review-merge'),
                    onPressed: _canAct ? _merge : null,
                    icon: const Icon(Icons.merge, size: 18),
                    label: Text(
                      included.length == 1
                          ? 'Merge 1 copy into the keeper   M'
                          : 'Merge ${included.length} copies into the keeper   M',
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('review-link'),
                    onPressed: _canAct ? _link : null,
                    icon: const Icon(Icons.layers_outlined, size: 18),
                    label: const Text('Link as version   L'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('review-dismiss'),
                    onPressed: _busy ? null : _dismiss,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Not duplicates   D'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, fontFamily: 'Menlo', color: GrimoireColors.textDim),
    ),
  );
}

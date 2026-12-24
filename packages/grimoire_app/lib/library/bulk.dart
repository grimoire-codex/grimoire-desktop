import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../duplicates/duplicates_view.dart' show canManageDuplicatesProvider;
import '../duplicates/merge.dart';
import '../media/add_to_campaign.dart';
import '../settings/settings_common.dart' show confirmDiscard;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'edit_drafts.dart';
import 'edit_fields.dart';
import 'library_providers.dart';
import 'metadata_fetch_dialog.dart';
import 'system_filters.dart' show tell;

// Working on many books or systems at once (GMs and admins): picking them,
// tagging them, adding books to a campaign, and editing them one after
// another with values given to all. Mirrors the web's useBulkSelection,
// BulkActionBar and BulkEditModal.

/// What is picked, and of which kind: `books` or `systems`. One kind at a time.
class BulkSelection extends ChangeNotifier {
  String? kind;
  final ids = <String>{};
  String? _anchor;

  bool get active => kind != null;
  bool isOn(String kind) => this.kind == kind;

  void start(String kind) {
    this.kind = kind;
    ids.clear();
    _anchor = null;
    notifyListeners();
  }

  /// Unpicks [gone]: items a merge took away.
  void drop(Iterable<String> gone) {
    ids.removeAll(gone);
    notifyListeners();
  }

  void stop() {
    kind = null;
    ids.clear();
    _anchor = null;
    notifyListeners();
  }

  /// Picks [id], or drops it; with Shift held, everything from the last one
  /// picked to [id] in [order] is picked.
  void toggle(String id, List<String> order) {
    final from = _anchor;
    if (HardwareKeyboard.instance.isShiftPressed && from != null) {
      final a = order.indexOf(from);
      final b = order.indexOf(id);
      if (a >= 0 && b >= 0) {
        ids.addAll(order.sublist(a < b ? a : b, (a < b ? b : a) + 1));
        notifyListeners();
        return;
      }
    }
    ids.contains(id) ? ids.remove(id) : ids.add(id);
    _anchor = id;
    notifyListeners();
  }

  void selectAll(Iterable<String> all) {
    ids.addAll(all);
    notifyListeners();
  }

  void clear() {
    ids.clear();
    _anchor = null;
    notifyListeners();
  }
}

/// The tick over a picked card, and its frame.
class SelectMark extends StatelessWidget {
  const SelectMark({super.key, required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? GrimoireColors.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 4,
        top: 4,
        child: IgnorePointer(
          child: Icon(
            selected ? Icons.check_box : Icons.check_box_outline_blank,
            color: selected ? GrimoireColors.accent : GrimoireColors.textMuted,
            size: 22,
          ),
        ),
      ),
    ],
  );
}

/// The button that starts picking [kind], or stops.
class SelectToggle extends StatelessWidget {
  const SelectToggle({super.key, required this.selection, required this.kind});

  final BulkSelection selection;
  final String kind;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selection,
    builder: (_, _) {
      final on = selection.isOn(kind);
      return OutlinedButton.icon(
        key: Key('select-$kind'),
        onPressed: () => on ? selection.stop() : selection.start(kind),
        icon: Icon(on ? Icons.close : Icons.checklist, size: 18),
        label: Text(on ? 'Done selecting' : 'Select'),
      );
    },
  );
}

/// What can be done with everything picked: tags added, books added to a
/// campaign, all of them edited. [all] lets everything be picked at once.
class BulkBar extends ConsumerStatefulWidget {
  const BulkBar({super.key, required this.selection, this.all, required this.onChanged});

  final BulkSelection selection;
  final List<String>? all;

  /// After something was saved, to show it.
  final VoidCallback onChanged;

  @override
  ConsumerState<BulkBar> createState() => _BulkBarState();
}

class _BulkBarState extends ConsumerState<BulkBar> {
  final _tags = TextEditingController();
  bool _busy = false;

  /// What the last action came to, said in the bar (a message at the foot of
  /// the window would cover it).
  String? _said;
  bool _bad = false;

  void _say(String text, {bool bad = false}) => setState(() {
    _said = text;
    _bad = bad;
  });

  @override
  void dispose() {
    _tags.dispose();
    super.dispose();
  }

  BulkSelection get s => widget.selection;

  Future<void> _addTags() async {
    final tags = [
      for (final t in _tags.text.split(','))
        if (t.trim().isNotEmpty) t.trim(),
    ];
    if (tags.isEmpty || s.ids.isEmpty) return;
    final problem = tags.map(tagProblem).whereType<String>().firstOrNull;
    if (problem != null) {
      _say(problem, bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await ref.read(activeClientProvider)!.bulkAddTags(s.kind!, [...s.ids], tags);
      _tags.clear();
      widget.onChanged();
      if (mounted) {
        _say(
          r.errors.isEmpty
              ? 'Tagged ${r.updated.length}.'
              : 'Tagged ${r.updated.length}; ${r.errors.length} could not be: ${r.errors.first.detail}',
          bad: r.errors.isNotEmpty,
        );
      }
    } on GrimoireException catch (e) {
      if (mounted) _say(describeError(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _merge() async {
    final done = await showMergeDialog(context, type: 'book', ids: [...s.ids]);
    if (done == null || !mounted) return;
    s.drop(done.removedIds);
    widget.onChanged();
    final n = done.removedIds.length;
    _say(
      done.action == 'merged'
          ? (n == 1 ? 'Merged 1 copy into the one kept.' : 'Merged $n copies into the one kept.')
          : (n == 1 ? 'Filed 1 as a version.' : 'Filed $n as versions.'),
    );
  }

  Future<void> _edit() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => BulkEditDialog(kind: s.kind!, ids: [...s.ids]),
    );
    if (saved == true) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) {
      if (!s.active) return const SizedBox.shrink();
      final n = s.ids.length;
      final books = s.kind == 'books';
      return Material(
        key: const Key('bulk-bar'),
        color: GrimoireColors.panel,
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                n == 1 ? '1 selected' : '$n selected',
                key: const Key('bulk-count'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  key: const Key('bulk-tags'),
                  controller: _tags,
                  decoration: const InputDecoration(hintText: 'Tags to add, a, b', isDense: true),
                  onSubmitted: (_) => _addTags(),
                ),
              ),
              OutlinedButton(
                key: const Key('bulk-add-tags'),
                onPressed: n == 0 || _busy ? null : _addTags,
                child: const Text('Add tags'),
              ),
              if (books)
                OutlinedButton(
                  key: const Key('bulk-campaign'),
                  onPressed: n == 0
                      ? null
                      : () => addManyToCampaign(
                          context,
                          type: 'book',
                          ids: [...s.ids],
                          name: n == 1 ? '1 book' : '$n books',
                          userId: ref.read(currentUserProvider).value?.id,
                        ),
                  child: const Text('Add to campaign…'),
                ),
              if (books && ref.watch(canManageDuplicatesProvider))
                Tooltip(
                  message: mergeSelectionProblem(n) ?? 'Merge the copies into one',
                  child: OutlinedButton(
                    key: const Key('bulk-merge'),
                    onPressed: mergeSelectionProblem(n) != null || _busy ? null : _merge,
                    child: const Text('Merge…'),
                  ),
                ),
              FilledButton(
                key: const Key('bulk-edit'),
                onPressed: n == 0 ? null : _edit,
                child: const Text('Edit…'),
              ),
              if (widget.all != null)
                TextButton(
                  key: const Key('bulk-all'),
                  onPressed: () => s.selectAll(widget.all!),
                  child: const Text('Select all'),
                ),
              TextButton(
                key: const Key('bulk-clear'),
                onPressed: n == 0 ? null : s.clear,
                child: const Text('Clear'),
              ),
              if (_said != null)
                Text(
                  _said!,
                  key: const Key('bulk-said'),
                  style: TextStyle(color: _bad ? GrimoireColors.danger : GrimoireColors.textDim),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The books or systems picked, edited one after another with the same
/// fields as their editors, values given to all of them at once, and saved
/// together (only what changed). Asks before leaving edits unsaved.
class BulkEditDialog extends ConsumerStatefulWidget {
  const BulkEditDialog({super.key, required this.kind, required this.ids});

  final String kind;
  final List<String> ids;

  @override
  ConsumerState<BulkEditDialog> createState() => _BulkEditDialogState();
}

class _BulkEditDialogState extends ConsumerState<BulkEditDialog> {
  List<Object>? _drafts;
  Object? _loadError;
  int _at = 0;
  bool _saving = false;
  String? _error;

  bool get _books => widget.kind == 'books';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = ref.read(activeClientProvider)!;
    try {
      final drafts = <Object>[
        for (final id in widget.ids)
          _books ? BookDraft(await client.book(id)) : SystemDraft(await client.system(id)),
      ];
      if (mounted) setState(() => _drafts = drafts);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  bool get _admin => ref.read(currentUserProvider).value?.role == 'admin';

  Map<String, Object?> _changes(Object d) =>
      d is BookDraft ? d.changes(admin: _admin) : (d as SystemDraft).changes(admin: _admin);

  String? _problem(Object d) => d is BookDraft ? d.problem : (d as SystemDraft).problem;

  String _name(Object d) => d is BookDraft ? d.book.title : (d as SystemDraft).system.name;

  String _id(Object d) => d is BookDraft ? d.book.id : (d as SystemDraft).system.id;

  int get _edited => _drafts?.where((d) => _changes(d).isNotEmpty).length ?? 0;

  Future<void> _close() async {
    if (_edited > 0 && !await confirmDiscard(context)) return;
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> _applyToAll() async {
    final current = _drafts![_at];
    final fields = _books ? bookCopyable(admin: _admin) : systemCopyable(admin: _admin);
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) =>
          _ApplyToAllDialog(fields: fields, from: _name(current), count: _drafts!.length - 1),
    );
    if (picked == null || picked.isEmpty) return;
    setState(() {
      for (final d in _drafts!) {
        if (identical(d, current)) continue;
        for (final f in picked) {
          d is BookDraft
              ? d.copyFrom(current as BookDraft, f)
              : (d as SystemDraft).copyFrom(current as SystemDraft, f);
        }
      }
    });
  }

  Future<void> _fetch() async {
    final d = _drafts![_at];
    final saved = await fetchMetadata(context, kind: widget.kind, id: _id(d), query: _name(d));
    if (saved == null || !mounted) return;
    setState(() => d is BookDraft ? d.merge(saved) : (d as SystemDraft).merge(saved));
  }

  Future<void> _save() async {
    final drafts = _drafts!;
    for (var i = 0; i < drafts.length; i++) {
      final problem = _problem(drafts[i]);
      if (problem != null) {
        setState(() {
          _at = i;
          _error = '${_name(drafts[i])}: $problem';
        });
        return;
      }
    }
    final items = [
      for (final d in drafts)
        if (_changes(d) case final c when c.isNotEmpty) {'id': _id(d), ...c},
    ];
    if (items.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final r = await ref.read(activeClientProvider)!.bulkUpdate(widget.kind, items);
      if (!mounted) return;
      if (r.errors.isNotEmpty) {
        setState(() {
          _saving = false;
          _error = [
            'Saved ${r.updated.length}; these were not:',
            for (final e in r.errors)
              '${drafts.where((d) => _id(d) == e.id).map(_name).firstOrNull ?? e.id}: ${e.detail}',
          ].join('\n');
        });
        return;
      }
      Navigator.pop(context, true);
      tell(context, 'Saved ${r.updated.length}.');
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final drafts = _drafts;
    final d = drafts?[_at];
    final canFetch =
        d != null &&
        (ref.watch(metadataSourcesProvider((kind: widget.kind, id: _id(d)))).value ??
                const <MetadataSource>[])
            .isNotEmpty;
    return AlertDialog(
      key: const Key('bulk-editor'),
      title: Row(
        children: [
          Expanded(
            child: Text(
              d == null ? 'Edit ${widget.ids.length}' : _name(d),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (drafts != null)
            Text(
              '${_at + 1} of ${drafts.length}',
              key: const Key('bulk-position'),
              style: const TextStyle(fontSize: 14, color: GrimoireColors.textMuted),
            ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 600,
        child: drafts == null
            ? (_loadError == null
                  ? const Center(child: CircularProgressIndicator())
                  : ErrorMessage(error: _loadError!, onRetry: _load))
            : CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
                      _at > 0 ? setState(() => _at--) : null,
                  const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () =>
                      _at < drafts.length - 1 ? setState(() => _at++) : null,
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          key: const Key('bulk-prev'),
                          tooltip: 'Previous (⌥←)',
                          onPressed: _at == 0 ? null : () => setState(() => _at--),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        IconButton(
                          key: const Key('bulk-next'),
                          tooltip: 'Next (⌥→)',
                          onPressed: _at == drafts.length - 1 ? null : () => setState(() => _at++),
                          icon: const Icon(Icons.chevron_right),
                        ),
                        const Spacer(),
                        if (canFetch)
                          TextButton.icon(
                            key: const Key('bulk-fetch'),
                            onPressed: _fetch,
                            icon: const Icon(Icons.cloud_download_outlined, size: 16),
                            label: const Text('Fetch metadata…'),
                          ),
                        if (drafts.length > 1)
                          OutlinedButton.icon(
                            key: const Key('bulk-apply-all'),
                            onPressed: _applyToAll,
                            icon: const Icon(Icons.copy_all, size: 16),
                            label: const Text('Apply to all…'),
                          ),
                      ],
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(top: 8),
                        child: d is BookDraft
                            ? BookFields(
                                key: ValueKey('bulk-${d.book.id}'),
                                draft: d,
                                onChanged: () => setState(() {}),
                              )
                            : SystemFields(
                                key: ValueKey('bulk-${(d! as SystemDraft).system.id}'),
                                draft: d as SystemDraft,
                                onChanged: () => setState(() {}),
                              ),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _error!,
                          key: const Key('bulk-error'),
                          style: const TextStyle(color: GrimoireColors.danger),
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(key: const Key('bulk-cancel'), onPressed: _close, child: const Text('Cancel')),
        FilledButton(
          key: const Key('bulk-save'),
          onPressed: drafts == null || _saving ? null : _save,
          child: Text(
            _saving
                ? 'Saving…'
                : _edited == 0
                ? 'Save all'
                : 'Save all ($_edited changed)',
          ),
        ),
      ],
    );
  }
}

class _ApplyToAllDialog extends StatefulWidget {
  const _ApplyToAllDialog({required this.fields, required this.from, required this.count});

  final List<String> fields;
  final String from;
  final int count;

  @override
  State<_ApplyToAllDialog> createState() => _ApplyToAllDialogState();
}

class _ApplyToAllDialogState extends State<_ApplyToAllDialog> {
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('apply-all-dialog'),
    title: const Text('Apply to all'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Give the other ${widget.count} the values ${widget.from} has now, for the '
              'fields ticked.',
              style: const TextStyle(color: GrimoireColors.textDim),
            ),
            for (final f in widget.fields)
              CheckboxListTile(
                key: Key('apply-$f'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _picked.contains(f),
                title: Text(fieldLabel(f)),
                onChanged: (v) => setState(() => v == true ? _picked.add(f) : _picked.remove(f)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('apply-all-go'),
        onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, {..._picked}),
        child: const Text('Apply'),
      ),
    ],
  );
}

/// Everything shown after many items changed at once.
void refreshAfterBulk(WidgetRef ref) {
  ref.invalidate(systemsProvider);
  ref.invalidate(systemProvider);
  ref.invalidate(shelfGroupsProvider);
  ref.invalidate(shelfPageProvider);
  ref.invalidate(shelfFacetsProvider);
  ref.invalidate(bookProvider);
  ref.invalidate(tagsInUseProvider);
}

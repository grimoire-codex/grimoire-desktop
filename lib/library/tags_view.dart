import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/settings_common.dart' show confirmAction;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/save_file.dart';
import 'browse_providers.dart';
import 'item_tile.dart';
import 'library_prefs.dart';
import 'library_view.dart' show GridGeometry;
import 'system_card.dart' show FavoriteHeart;
import 'system_filters.dart' show tell;

/// Every tag, with how many things carry it.
final allTagsProvider = FutureProvider.autoDispose<List<TagListItem>>(
  (ref) => ref.watch(activeClientProvider)!.tags(),
);

/// A tag's counts by kind and its tagged folders.
final tagDetailProvider = FutureProvider.autoDispose.family<TagItemsResponse, String>(
  (ref, internal) => ref.watch(activeClientProvider)!.tagItems(internal, limit: 0),
);

/// The tag groups in order: shared ones first, then each kind's own.
const tagCategories = {
  'shared': 'Shared',
  'system': 'Systems',
  'book': 'Books',
  'map': 'Maps',
  'token': 'Tokens',
  'audio': 'Audio',
  'model': 'Models',
};

/// Every tag, grouped and searched, and what carries the chosen one: each
/// kind of thing, and the folders tagged with it, to open or download. GMs
/// and admins rename and delete tags. Mirrors the web's TagsView.
class TagsView extends ConsumerStatefulWidget {
  const TagsView({super.key, this.tag});

  final String? tag;

  @override
  ConsumerState<TagsView> createState() => _TagsViewState();
}

class _TagsViewState extends ConsumerState<TagsView> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final tags = ref.watch(allTagsProvider);
    final prefs = ref.watch(libraryPrefsProvider);
    final favoritesOnly = prefs['tagsFavorites'] == true;
    final byCount = prefs['tagsSort'] == 'count';
    final favorites = ref.watch(favoritesProvider).value ?? const <String>{};
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 320,
          child: Material(
            color: GrimoireColors.sidebar,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Text('Tags', style: Theme.of(context).textTheme.headlineSmall),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    key: const Key('tags-filter'),
                    decoration: const InputDecoration(
                      hintText: 'Find a tag',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        key: const Key('tags-favorites'),
                        label: const Text('Favorites'),
                        selected: favoritesOnly,
                        onSelected: (v) =>
                            ref.read(libraryPrefsProvider.notifier).set('tagsFavorites', v),
                      ),
                      DropdownButton<bool>(
                        key: const Key('tags-sort'),
                        value: byCount,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: false, child: Text('A to Z')),
                          DropdownMenuItem(value: true, child: Text('Most used')),
                        ],
                        onChanged: (v) => ref
                            .read(libraryPrefsProvider.notifier)
                            .set('tagsSort', v == true ? 'count' : 'name'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AsyncBody(
                    value: tags,
                    onRetry: () => ref.invalidate(allTagsProvider),
                    data: (all) {
                      final shown =
                          [
                            for (final t in all)
                              if ((_q.isEmpty || t.display.toLowerCase().contains(_q)) &&
                                  (!favoritesOnly || favorites.contains('tag:${t.internal}')))
                                t,
                          ]..sort(
                            (a, b) => byCount && a.count != b.count
                                ? b.count.compareTo(a.count)
                                : compareNames(a.display, b.display),
                          );
                      if (shown.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            all.isEmpty ? 'No tags yet.' : 'No tags match.',
                            style: const TextStyle(color: GrimoireColors.textMuted),
                          ),
                        );
                      }
                      final folded = {...((prefs['tagsFolded'] as List?) ?? const [])};
                      return ListView(
                        padding: const EdgeInsets.only(bottom: 20),
                        children: [
                          for (final MapEntry(key: cat, value: label) in tagCategories.entries)
                            if ([
                                  for (final t in shown)
                                    if ((tagCategories.containsKey(t.category)
                                            ? t.category
                                            : 'shared') ==
                                        cat)
                                      t,
                                ]
                                case final group when group.isNotEmpty) ...[
                              ListTile(
                                key: Key('tag-group-$cat'),
                                dense: true,
                                leading: Icon(
                                  folded.contains(cat) ? Icons.chevron_right : Icons.expand_more,
                                  size: 18,
                                ),
                                title: Text(
                                  '$label · ${group.length}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: GrimoireColors.textMuted,
                                  ),
                                ),
                                onTap: () =>
                                    ref.read(libraryPrefsProvider.notifier).set('tagsFolded', [
                                      for (final c in folded)
                                        if (c != cat) c,
                                      if (!folded.contains(cat)) cat,
                                    ]),
                              ),
                              if (!folded.contains(cat))
                                for (final t in group)
                                  ListTile(
                                    key: Key('tag-${t.internal}'),
                                    dense: true,
                                    selected: t.internal == widget.tag,
                                    selectedTileColor: GrimoireColors.cardHover,
                                    title: Text(t.display),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${t.count}',
                                          style: const TextStyle(color: GrimoireColors.textMuted),
                                        ),
                                        FavoriteHeart(type: 'tag', id: t.internal, size: 14),
                                      ],
                                    ),
                                    onTap: () =>
                                        context.go('/tags?tag=${Uri.encodeComponent(t.internal)}'),
                                  ),
                            ],
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: widget.tag == null
              ? const Center(
                  child: Text(
                    'Pick a tag to see what carries it.',
                    style: TextStyle(color: GrimoireColors.textMuted),
                  ),
                )
              : _TagDetail(key: ValueKey(widget.tag), internal: widget.tag!),
        ),
      ],
    );
  }
}

class _TagDetail extends ConsumerWidget {
  const _TagDetail({super.key, required this.internal});

  final String internal;

  Future<void> _download(
    BuildContext context,
    WidgetRef ref,
    String name,
    Future<StreamedDownload> Function() open,
  ) async {
    try {
      final saved = await ref.read(saveStreamProvider)('$name.zip', () {
        tell(context, 'Downloading $name…');
        return open();
      });
      if (saved != null && context.mounted) tell(context, 'Saved to $saved');
    } on GrimoireException catch (e) {
      if (context.mounted) tell(context, describeError(e));
    } on FileSystemException catch (e) {
      if (context.mounted) tell(context, "Couldn't save the file: ${e.message}");
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, String display) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(current: display),
    );
    if (name == null || name == display || !context.mounted) return;
    final problem = tagProblem(name);
    if (problem != null) {
      tell(context, problem);
      return;
    }
    try {
      final r = await ref.read(activeClientProvider)!.renameTag(internal, name);
      ref.invalidate(allTagsProvider);
      if (context.mounted) {
        tell(context, 'Renamed to ${r.display}.');
        context.go('/tags?tag=${Uri.encodeComponent(r.internal)}');
      }
    } on GrimoireException catch (e) {
      if (context.mounted) tell(context, describeError(e));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, String display, int total) async {
    final ok = await confirmAction(
      context,
      title: 'Delete the tag $display?',
      message: 'It comes off the $total things that carry it. The things themselves stay.',
      action: 'Delete tag',
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(activeClientProvider)!.deleteTag(internal);
      ref.invalidate(allTagsProvider);
      if (context.mounted) {
        tell(context, 'Deleted the tag $display.');
        context.go('/tags');
      }
    } on GrimoireException catch (e) {
      if (context.mounted) tell(context, describeError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(tagDetailProvider(internal));
    final role = ref.watch(currentUserProvider).value?.role;
    final editor = role == 'admin' || role == 'gm';
    final client = ref.watch(activeClientProvider);
    return AsyncBody(
      value: detail,
      onRetry: () => ref.invalidate(tagDetailProvider(internal)),
      data: (d) => CustomScrollView(
        key: const Key('tag-detail'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(28, 20, 20, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(d.display, style: Theme.of(context).textTheme.headlineSmall),
                  ),
                  Text(
                    '${d.total} tagged',
                    key: const Key('tag-total'),
                    style: const TextStyle(color: GrimoireColors.textMuted),
                  ),
                  const SizedBox(width: 8),
                  FavoriteHeart(type: 'tag', id: internal),
                  IconButton(
                    key: const Key('tag-download'),
                    tooltip: 'Download all of it',
                    icon: const Icon(Icons.download_outlined, size: 20),
                    onPressed: () => _download(
                      context,
                      ref,
                      d.display,
                      () => client!.streamTagArchive('tag', internal),
                    ),
                  ),
                  if (editor) ...[
                    IconButton(
                      key: const Key('tag-rename'),
                      tooltip: 'Rename',
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () => _rename(context, ref, d.display),
                    ),
                    IconButton(
                      key: const Key('tag-delete'),
                      tooltip: 'Delete the tag',
                      color: GrimoireColors.danger,
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _delete(context, ref, d.display, d.total),
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final MapEntry(key: kind, value: heading) in itemKinds.entries)
            if ((d.counts[kind] ?? 0) > 0 || d.folders.any((f) => f.resourceType == kind)) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 16, 20, 4),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Text(heading, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(width: 8),
                      Text(
                        '${d.counts[kind] ?? 0}',
                        style: const TextStyle(color: GrimoireColors.textMuted),
                      ),
                      const Spacer(),
                      // Systems are records, not files: nothing to put in an archive.
                      if (kind != 'system')
                        IconButton(
                          key: Key('tag-download-$kind'),
                          tooltip: 'Download the ${heading.toLowerCase()}',
                          iconSize: 18,
                          icon: const Icon(Icons.download_outlined),
                          onPressed: () => _download(
                            context,
                            ref,
                            '${d.display} - $heading',
                            () =>
                                client!.streamTagArchive('tag_type', internal, resourceType: kind),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              for (final f in d.folders.where((f) => f.resourceType == kind))
                SliverToBoxAdapter(
                  child: _TaggedFolder(
                    internal: internal,
                    folder: f,
                    onDownload: () => _download(
                      context,
                      ref,
                      f.path.split('/').last,
                      () => client!.streamTagArchive(
                        'tag_folder',
                        internal,
                        resourceType: kind,
                        folder: f.path,
                      ),
                    ),
                  ),
                ),
              if ((d.counts[kind] ?? 0) > 0)
                SliverToBoxAdapter(
                  child: _PagedItems(
                    key: ValueKey('$internal-$kind'),
                    load: (offset) => client!
                        .tagItems(internal, resourceType: kind, offset: offset)
                        .then((r) => (items: r.items, total: r.counts[kind] ?? r.total)),
                  ),
                ),
            ],
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

typedef _Page = ({List<Object?> items, int total});

/// Items a page at a time, with a way to show more.
class _PagedItems extends StatefulWidget {
  const _PagedItems({super.key, required this.load});

  final Future<_Page> Function(int offset) load;

  @override
  State<_PagedItems> createState() => _PagedItemsState();
}

class _PagedItemsState extends State<_PagedItems> {
  final _items = <LibraryItem>[];
  int _total = 0;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await widget.load(_items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll([
          for (final i in p.items)
            if (i is Map) LibraryItem(i.cast<String, Object?>()),
        ]);
        _total = p.total;
      });
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 6, 28, 8),
    child: LayoutBuilder(
      builder: (context, box) {
        final g = GridGeometry(ViewMode.card, box.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: g.delegate,
              itemCount: _items.length,
              itemBuilder: (_, i) => LibraryItemTile(item: _items[i]),
            ),
            if (_error != null) ErrorMessage(error: _error!, onRetry: _more),
            if (_loading) const LinearProgressIndicator(),
            if (!_loading && _items.length < _total)
              TextButton(
                key: const Key('tag-more'),
                onPressed: _more,
                child: Text('Show more (${_total - _items.length} left)'),
              ),
          ],
        );
      },
    ),
  );
}

/// A folder carrying the tag: opened to show what is in it, or downloaded.
class _TaggedFolder extends StatefulWidget {
  const _TaggedFolder({required this.internal, required this.folder, required this.onDownload});

  final String internal;
  final TaggedFolder folder;
  final VoidCallback onDownload;

  @override
  State<_TaggedFolder> createState() => _TaggedFolderState();
}

class _TaggedFolderState extends State<_TaggedFolder> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final f = widget.folder;
    return Consumer(
      builder: (context, ref, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: Key('tag-folder-${f.path}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _open = !_open),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Row(
                        children: [
                          Icon(_open ? Icons.expand_more : Icons.chevron_right, size: 18),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.folder_outlined,
                            size: 16,
                            color: GrimoireColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Flexible(child: Text(f.path, overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 8),
                          Text(
                            '${f.count}',
                            style: const TextStyle(color: GrimoireColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Download the folder',
                  iconSize: 16,
                  icon: const Icon(Icons.download_outlined),
                  onPressed: widget.onDownload,
                ),
              ],
            ),
          ),
          if (_open)
            _PagedItems(
              key: ValueKey('folder-${f.path}'),
              load: (offset) => ref
                  .read(activeClientProvider)!
                  .tagFolderItems(widget.internal, f.resourceType, f.path, offset: offset)
                  .then((r) => (items: r.items, total: r.total)),
            ),
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.current});

  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('tag-rename-dialog'),
    title: const Text('Rename the tag'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('tag-rename-name'),
            controller: _name,
            autofocus: true,
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
          const SizedBox(height: 8),
          const Text(
            'If a tag of that name is already there, the two become one.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('tag-rename-save'),
        onPressed: () => Navigator.pop(context, _name.text.trim()),
        child: const Text('Rename'),
      ),
    ],
  );
}

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/save_file.dart';
import 'gallery_kind.dart';
import 'media_providers.dart';
import 'paged_items.dart';
import 'tag_editor.dart';
import '../widgets/compact.dart';

/// Whether the signed-in user may tag items and folders and fix a map's grid:
/// a GM or an admin, as the server requires.
bool canCurate(AuthMeResponse? me) => me?.role == 'admin' || me?.role == 'gm';

/// A collection's gallery: its folders, each opened to load its items a page
/// at a time, or the whole collection in one list. Opened at [folder] (`''`
/// for the whole collection). Mirrors the web's `GalleryLayout`.
class MediaGallery extends ConsumerStatefulWidget {
  const MediaGallery({super.key, required this.kind, this.folder = ''});

  final GalleryKind kind;
  final String folder;

  @override
  ConsumerState<MediaGallery> createState() => _MediaGalleryState();
}

class _MediaGalleryState extends ConsumerState<MediaGallery> {
  final _lists = <String, PagedItems>{};
  MediaFilter? _listsFor;
  String? _editingFolder;
  late final _search = TextEditingController(text: _view.filter.query);
  Timer? _debounce;

  GalleryKind get _kind => widget.kind;
  GalleryViewKey get _viewKey => (source: ref.read(activeSourceProvider)?.id ?? '', kind: _kind);
  GalleryViewState get _view => ref.read(galleryViewProvider(_viewKey));
  GalleryViewNotifier get _views => ref.read(galleryViewProvider(_viewKey).notifier);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    for (final l in _lists.values) {
      l.dispose();
    }
    super.dispose();
  }

  void _tell(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// The list for [folder] (null: the whole collection) under [filter]; the
  /// lists start again when the filter changes.
  PagedItems _list(MediaFilter filter, String? folder) {
    if (_listsFor != filter) {
      for (final l in _lists.values) {
        l.dispose();
      }
      _lists.clear();
      _listsFor = filter;
    }
    return _lists.putIfAbsent(folder ?? '\u0000all', () {
      final client = ref.read(activeClientProvider)!;
      return PagedItems((limit, offset) => _kind.page(client, filter, folder, limit, offset));
    });
  }

  void _setQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _views.setFilter(_view.filter.copyWith(query: v));
    });
  }

  void _openFolder(String path) {
    final route = path.isEmpty ? _kind.route : '${_kind.route}?folder=${Uri.encodeComponent(path)}';
    context.go(route);
  }

  void _openItem(GalleryItem item) =>
      context.push('${_kind.route}/${Uri.encodeComponent(item.id)}');

  Future<void> _download(String path, String name) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    try {
      final saved = await ref.read(saveStreamProvider)('$name.zip', () {
        _tell('Downloading $name…');
        return client.streamFolderArchive(_kind.archiveType, path);
      });
      if (saved != null && mounted) _tell('Saved to $saved');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    } on FileSystemException catch (e) {
      if (mounted) _tell("Couldn't save the file: ${e.message}");
    }
  }

  Future<void> _saveFolderTags(String path, List<String> tags) async {
    await _kind.setFolderTags(ref.read(activeClientProvider)!, path, tags);
    ref.invalidate(galleryFolderTagsProvider(_kind));
    ref.invalidate(tagsInUseProvider(_kind.type));
    if (mounted) setState(() => _editingFolder = null);
  }

  Future<void> _editFilter() => showDialog<void>(
    context: context,
    builder: (_) => _FilterDialog(kind: _kind, viewKey: _viewKey),
  );

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(galleryViewProvider(_viewKey));
    final filter = view.filter;
    final total = ref.watch(galleryTotalProvider(_kind));
    final groups = view.grouped
        ? ref.watch(galleryGroupsProvider((kind: _kind, filter: filter)))
        : null;
    final flat = view.grouped ? null : _list(filter, null);
    final folder = view.grouped ? widget.folder : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The flat list's count arrives with its first page.
        if (flat != null)
          ListenableBuilder(
            listenable: flat,
            builder: (_, _) => _header(view, total.value, null, flat, folder),
          )
        else
          _header(view, total.value, groups?.value, flat, folder),
        Expanded(
          child: view.grouped
              ? AsyncBody(
                  value: groups!,
                  onRetry: () =>
                      ref.invalidate(galleryGroupsProvider((kind: _kind, filter: filter))),
                  data: (g) => _grouped(view, g, folder),
                )
              : ListenableBuilder(listenable: flat!, builder: (_, _) => _flat(view, flat)),
        ),
      ],
    );
  }

  Widget _header(
    GalleryViewState view,
    int? total,
    FolderGroupsResponse? groups,
    PagedItems? flat,
    String folder,
  ) {
    final text = Theme.of(context).textTheme;
    final filter = view.filter;
    final trail = folderTrail(folder);
    int? shown;
    if (groups != null) {
      final level = galleryLevel(groups.groups, folder);
      shown = folder.isEmpty
          ? groups.total
          : level.own + level.folders.fold(0, (n, f) => n + f.count);
    } else if (flat?.total != null) {
      shown = flat!.total;
    }
    final subtitle = shown == null
        ? ''
        : folder.isNotEmpty
        ? _kind.count(shown)
        : total == null || shown == total
        ? '${_kind.count(shown)} in your collection'
        : 'Displaying $shown of ${_kind.count(total)} in your collection';
    final sorts = {..._kind.sorts, 'added_at': 'Date added'};
    final filtering = filter.tags.length + (filter.addedSince != null ? 1 : 0);
    return Padding(
      padding: EdgeInsets.fromLTRB(pageInset(context), 18, pageInset(context), 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (trail.isNotEmpty)
            Wrap(
              key: const Key('gallery-trail'),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  key: const Key('trail-root'),
                  onPressed: () => _openFolder(''),
                  child: Text(_kind.title),
                ),
                for (final (i, f) in trail.indexed) ...[
                  const Icon(Icons.chevron_right, size: 16, color: GrimoireColors.textMuted),
                  if (i == trail.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(f.name, style: const TextStyle(color: GrimoireColors.textDim)),
                    )
                  else
                    TextButton(
                      key: Key('trail-${f.path}'),
                      onPressed: () => _openFolder(f.path),
                      child: Text(f.name),
                    ),
                ],
              ],
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  trail.isEmpty ? _kind.title : trail.last.name,
                  style: text.headlineSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    subtitle,
                    key: const Key('gallery-subtitle'),
                    style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: isCompact(context) ? double.infinity : 260,
                child: TextField(
                  key: const Key('gallery-search'),
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: 'Filter ${_kind.many}…',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                  onChanged: _setQuery,
                ),
              ),
              DropdownButton<String>(
                key: const Key('gallery-sort'),
                value: sorts.containsKey(filter.sort) ? filter.sort : sorts.keys.first,
                underline: const SizedBox.shrink(),
                style: text.bodyMedium?.copyWith(color: GrimoireColors.text),
                items: [
                  for (final e in sorts.entries)
                    DropdownMenuItem(value: e.key, child: Text('Sort: ${e.value}')),
                ],
                onChanged: (v) => _views.setFilter(
                  // Newest first is what "date added" is for.
                  filter.copyWith(sort: v, order: v == 'added_at' ? 'desc' : 'asc'),
                ),
              ),
              IconButton(
                key: const Key('gallery-order'),
                tooltip: filter.order == 'asc' ? 'Ascending' : 'Descending',
                onPressed: () => _views.setFilter(
                  filter.copyWith(order: filter.order == 'asc' ? 'desc' : 'asc'),
                ),
                icon: Icon(
                  filter.order == 'asc' ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 18,
                ),
              ),
              Badge(
                isLabelVisible: filtering > 0,
                label: Text('$filtering'),
                child: OutlinedButton.icon(
                  key: const Key('gallery-filter'),
                  onPressed: _editFilter,
                  icon: const Icon(Icons.filter_list, size: 18),
                  label: const Text('Filter'),
                ),
              ),
              FilterChip(
                key: const Key('gallery-group'),
                label: const Text('Group by folder'),
                selected: view.grouped,
                showCheckmark: false,
                avatar: const Icon(Icons.folder_outlined, size: 16),
                onSelected: _views.setGrouped,
              ),
              SegmentedButton<GalleryLayout>(
                key: const Key('gallery-layout'),
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(
                    value: GalleryLayout.cards,
                    icon: Icon(Icons.grid_view, size: 18),
                    tooltip: 'Cards',
                  ),
                  ButtonSegment(
                    value: GalleryLayout.compact,
                    icon: Icon(Icons.apps, size: 18),
                    tooltip: 'Compact',
                  ),
                  ButtonSegment(
                    value: GalleryLayout.list,
                    icon: Icon(Icons.view_list, size: 18),
                    tooltip: 'List',
                  ),
                ],
                selected: {view.layout},
                onSelectionChanged: (s) => _views.setLayout(s.first),
              ),
              if (view.grouped && view.expanded.isNotEmpty)
                TextButton(
                  key: const Key('gallery-collapse'),
                  onPressed: _views.collapseAll,
                  child: const Text('Collapse all'),
                ),
              ...?_kind.headerActions?.call(),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- grouped

  Widget _empty(MediaFilter filter) => Center(
    child: Padding(
      padding: EdgeInsets.all(pageInset(context)),
      child: Text(
        filter.isFiltered ? 'No ${_kind.many} match your filter.' : _kind.emptyHint,
        key: const Key('gallery-empty'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: GrimoireColors.textMuted),
      ),
    ),
  );

  Widget _grouped(GalleryViewState view, FolderGroupsResponse groups, String folder) {
    final level = galleryLevel(groups.groups, folder);
    if (level.own == 0 && level.folders.isEmpty) return _empty(view.filter);
    final me = ref.watch(currentUserProvider).value;
    final info = ref.watch(galleryFolderTagsProvider(_kind)).value;
    final tags = info?.tags ?? const <String, List<String>>{};
    final frames = info?.frames ?? const <String>{};
    final slivers = <Widget>[];
    if (level.own > 0) {
      if (folder.isEmpty) {
        // Items at the collection's root fold like any folder.
        const key = 'own:';
        final open = view.expanded.contains(key);
        slivers.add(
          SliverToBoxAdapter(
            child: _SectionHeader(
              key: const Key('folder-own'),
              title: 'Not in a folder',
              count: _kind.count(level.own),
              open: open,
              onToggle: () => _views.toggle(key),
            ),
          ),
        );
        if (open) slivers.addAll(_items(view, folder));
      } else {
        slivers.add(
          SliverToBoxAdapter(
            child: _SectionHeader(
              key: const Key('folder-own'),
              title: 'Directly in ${folderTrail(folder).last.name}',
              count: _kind.count(level.own),
            ),
          ),
        );
        slivers.addAll(_items(view, folder));
      }
    }
    for (final f in level.folders) {
      final open = view.expanded.contains(f.path);
      slivers.add(
        SliverToBoxAdapter(
          child: _SectionHeader(
            key: Key('folder-${f.path}'),
            title: f.name,
            count: _kind.count(f.count),
            label: frames.contains(f.path) ? 'Frames' : null,
            open: open,
            onToggle: () => _views.toggle(f.path),
            actions: [
              IconButton(
                key: Key('folder-open-${f.path}'),
                tooltip: 'Open ${f.name}',
                onPressed: () => _openFolder(f.path),
                icon: const Icon(Icons.open_in_full, size: 16),
              ),
              if (canCurate(me) && _editingFolder != f.path)
                IconButton(
                  key: Key('folder-tags-edit-${f.path}'),
                  tooltip: (tags[f.path] ?? const []).isEmpty
                      ? 'Add tags to ${f.name}'
                      : 'Edit the tags of ${f.name}',
                  onPressed: () => setState(() => _editingFolder = f.path),
                  icon: const Icon(Icons.sell_outlined, size: 17),
                ),
              ...?_kind.folderActions?.call(f.path, f.name, view.filter),
              IconButton(
                key: Key('folder-download-${f.path}'),
                tooltip: 'Download all ${_kind.many} in ${f.name}',
                onPressed: () => _download(f.path, f.name),
                icon: const Icon(Icons.download_outlined, size: 18),
              ),
            ],
            below: _folderTags(f.path, tags),
          ),
        ),
      );
      if (!open) continue;
      if (f.groups.length == 1) {
        slivers.addAll(_items(view, f.groups.single.path));
        continue;
      }
      for (final g in f.groups) {
        final key = 'sub:${g.path}';
        final subOpen = view.expanded.contains(key);
        slivers.add(
          SliverToBoxAdapter(
            child: _SectionHeader(
              key: Key('sub-${g.path}'),
              title: g.label.isEmpty ? 'Directly in ${f.name}' : g.label,
              count: _kind.count(g.count),
              open: subOpen,
              indent: 24,
              onToggle: () => _views.toggle(key),
              actions: [
                if (g.label.isNotEmpty)
                  IconButton(
                    key: Key('folder-open-${g.path}'),
                    tooltip: 'Open ${g.label}',
                    onPressed: () => _openFolder(g.path),
                    icon: const Icon(Icons.open_in_full, size: 16),
                  ),
              ],
            ),
          ),
        );
        if (subOpen) slivers.addAll(_items(view, g.path, indent: 24));
      }
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 28)));
    return CustomScrollView(key: const Key('gallery-scroll'), slivers: slivers);
  }

  Widget? _folderTags(String path, Map<String, List<String>> tags) {
    final own = tags[path] ?? const <String>[];
    if (_editingFolder == path) {
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: TagEditor(
          key: Key('folder-tags-$path'),
          name: 'folder-tags',
          tags: own,
          onSave: (t) => _saveFolderTags(path, t),
          onCancel: () => setState(() => _editingFolder = null),
        ),
      );
    }
    if (own.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: TagChips(own, empty: ''),
    );
  }

  /// The slivers showing [folder]'s items, starting its first page.
  List<Widget> _items(GalleryViewState view, String folder, {double indent = 0}) {
    final list = _list(view.filter, folder);
    if (!list.started) WidgetsBinding.instance.addPostFrameCallback((_) => list.start());
    return [
      ListenableBuilder(
        listenable: list,
        builder: (_, _) => _itemSliver(view.layout, list, folder, indent),
      ),
    ];
  }

  // ------------------------------------------------------------------ flat

  Widget _flat(GalleryViewState view, PagedItems list) {
    if (!list.started) WidgetsBinding.instance.addPostFrameCallback((_) => list.start());
    if (list.total == 0) return _empty(view.filter);
    return CustomScrollView(
      key: const Key('gallery-scroll'),
      slivers: [
        _itemSliver(view.layout, list, '', 0),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  /// The cell after a list's last item while more are to come. Lists build
  /// their cells only as they scroll near, so this one being built is the
  /// moment to fetch the next page.
  Widget _more(PagedItems list, String folder) {
    if (list.error != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(list.error!, style: const TextStyle(color: GrimoireColors.danger)),
          ),
          TextButton(
            key: Key('more-retry-$folder'),
            onPressed: list.more,
            child: const Text('Try again'),
          ),
        ],
      );
    }
    if (!list.loading) WidgetsBinding.instance.addPostFrameCallback((_) => list.more());
    return Center(
      child: SizedBox.square(
        key: Key('more-$folder'),
        dimension: 20,
        child: const CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }

  Widget _itemSliver(GalleryLayout layout, PagedItems list, String folder, double indent) {
    final items = list.items;
    final padding = EdgeInsets.fromLTRB(28 + indent, 6, pageInset(context), 6);
    // Only once a page is in: the first is asked for as the folder opens.
    final tail = list.total != null && (list.hasMore || list.error != null) ? 1 : 0;
    if (layout == GalleryLayout.list) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.builder(
          itemCount: items.length + tail,
          itemBuilder: (_, i) => i == items.length
              ? Padding(padding: const EdgeInsets.all(8), child: _more(list, folder))
              : _ItemRow(item: items[i], kind: _kind, onOpen: _openItem),
        ),
      );
    }
    final compact = layout == GalleryLayout.compact;
    // A square item's picture is as tall as its card is wide.
    final width = _kind.square ? (compact ? 110.0 : 150.0) : (compact ? 150.0 : 220.0);
    final thumb = _kind.square ? width : (compact ? 96.0 : 140.0);
    return SliverPadding(
      padding: padding,
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: width,
          mainAxisExtent: thumb + (compact ? 50 : 62),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
        ),
        itemCount: items.length + tail,
        itemBuilder: (_, i) => i == items.length
            ? _more(list, folder)
            : _ItemCard(
                item: items[i],
                kind: _kind,
                thumbHeight: thumb,
                compact: compact,
                onOpen: _openItem,
              ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    super.key,
    required this.title,
    required this.count,
    this.label,
    this.open,
    this.onToggle,
    this.actions = const [],
    this.below,
    this.indent = 0,
  });

  final String title;
  final String count;

  /// A label after the count: `Frames` for a folder of token-editor frames.
  final String? label;

  /// Null for a section that doesn't fold.
  final bool? open;
  final VoidCallback? onToggle;
  final List<Widget> actions;
  final Widget? below;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final head = Row(
      children: [
        if (open != null)
          Icon(open! ? Icons.expand_more : Icons.chevron_right, size: 20)
        else
          const SizedBox(width: 4),
        const SizedBox(width: 6),
        const Icon(Icons.folder_outlined, size: 18, color: GrimoireColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 10),
              Text(count, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
              if (label != null) ...[const SizedBox(width: 8), TagLabel(label!)],
            ],
          ),
        ),
        ...actions,
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20 + indent, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: onToggle != null,
            expanded: open,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(6),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: head),
            ),
          ),
          if (below != null) Padding(padding: const EdgeInsets.only(left: 34), child: below),
          const Divider(height: 10),
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, required this.kind});

  final GalleryItem item;
  final GalleryKind kind;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: GrimoireColors.input,
      child: Center(
        child: Icon(
          item.isArchive
              ? Icons.folder_zip_outlined
              : item.isVideo
              ? Icons.movie_outlined
              : kind.icon,
          color: GrimoireColors.textMuted,
        ),
      ),
    );
    final image = item.thumbnail;
    if (image == null) return placeholder;
    return Image(
      image: image,
      fit: kind.square ? BoxFit.contain : BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
    child: Text(text, style: const TextStyle(fontSize: 10, color: Colors.white)),
  );
}

const _archiveColor = Color(0xE65A6EA0);
const _missingColor = Color(0xE6C8860A);
const _explicitColor = Color(0xD9B43C3C);

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.kind,
    required this.thumbHeight,
    required this.compact,
    required this.onOpen,
  });

  final GalleryItem item;
  final GalleryKind kind;
  final double thumbHeight;
  final bool compact;
  final ValueChanged<GalleryItem> onOpen;

  @override
  Widget build(BuildContext context) => Card(
    key: Key('gallery-item-${item.id}'),
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => onOpen(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: thumbHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Thumb(item: item, kind: kind),
                if (item.isArchive)
                  const Positioned(top: 6, left: 6, child: _Badge('Archive', _archiveColor)),
                if (item.isMissing)
                  const Positioned(bottom: 6, left: 6, child: _Badge('Missing', _missingColor)),
                if (item.isExplicit)
                  const Positioned(bottom: 6, right: 6, child: _Badge('18+', _explicitColor)),
                if (kind.itemActions != null)
                  Positioned(right: 6, bottom: 6, child: kind.itemActions!(item, card: true)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Text(
              item.name,
              maxLines: compact ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 12 : 13, fontWeight: FontWeight.w600),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
            child: Text(
              [item.details, if (item.versions > 0) '${item.versions + 1} versions'].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.kind, required this.onOpen});

  final GalleryItem item;
  final GalleryKind kind;
  final ValueChanged<GalleryItem> onOpen;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key('gallery-item-${item.id}'),
    onTap: () => onOpen(item),
    borderRadius: BorderRadius.circular(6),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              width: 56,
              height: 36,
              child: _Thumb(item: item, kind: kind),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: kind.twoLineRows
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, overflow: TextOverflow.ellipsis),
                      Text(
                        item.details,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                      ),
                    ],
                  )
                : Text(item.name, overflow: TextOverflow.ellipsis),
          ),
          if (item.isArchive) ...[const SizedBox(width: 6), const _Badge('Archive', _archiveColor)],
          if (item.isMissing) ...[const SizedBox(width: 6), const _Badge('Missing', _missingColor)],
          if (item.isExplicit) ...[const SizedBox(width: 6), const _Badge('18+', _explicitColor)],
          if (item.versions > 0) ...[
            const SizedBox(width: 10),
            Text(
              '${item.versions + 1} versions',
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
          ],
          if (kind.itemActions != null) ...[
            const SizedBox(width: 10),
            kind.itemActions!(item, card: false),
          ],
          if (!kind.twoLineRows) ...[
            const SizedBox(width: 16),
            SizedBox(
              width: 80,
              child: Text(
                item.details,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Filters a gallery by tag and by how recently items were added.
class _FilterDialog extends ConsumerStatefulWidget {
  const _FilterDialog({required this.kind, required this.viewKey});

  final GalleryKind kind;
  final GalleryViewKey viewKey;

  @override
  ConsumerState<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends ConsumerState<_FilterDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final views = ref.read(galleryViewProvider(widget.viewKey).notifier);
    final filter = ref.watch(galleryViewProvider(widget.viewKey)).filter;
    final tags = ref.watch(tagsInUseProvider(widget.kind.type));
    return AlertDialog(
      key: const Key('filter-dialog'),
      title: Text('Filter ${widget.kind.many}'),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const Key('filter-recent'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Recently added (last $recentlyAddedDays days)'),
              value: filter.addedSince != null,
              onChanged: (on) => views.setFilter(
                filter.copyWith(
                  addedSince: () =>
                      on ? DateTime.now().subtract(const Duration(days: recentlyAddedDays)) : null,
                ),
              ),
            ),
            const Divider(),
            const Text('Tags', style: TextStyle(fontWeight: FontWeight.w600)),
            const Text(
              'Show only what carries every tag ticked, its folders\' tags included.',
              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('filter-tag-search'),
              decoration: const InputDecoration(
                hintText: 'Find a tag',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: AsyncBody(
                value: tags,
                onRetry: () => ref.invalidate(tagsInUseProvider(widget.kind.type)),
                data: (all) {
                  final shown = [
                    for (final t in all)
                      if (_query.isEmpty || t.display.toLowerCase().contains(_query)) t,
                  ];
                  if (all.isEmpty) {
                    return Center(
                      child: Text(
                        'No ${widget.kind.many} carry tags yet.',
                        style: const TextStyle(color: GrimoireColors.textMuted),
                      ),
                    );
                  }
                  return ListView(
                    children: [
                      for (final t in shown)
                        CheckboxListTile(
                          key: Key('filter-tag-${t.display}'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Row(
                            children: [
                              Expanded(child: Text(t.display)),
                              Text(
                                '${t.count}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: GrimoireColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          value: filter.tags.contains(t.display),
                          onChanged: (on) {
                            final next = {...filter.tags};
                            on == true ? next.add(t.display) : next.remove(t.display);
                            views.setFilter(filter.copyWith(tags: next));
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('filter-clear'),
          onPressed: filter.tags.isEmpty && filter.addedSince == null
              ? null
              : () => views.setFilter(filter.copyWith(tags: const {}, addedSince: () => null)),
          child: const Text('Clear'),
        ),
        FilledButton(
          key: const Key('filter-done'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

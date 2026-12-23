import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../media/tag_editor.dart';
import '../settings/library_sections.dart' show RescanDialog;
import '../settings/scan_status.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/open_url.dart';
import '../widgets/save_file.dart';
import '../widgets/snippet_text.dart';
import 'book_tile.dart';
import 'compendium_view.dart';
import 'browse_providers.dart';
import 'bulk.dart';
import 'library_prefs.dart';
import 'library_providers.dart';
import 'library_view.dart';
import 'shelf_filters.dart';
import 'system_card.dart';
import 'system_editor.dart';
import 'system_filters.dart' show SystemToolbar, tell;
import '../widgets/compact.dart';

/// One game system: what it is, the games inside it, and its shelf of books
/// by category and folder (or as one list), sorted, filtered and searched.
/// Mirrors the web's SystemDetailView.
class SystemView extends ConsumerWidget {
  const SystemView({super.key, required this.systemId});

  final String systemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final system = ref.watch(systemProvider(systemId));
    return AsyncBody(
      value: system,
      onRetry: () => ref.invalidate(systemProvider(systemId)),
      data: (s) => _SystemPage(key: ValueKey(s.id), system: s),
    );
  }
}

class _SystemPage extends ConsumerStatefulWidget {
  const _SystemPage({super.key, required this.system});

  final SystemDetail system;

  @override
  ConsumerState<_SystemPage> createState() => _SystemPageState();
}

class _SystemPageState extends ConsumerState<_SystemPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _compendiumTab = false;

  /// Categories the reader opened or closed; the rest follow the default.
  final _cats = <String, bool>{};
  final _closedFolders = <String>{};
  String? _editingFolder;
  final _selection = BulkSelection();

  SystemDetail get system => widget.system;

  bool get _editor {
    final role = ref.read(currentUserProvider).value?.role;
    return role == 'admin' || role == 'gm';
  }

  String get _list => 'books:${system.id}';

  @override
  void initState() {
    super.initState();
    // Every tick shows at once, on the shelf and in the bar.
    _selection.addListener(_picked);
  }

  void _picked() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _selection.removeListener(_picked);
    _selection.dispose();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  bool get _searching => _query.length >= 2;

  Future<void> _download(String name, Future<StreamedDownload> Function() open) async {
    try {
      final saved = await ref.read(saveStreamProvider)('$name.zip', () {
        tell(context, 'Downloading $name…');
        return open();
      });
      if (saved != null && mounted) tell(context, 'Saved to $saved');
    } on GrimoireException catch (e) {
      if (mounted) tell(context, describeError(e));
    } on FileSystemException catch (e) {
      if (mounted) tell(context, "Couldn't save the file: ${e.message}");
    }
  }

  Future<void> _rescan(String? scope) async {
    final mode = await showDialog<String>(context: context, builder: (_) => const RescanDialog());
    if (mode == null || !mounted) return;
    final error = await ref.read(scanProvider.notifier).start(mode, scope: scope);
    if (!mounted) return;
    tell(context, error ?? 'Rescanning ${scope ?? system.name}…');
  }

  Future<void> _saveFolderTags(String path, List<String> tags) async {
    try {
      await ref.read(activeClientProvider)!.setBookFolderTags(system.id, path, tags);
      ref.invalidate(bookFolderTagsProvider(system.id));
      if (mounted) setState(() => _editingFolder = null);
    } on GrimoireException catch (e) {
      if (mounted) tell(context, describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentUserProvider).value?.role;
    final onServer = ref.watch(onServerProvider);
    final admin = onServer && role == 'admin';
    final prefs = ref.watch(libraryPrefsProvider);
    final mode = ViewMode.parse(prefs['bookView']);
    final grouped = prefs['booksGrouped'] != false;
    final state = openingState(ref, _list, 'books', start: const SortFilterState(sort: 'title'));
    final now = ref.watch(shelfClockProvider(system.id));
    final query = ShelfQuery.from(
      state.copyWith(filters: {...state.filters}..remove('search')),
      now: now,
    );
    final facets = ref.watch(shelfFacetsProvider(system.id)).value ?? const ShelfFacetsResponse();
    final groups = ref.watch(shelfGroupsProvider((systemId: system.id, query: query)));
    final compendium = ref.watch(compendiumProvider(system.id)).value;
    final container = system.containerKind.isNotEmpty;
    final folderTags = onServer
        ? ref.watch(bookFolderTagsProvider(system.id)).value ?? const <String, List<String>>{}
        : const <String, List<String>>{};

    final editor = onServer && (role == 'admin' || role == 'gm');
    final body = LayoutBuilder(
      builder: (context, box) {
        final c = _ShelfContext(
          query: query,
          state: state,
          width: box.maxWidth - pageInset(context) * 2,
          mode: mode,
          admin: admin,
          editor: editor,
          onServer: onServer,
          folderTags: folderTags,
          selection: _selection,
        );
        return CustomScrollView(
          key: const Key('system-scroll'),
          slivers: [
            SliverToBoxAdapter(child: _header(context, onServer, admin)),
            if (hasCompendium(compendium)) SliverToBoxAdapter(child: _tabs()),
            if (_compendiumTab && compendium != null)
              SliverToBoxAdapter(
                child: CompendiumTab(systemId: system.id, summary: compendium),
              )
            else ...[
              if (system.children.isNotEmpty)
                ..._children(c, box.maxWidth - pageInset(context) * 2),
              if (!container || (groups.value?.total ?? 0) > 0 || state.activeCount > 0)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pageInset(context), 16, pageInset(context), 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        HeadingRow(
                          heading: Row(
                            children: [
                              Text(
                                container ? 'Shared books' : 'Books',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${groups.value?.total ?? ''}',
                                key: const Key('shelf-total'),
                                style: const TextStyle(color: GrimoireColors.textMuted),
                              ),
                            ],
                          ),
                          controls: [
                            SizedBox(
                              width: isCompact(context) ? double.infinity : 280,
                              child: TextField(
                                key: const Key('system-search'),
                                controller: _search,
                                decoration: InputDecoration(
                                  hintText: 'Search ${system.name}',
                                  prefixIcon: const Icon(Icons.search, size: 18),
                                  isDense: true,
                                  suffixIcon: _search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: 'Clear',
                                          icon: const Icon(Icons.close, size: 16),
                                          onPressed: () {
                                            _search.clear();
                                            setState(() => _query = '');
                                          },
                                        ),
                                ),
                                onChanged: _onSearch,
                              ),
                            ),
                          ],
                        ),
                        if (!_searching)
                          BookToolbar(
                            trailing: [
                              if (editor) SelectToggle(selection: _selection, kind: 'books'),
                            ],
                            list: _list,
                            state: state,
                            facets: facets,
                            viewMode: mode,
                            onViewMode: (m) =>
                                ref.read(libraryPrefsProvider.notifier).set('bookView', m.name),
                            grouped: grouped,
                            onGrouped: (v) =>
                                ref.read(libraryPrefsProvider.notifier).set('booksGrouped', v),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_searching)
                ..._searchSlivers(c)
              else if (!container || (groups.value?.total ?? 0) > 0 || state.activeCount > 0)
                ..._shelfSlivers(c, groups, grouped),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        );
      },
    );
    final games = [
      for (final g in system.children)
        if (g.containerKind.isEmpty) g.id,
    ];
    return Column(
      children: [
        Expanded(child: body),
        BulkBar(
          selection: _selection,
          all: _selection.isOn('systems') ? games : null,
          onChanged: () => refreshAfterBulk(ref),
        ),
      ],
    );
  }

  Widget _tabs() => Padding(
    padding: EdgeInsets.fromLTRB(pageInset(context), 8, pageInset(context), 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: SegmentedButton<bool>(
        key: const Key('system-tabs'),
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: false,
            label: Text('Books', key: Key('tab-books')),
            icon: Icon(Icons.menu_book_outlined, size: 16),
          ),
          ButtonSegment(
            value: true,
            label: Text('Compendium', key: Key('tab-compendium')),
            icon: Icon(Icons.auto_stories_outlined, size: 16),
          ),
        ],
        selected: {_compendiumTab},
        onSelectionChanged: (v) => setState(() => _compendiumTab = v.first),
      ),
    ),
  );

  /// The games inside a system. A container's are searched, sorted, filtered
  /// and drawn as the library's grid is; another system's just listed.
  List<Widget> _children(_ShelfContext c, double width) {
    if (system.containerKind.isEmpty) {
      return [
        _SectionHeader('Games', system.children.length),
        SliverToBoxAdapter(child: SystemGrid(systems: system.children, shrinkWrap: true)),
      ];
    }
    final list = 'children:${system.id}';
    final state = openingState(ref, list, 'systems');
    final favorites = ref.watch(favoritesProvider).value ?? const <String>{};
    final mode = ViewMode.parse(ref.watch(libraryPrefsProvider)['systemView']);
    final shown = applySystemSortFilter(
      system.children,
      state,
      isFavorite: (id) => favorites.contains('system:$id'),
    );
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 4),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              HeadingRow(
                heading: Row(
                  children: [
                    Text('Games', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 8),
                    Text(
                      shown.length == system.children.length
                          ? '${shown.length}'
                          : '${shown.length} of ${system.children.length}',
                      key: const Key('children-count'),
                      style: const TextStyle(color: GrimoireColors.textMuted),
                    ),
                  ],
                ),
                controls: [
                  SizedBox(
                    width: isCompact(context) ? double.infinity : 240,
                    child: TextField(
                      key: const Key('children-search'),
                      decoration: const InputDecoration(
                        hintText: 'Search these games',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) => ref
                          .read(listSortFilterProvider.notifier)
                          .set(list, state.withFilter('search', v)),
                    ),
                  ),
                ],
              ),
              SystemToolbar(
                trailing: [if (c.editor) SelectToggle(selection: _selection, kind: 'systems')],
                list: list,
                scope: 'systems',
                state: state,
                systems: system.children,
                viewMode: mode,
                onViewMode: (m) =>
                    ref.read(libraryPrefsProvider.notifier).set('systemView', m.name),
              ),
            ],
          ),
        ),
      ),
      if (shown.isEmpty)
        const SliverToBoxAdapter(child: _Quiet('No games match these filters.'))
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pageInset(context), 8, pageInset(context), 12),
          sliver: SliverGrid.builder(
            gridDelegate: GridGeometry(mode, width).delegate,
            itemCount: shown.length,
            itemBuilder: (_, i) => SystemCard(
              key: ValueKey(shown[i].id),
              system: shown[i],
              mode: mode,
              selected: _selection.isOn('systems') && shown[i].containerKind.isEmpty
                  ? _selection.ids.contains(shown[i].id)
                  : null,
              onSelect: () => _selection.toggle(shown[i].id, [
                for (final g in shown)
                  if (g.containerKind.isEmpty) g.id,
              ]),
            ),
          ),
        ),
    ];
  }

  // ------------------------------------------------------------ the header

  Widget _header(BuildContext context, bool onServer, bool admin) {
    final text = Theme.of(context).textTheme;
    final meta = [
      if (system.publishers.isNotEmpty) system.publishers.map((p) => p.name).join(', '),
      if (system.parentSystem.isNotEmpty) system.parentSystem,
      if (system.systemFamily.isNotEmpty) system.systemFamily,
      if (system.edition.isNotEmpty) system.edition,
      if (system.license.isNotEmpty) system.license,
      if (system.year != null) '${system.year}',
    ];
    final back = system.parentId == null
        ? (
            label: system.gameType == 'wargame' ? 'Armory' : 'Library',
            to: system.gameType == 'wargame' ? '/armory' : '/library',
          )
        : (
            label: system.parentName.isEmpty ? 'Back' : system.parentName,
            to: '/system/${Uri.encodeComponent(system.parentId!)}',
          );
    final links = [
      for (final l in system.urls)
        (label: l.label.isEmpty ? l.url : l.label, url: l.url, builder: false),
      for (final l in system.characterBuilderUrls)
        (label: l.label.isEmpty ? 'Character builder' : l.label, url: l.url, builder: true),
    ];
    final pinned = (ref.watch(pinsProvider('systems')).value ?? const <PinOut>[]).any(
      (p) => p.target == system.id,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(pageInset(context, wide: 20), 16, pageInset(context), 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: () => context.go(back.to),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: Text(back.label),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeadingRow(
                  align: CrossAxisAlignment.start,
                  heading: Text(system.name, style: text.headlineSmall),
                  controls: [
                    if (onServer) ...[
                      FavoriteHeart(type: 'system', id: system.id),
                      IconButton(
                        key: const Key('system-pin'),
                        tooltip: pinned ? 'Unpin from the library' : 'Pin to the library',
                        color: pinned ? GrimoireColors.accent : null,
                        icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 20),
                        onPressed: () async {
                          final error = await ref
                              .read(pinsProvider('systems').notifier)
                              .toggle(system.id);
                          if (error != null && mounted) tell(this.context, error);
                        },
                      ),
                      IconButton(
                        key: const Key('system-download'),
                        tooltip: 'Download all its books',
                        icon: const Icon(Icons.download_outlined, size: 20),
                        onPressed: () => _download(
                          system.name,
                          () => ref
                              .read(activeClientProvider)!
                              .streamBookArchive('system', system.id),
                        ),
                      ),
                    ],
                    if (onServer && _editor && !system.isSystemAgnostic && !system.isOnePage)
                      IconButton(
                        key: const Key('system-edit'),
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => showDialog<bool>(
                          context: context,
                          builder: (_) => SystemEditorDialog(system: system),
                        ),
                      ),
                    if (admin)
                      IconButton(
                        key: const Key('system-rescan'),
                        tooltip: 'Rescan its folder',
                        icon: const Icon(Icons.sync, size: 20),
                        onPressed: () => _rescan(system.scopePath),
                      ),
                    if (links.isNotEmpty)
                      PopupMenuButton<String>(
                        key: const Key('system-links'),
                        tooltip: 'Links',
                        icon: const Icon(Icons.link, size: 20),
                        onSelected: (url) {
                          final uri = Uri.tryParse(url);
                          if (uri != null) ref.read(openUrlProvider)(uri);
                        },
                        itemBuilder: (_) => [
                          for (final l in links)
                            PopupMenuItem(
                              value: l.url,
                              child: Row(
                                children: [
                                  Icon(
                                    l.builder ? Icons.person_add_alt : Icons.open_in_new,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(child: Text(l.label, overflow: TextOverflow.ellipsis)),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta.join(' · '),
                    style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                  ),
                if ((system.description ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: _Description(system.description!.trim()),
                  ),
                ],
                if (system.genres.isNotEmpty || system.tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final g in system.genres)
                        Chip(
                          label: Text(g, style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                        ),
                      for (final t in system.tags) TagLabel(t),
                    ],
                  ),
                ],
                if (system.diceMaterials.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Plays with: ${system.diceMaterials.join(', ')}',
                      style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ the shelf

  List<Widget> _shelfSlivers(
    _ShelfContext c,
    AsyncValue<ShelfGroupsResponse> groups,
    bool grouped,
  ) {
    if (groups.hasError && !groups.hasValue) {
      return [
        SliverToBoxAdapter(
          child: ErrorMessage(
            error: groups.error!,
            onRetry: () =>
                ref.invalidate(shelfGroupsProvider((systemId: system.id, query: c.query))),
          ),
        ),
      ];
    }
    final g = groups.value;
    if (g == null) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (g.total == 0) {
      final filtered = c.state.activeCount > 0;
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                Text(
                  filtered ? 'No books match these filters.' : 'No books here yet.',
                  style: const TextStyle(color: GrimoireColors.textMuted),
                ),
                if (filtered)
                  TextButton(
                    key: const Key('shelf-clear'),
                    onPressed: () => ref
                        .read(listSortFilterProvider.notifier)
                        .set(_list, c.state.copyWith(filters: const {})),
                    child: const Text('Clear filters'),
                  ),
              ],
            ),
          ),
        ),
      ];
    }
    if (!grouped) return [_books(c, null, '', g.total, 0)];
    final roots = buildShelf(g.groups, sort: c.query.sort, order: c.query.order);
    final closed = defaultClosedCategories({for (final e in roots.entries) e.key: e.value.count});
    return [
      for (final cat in orderCategories(roots.keys, system.gameType))
        ..._category(c, roots[cat]!, open: _cats[cat] ?? !closed.contains(cat)),
    ];
  }

  List<Widget> _category(_ShelfContext c, ShelfNode node, {required bool open}) {
    final label = shelfCategoryLabel(
      node.category,
      folderName: categoryFolderName(node, depth: system.categoryDepth),
    );
    return [
      SliverToBoxAdapter(
        child: _NodeHeader(
          key: Key('cat-${node.category}'),
          label: label,
          count: node.count,
          depth: 0,
          open: open,
          onToggle: () => setState(() => _cats[node.category] = !open),
          onDownload: c.onServer
              ? () => _download(
                  '${system.name} - $label',
                  () => ref
                      .read(activeClientProvider)!
                      .streamBookArchive('system_category', system.id, category: node.category),
                )
              : null,
          onRescan: c.admin
              ? () => _rescan(
                  nodeScope(node, depth: system.categoryDepth, fallback: system.scopePath),
                )
              : null,
        ),
      ),
      if (open) ..._node(c, node, 0),
    ];
  }

  List<Widget> _node(_ShelfContext c, ShelfNode node, int depth) => [
    for (final folder in orderedFolders(node, sort: c.query.sort, order: c.query.order))
      ..._folder(c, folder, depth + 1),
    if (node.direct > 0) _books(c, node.category, node.path, node.direct, depth),
  ];

  List<Widget> _folder(_ShelfContext c, ShelfNode node, int depth) {
    final key = node.key;
    final open = !_closedFolders.contains(key);
    final tagPath = _tagPath(node);
    final tags = c.folderTags[tagPath] ?? const <String>[];
    final editing = _editingFolder == tagPath;
    return [
      SliverToBoxAdapter(
        child: _NodeHeader(
          key: Key('folder-${node.category}/${node.path}'),
          label: node.name,
          count: node.count,
          depth: depth,
          open: open,
          folder: true,
          tags: tags,
          onToggle: () =>
              setState(() => open ? _closedFolders.add(key) : _closedFolders.remove(key)),
          onEditTags: c.editor ? () => setState(() => _editingFolder = tagPath) : null,
          onDownload: c.onServer
              ? () => _download(
                  node.name,
                  () => ref
                      .read(activeClientProvider)!
                      .streamBookArchive(
                        'book_folder',
                        system.id,
                        category: node.category,
                        folder: node.path,
                      ),
                )
              : null,
          onRescan: c.admin
              ? () => _rescan(
                  nodeScope(node, depth: system.categoryDepth, fallback: system.scopePath),
                )
              : null,
        ),
      ),
      if (editing)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pageInset(context) + depth * 18, 0, pageInset(context), 8),
          sliver: SliverToBoxAdapter(
            child: TagEditor(
              name: node.name,
              tags: tags,
              onSave: (t) => _saveFolderTags(tagPath, t),
              onCancel: () => setState(() => _editingFolder = null),
            ),
          ),
        ),
      if (open) ..._node(c, node, depth),
    ];
  }

  /// Where a folder's tags are kept: `{system}/{category}/{folder path}`.
  String _tagPath(ShelfNode node) => '${system.id}/${node.category}/${node.path}';

  Widget _books(_ShelfContext c, String? category, String folder, int count, int depth) =>
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pageInset(context) + depth * 18, 6, pageInset(context), 18),
        sliver: SliverGrid.builder(
          gridDelegate: GridGeometry(c.mode, c.width - depth * 18).delegate,
          itemCount: count,
          itemBuilder: (context, i) => _ShelfBookAt(
            pageKey: (
              systemId: system.id,
              query: c.query,
              category: category,
              folder: category == null ? null : folder,
              page: i ~/ shelfPageSize,
            ),
            at: i % shelfPageSize,
            mode: c.mode,
            showCategory: category == null,
            selection: c.selection,
          ),
        ),
      );

  // ------------------------------------------------------------ search

  List<Widget> _searchSlivers(_ShelfContext c) {
    final books = ref.watch(
      shelfSearchProvider((systemId: system.id, query: ShelfQuery(q: _query))),
    );
    final pages = ref.watch(systemSearchProvider((systemId: system.id, query: _query)));
    return [
      _SectionHeader('Matching books', books.value?.total ?? 0),
      if (books.value case final page?)
        page.books.isEmpty
            ? const SliverToBoxAdapter(child: _Quiet('No book titles match.'))
            : SliverPadding(
                padding: EdgeInsets.fromLTRB(pageInset(context), 6, pageInset(context), 12),
                sliver: SliverGrid.builder(
                  gridDelegate: GridGeometry(c.mode, c.width).delegate,
                  itemCount: page.books.length,
                  itemBuilder: (_, i) =>
                      BookTile(key: ValueKey(page.books[i].id), book: page.books[i], mode: c.mode),
                ),
              )
      else if (books.hasError)
        SliverToBoxAdapter(child: ErrorMessage(error: books.error!))
      else
        const SliverToBoxAdapter(child: LinearProgressIndicator()),
      _SectionHeader('In the pages', pages.value?.results.length ?? 0),
      if (pages.value case final found?)
        found.results.isEmpty
            ? const SliverToBoxAdapter(child: _Quiet('Nothing in the text matches.'))
            : SliverList.builder(
                itemCount: found.results.length,
                itemBuilder: (context, i) {
                  final hit = found.results[i];
                  return ListTile(
                    key: Key('hit-${hit.id}-${hit.pageNumber}'),
                    contentPadding: EdgeInsets.symmetric(horizontal: pageInset(context)),
                    title: Text('${hit.title} · page ${hit.pageNumber}'),
                    subtitle: SnippetText(hit.snippet),
                    onTap: () =>
                        context.push('/read/${Uri.encodeComponent(hit.id)}?page=${hit.pageNumber}'),
                  );
                },
              )
      else if (pages.hasError)
        SliverToBoxAdapter(child: ErrorMessage(error: pages.error!))
      else
        const SliverToBoxAdapter(child: LinearProgressIndicator()),
    ];
  }
}

/// What every part of a shelf needs to know to draw itself.
class _ShelfContext {
  const _ShelfContext({
    required this.query,
    required this.state,
    required this.width,
    required this.mode,
    required this.admin,
    required this.editor,
    required this.onServer,
    required this.folderTags,
    required this.selection,
  });

  final ShelfQuery query;
  final SortFilterState state;

  /// The shelf's width inside its margins.
  final double width;
  final ViewMode mode;
  final bool admin;
  final bool editor;
  final bool onServer;
  final Map<String, List<String>> folderTags;
  final BulkSelection selection;
}

/// The book at [at] of its page of a shelf node, loading that page when needed.
class _ShelfBookAt extends ConsumerWidget {
  const _ShelfBookAt({
    required this.pageKey,
    required this.at,
    required this.mode,
    required this.showCategory,
    required this.selection,
  });

  final ShelfPageKey pageKey;
  final int at;
  final ViewMode mode;
  final bool showCategory;
  final BulkSelection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(shelfPageProvider(pageKey));
    final books = page.value?.books;
    if (books == null || at >= books.length) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: GrimoireColors.card,
          borderRadius: BorderRadius.circular(mode == ViewMode.list ? 8 : 6),
        ),
      );
    }
    final book = books[at];
    return BookTile(
      key: ValueKey(book.id),
      book: book,
      mode: mode,
      showCategory: showCategory,
      selected: selection.isOn('books') ? selection.ids.contains(book.id) : null,
      // A Shift range runs through the page of the shelf it is on.
      onSelect: () => selection.toggle(book.id, [for (final b in books) b.id]),
    );
  }
}

/// A category's or a folder's heading: open or closed, how many books, and
/// what can be done with all of them.
class _NodeHeader extends StatelessWidget {
  const _NodeHeader({
    super.key,
    required this.label,
    required this.count,
    required this.depth,
    required this.open,
    required this.onToggle,
    this.folder = false,
    this.tags = const [],
    this.onEditTags,
    this.onDownload,
    this.onRescan,
  });

  final String label;
  final int count;
  final int depth;
  final bool open;
  final bool folder;
  final List<String> tags;
  final VoidCallback onToggle;
  final VoidCallback? onEditTags;
  final VoidCallback? onDownload;
  final VoidCallback? onRescan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20.0 + depth * 18, folder ? 2 : 14, 20, 2),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Icon(open ? Icons.expand_more : Icons.chevron_right, size: 18),
                  const SizedBox(width: 4),
                  if (folder) ...[
                    const Icon(Icons.folder_outlined, size: 16, color: GrimoireColors.textMuted),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: folder ? 14 : 16,
                        fontWeight: folder ? FontWeight.w500 : FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('$count', style: const TextStyle(color: GrimoireColors.textMuted)),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Flexible(child: TagChips(tags)),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (onEditTags != null)
          IconButton(
            tooltip: 'Edit folder tags',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.sell_outlined),
            onPressed: onEditTags,
          ),
        if (onDownload != null)
          IconButton(
            tooltip: 'Download $label',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.download_outlined),
            onPressed: onDownload,
          ),
        if (onRescan != null)
          IconButton(
            tooltip: 'Rescan $label',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.sync),
            onPressed: onRescan,
          ),
      ],
    ),
  );
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pageInset(context), 4, pageInset(context), 12),
    child: Text(text, style: const TextStyle(color: GrimoireColors.textMuted)),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 4),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(width: 8),
            Text('$count', style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted)),
          ],
        ),
      ),
    );
  }
}

class _Description extends StatefulWidget {
  const _Description(this.text);

  final String text;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(color: GrimoireColors.textDim);
    final long = widget.text.length > 360;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          style: style,
          maxLines: _open || !long ? null : 4,
          overflow: _open || !long ? null : TextOverflow.ellipsis,
        ),
        if (long)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => setState(() => _open = !_open),
            child: Text(_open ? 'Show less' : 'Show more'),
          ),
      ],
    );
  }
}

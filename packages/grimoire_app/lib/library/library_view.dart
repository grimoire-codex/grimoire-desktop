import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/shortcut.dart';
import '../app/theme.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'browse_providers.dart';
import 'bulk.dart';
import 'letter_rail.dart';
import 'library_prefs.dart';
import 'library_providers.dart';
import 'reading.dart';
import 'system_card.dart';
import 'system_filters.dart';
import '../widgets/compact.dart';

export 'system_card.dart' show systemSubtitle;

/// Cover grid geometry shared by systems and books.
const coverGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 176,
  mainAxisSpacing: 20,
  crossAxisSpacing: 16,
  childAspectRatio: 0.6,
);

/// A grid's geometry at one width: how many across, and how tall a row is,
/// so a jump to any item can be worked out without building it.
class GridGeometry {
  GridGeometry(ViewMode mode, double width)
    : list = mode == ViewMode.list,
      columns = mode == ViewMode.list
          ? 1
          : math.max(1, (width / (_extent(mode) + _spacing(mode))).ceil()),
      _width = width,
      _mode = mode;

  final bool list;
  final int columns;
  final double _width;

  double get width => _width;
  final ViewMode _mode;

  static double _extent(ViewMode m) => m == ViewMode.compact ? 120 : 176;
  static double _spacing(ViewMode m) => m == ViewMode.compact ? 12 : 16;
  static double _runSpacing(ViewMode m) => m == ViewMode.compact ? 14 : 20;
  static const listRow = 60.0;
  static const listGap = 8.0;

  double get _childWidth => (_width - _spacing(_mode) * (columns - 1)) / columns;
  double get _childHeight => _childWidth / (_mode == ViewMode.compact ? 0.62 : 0.6);

  /// The height of a row and the gap under it.
  double get stride => list ? listRow + listGap : _childHeight + _runSpacing(_mode);

  /// How far below the grid's top item [index] starts.
  double offsetOf(int index) => (index ~/ columns) * stride;

  /// The first item in view [scrolled] below the grid's top.
  int indexAt(double scrolled) => scrolled <= 0 ? 0 : (scrolled / stride).floor() * columns;

  SliverGridDelegate get delegate => SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: list ? listGap : _runSpacing(_mode),
    crossAxisSpacing: _spacing(_mode),
    mainAxisExtent: list ? listRow : _childHeight,
  );
}

/// The open library's game systems: role-playing games ([gameType] `ttrpg`) or
/// wargames (`wargame`, the Armory). Search, sort and filters (kept for the
/// session, and saved by name on a server), pins, special collections, the
/// letter rail, and three ways to draw the cards. Mirrors the web's LibraryView.
class LibraryView extends ConsumerStatefulWidget {
  const LibraryView({super.key, required this.gameType, required this.title});

  final String gameType;
  final String title;

  @override
  ConsumerState<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends ConsumerState<LibraryView> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'system search');
  final _gridKey = GlobalKey();
  final _selection = BulkSelection();
  GridGeometry? _geometry;
  int _current = 0;

  String get _list => 'systems:${widget.gameType}';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_spy);
    _search.text = ref.read(listSortFilterProvider)[_list]?.search ?? '';
  }

  @override
  void dispose() {
    _selection.dispose();
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Where the grid starts in the scroll view.
  double get _gridTop {
    final sliver = _gridKey.currentContext?.findRenderObject();
    return sliver is RenderSliver ? sliver.constraints.precedingScrollExtent : 0;
  }

  void _spy() {
    final g = _geometry;
    if (g == null || !_scroll.hasClients) return;
    final at = g.indexAt(_scroll.offset - _gridTop);
    if (at != _current) setState(() => _current = at);
  }

  void _jump(int index) {
    final g = _geometry;
    if (g == null || !_scroll.hasClients) return;
    final to = (_gridTop + g.offsetOf(index)).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(to);
  }

  void _set(SortFilterState next) => ref.read(listSortFilterProvider.notifier).set(_list, next);

  SortFilterState _state() => openingState(ref, _list, 'systems');

  @override
  Widget build(BuildContext context) {
    final systems = ref.watch(systemsProvider(widget.gameType));
    final state = _state();
    // A saved filter applied from the menu brings its own search.
    if (_search.text != state.search && !_searchFocus.hasFocus) _search.text = state.search;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.slash): _searchFocus.requestFocus,
        shortcut(LogicalKeyboardKey.keyF): _searchFocus.requestFocus,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: _selection,
          builder: (_, _) => AsyncBody(
            value: systems,
            onRetry: () => ref.invalidate(systemsProvider(widget.gameType)),
            data: (all) => _body(all, state),
          ),
        ),
      ),
    );
  }

  Widget _body(List<SystemSummary> all, SortFilterState state) {
    final text = Theme.of(context).textTheme;
    final prefs = ref.watch(libraryPrefsProvider);
    final mode = ViewMode.parse(prefs['systemView']);
    final grouped = prefs['systemsGrouped'] != false;
    final favorites = ref.watch(favoritesProvider).value ?? const <String>{};
    final gridSystems = [
      for (final s in all)
        if (inSystemGrid(s, grouped: grouped)) s,
    ];
    final shown = applySystemSortFilter(
      gridSystems,
      state,
      isFavorite: (id) => favorites.contains('system:$id'),
      collectionTotals: grouped,
    );
    final special = [
      for (final s in all)
        if (systemVisible(s) && isSpecialCollection(s)) s,
    ]..sort((a, b) => compareNames(a.name, b.name));
    final empty = !all.any(systemVisible);
    final String Function(SystemSummary)? railKind = switch (state.sort) {
      'name' => (s) => indexLetter(s.name),
      'year' => (s) => decadeKey(s.year),
      _ => null,
    };
    final runs = railKind == null ? const <IndexRun>[] : buildRuns(shown, railKind, (s) => s.name);
    final rail = railWorthwhile(shown.length, runs.length);
    final count = shown.length == gridSystems.length
        ? (gridSystems.length == 1 ? '1 system' : '${gridSystems.length} systems')
        : 'Displaying ${shown.length} of ${gridSystems.length} systems';

    if (empty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(text, null),
          Expanded(
            child: Center(
              child: Text(
                'Nothing here yet.',
                style: text.bodyLarge?.copyWith(color: GrimoireColors.textMuted),
              ),
            ),
          ),
        ],
      );
    }

    final role = ref.watch(currentUserProvider).value?.role;
    final editor = ref.watch(onServerProvider) && (role == 'admin' || role == 'gm');
    final selectable = [
      for (final s in shown)
        if (s.containerKind.isEmpty) s.id,
    ];

    final toolbar = gridSystems.isEmpty
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(pageInset(context), 0, pageInset(context), 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SystemToolbar(
                    list: _list,
                    scope: 'systems',
                    state: state,
                    systems: gridSystems,
                    trailing: [if (editor) SelectToggle(selection: _selection, kind: 'systems')],
                    viewMode: mode,
                    onViewMode: (m) =>
                        ref.read(libraryPrefsProvider.notifier).set('systemView', m.name),
                  ),
                ),
                if (hasContainers(all))
                  Tooltip(
                    message: 'Show a collection as one card, or the games inside it',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Group collections',
                          style: TextStyle(fontSize: 13, color: GrimoireColors.textDim),
                        ),
                        Transform.scale(
                          scale: 0.75,
                          child: Switch(
                            key: const Key('grouped'),
                            value: grouped,
                            onChanged: (v) =>
                                ref.read(libraryPrefsProvider.notifier).set('systemsGrouped', v),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );

    // The title, search and toolbar stay put; pins, collections and the grid scroll.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(text, count),
        ?toolbar,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final geometry = _geometry = GridGeometry(
                      mode,
                      box.maxWidth - pageInset(context) * 2,
                    );
                    return CustomScrollView(
                      controller: _scroll,
                      slivers: [
                        const SliverToBoxAdapter(child: SizedBox(height: 8)),
                        SliverToBoxAdapter(child: _pins(all)),
                        if (widget.gameType != 'wargame')
                          const SliverToBoxAdapter(child: RecentlyOpened()),
                        if (special.isNotEmpty) SliverToBoxAdapter(child: _special(special)),
                        if (shown.isEmpty && gridSystems.isNotEmpty)
                          SliverToBoxAdapter(child: _noMatch(state))
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              pageInset(context),
                              4,
                              pageInset(context),
                              28,
                            ),
                            sliver: SliverGrid.builder(
                              key: _gridKey,
                              gridDelegate: geometry.delegate,
                              itemCount: shown.length,
                              itemBuilder: (context, i) => SystemCard(
                                key: ValueKey(shown[i].id),
                                system: shown[i],
                                mode: mode,
                                // A collection holds systems, not books of its own: never picked.
                                selected:
                                    _selection.isOn('systems') && shown[i].containerKind.isEmpty
                                    ? _selection.ids.contains(shown[i].id)
                                    : null,
                                onSelect: () => _selection.toggle(shown[i].id, selectable),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (rail)
                LetterRail(
                  key: const Key('letter-rail'),
                  runs: runs,
                  current: _current,
                  onJump: _jump,
                  unknownLabel: state.sort == 'year' ? '?' : null,
                ),
            ],
          ),
        ),
        BulkBar(selection: _selection, all: selectable, onChanged: () => refreshAfterBulk(ref)),
      ],
    );
  }

  Widget _heading(TextTheme text, String? count) => PageHeader(
    title: widget.title,
    beside: count == null
        ? null
        : Text(count, style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted)),
    actions: [
      if (count != null)
        SizedBox(
          width: isCompact(context) ? double.infinity : 260,
          child: TextField(
            key: const Key('system-filter'),
            controller: _search,
            focusNode: _searchFocus,
            decoration: InputDecoration(
              hintText: widget.gameType == 'wargame' ? 'Search wargames' : 'Search systems',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _search.clear();
                        _set(_state().withFilter('search', null));
                      },
                    ),
            ),
            onChanged: (v) => _set(_state().withFilter('search', v)),
          ),
        ),
    ],
  );

  Widget _pins(List<SystemSummary> all) {
    final pins = ref.watch(pinsProvider('systems')).value ?? const <PinOut>[];
    final byId = {for (final s in all) s.id: s};
    final shown = [
      for (final p in pins)
        if (byId[p.target] case final s?) (pin: p, system: s),
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(pageInset(context), 0, pageInset(context), 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.push_pin_outlined, size: 16, color: GrimoireColors.accent),
          for (final p in shown)
            InputChip(
              key: Key('pin-${p.system.id}'),
              label: Text(p.system.name),
              onPressed: () => openSystem(context, p.system),
              deleteButtonTooltipMessage: 'Unpin',
              onDeleted: () => ref.read(pinsProvider('systems').notifier).toggle(p.system.id),
            ),
        ],
      ),
    );
  }

  Widget _special(List<SystemSummary> special) => Padding(
    padding: EdgeInsets.fromLTRB(pageInset(context), 0, pageInset(context), 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Special collections',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const Text(
          'Books for any system, and games small enough to fit on a page.',
          style: TextStyle(fontSize: 13, color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in special)
              ActionChip(
                key: Key('special-${s.id}'),
                avatar: Icon(
                  s.isOnePage ? Icons.description_outlined : Icons.all_inclusive,
                  size: 16,
                ),
                label: Text('${s.name}  ·  ${systemSubtitle(s)}'),
                onPressed: () => openSystem(context, s),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _noMatch(SortFilterState state) => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: [
        const Text(
          'No systems match these filters.',
          style: TextStyle(color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('no-match-clear'),
          onPressed: () {
            _search.clear();
            _set(state.copyWith(filters: const {}));
          },
          child: const Text('Clear search and filters'),
        ),
      ],
    ),
  );
}

/// A grid of system covers; a tap opens the system. Used inside a system's
/// page for the games it holds.
class SystemGrid extends ConsumerWidget {
  const SystemGrid({super.key, required this.systems, this.shrinkWrap = false});

  final List<SystemSummary> systems;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GridView.builder(
    padding: EdgeInsets.fromLTRB(pageInset(context), 8, pageInset(context), 28),
    shrinkWrap: shrinkWrap,
    physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
    gridDelegate: coverGridDelegate,
    itemCount: systems.length,
    itemBuilder: (context, i) => SystemCard(key: ValueKey(systems[i].id), system: systems[i]),
  );
}

/// The books opened lately, each where it was left: opened there again with a
/// click, or taken off the list. Folds away, and remembers that.
class RecentlyOpened extends ConsumerWidget {
  const RecentlyOpened({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reading = ref.watch(readingProvider);
    if (reading.recent.isEmpty) return const SizedBox.shrink();
    final folded = ref.watch(libraryPrefsProvider)['recentCollapsed'] == true;
    final library = ref.watch(activeLibraryProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(pageInset(context), 0, pageInset(context), 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('recent-toggle'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => ref.read(libraryPrefsProvider.notifier).set('recentCollapsed', !folded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(folded ? Icons.chevron_right : Icons.expand_more, size: 18),
                  const SizedBox(width: 4),
                  const Text(
                    'RECENTLY OPENED',
                    style: TextStyle(
                      fontSize: 13,
                      letterSpacing: 0.8,
                      color: GrimoireColors.textDim,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!folded) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final b in reading.recent)
                  _RecentChip(
                    book: b,
                    page: reading.pages[b.id],
                    cover: b.hasThumbnail
                        ? library?.bookCover(b.id, version: b.coverVersion)
                        : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentChip extends ConsumerWidget {
  const _RecentChip({required this.book, required this.page, required this.cover});

  final RecentBook book;
  final int? page;
  final ImageProvider? cover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = book.pageCount;
    final progress = page == null || total == null || total <= 0
        ? null
        : (page! / total).clamp(0.0, 1.0);
    return Material(
      key: Key('recent-${book.id}'),
      color: GrimoireColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: GrimoireColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 250,
        child: Stack(
          children: [
            InkWell(
              onTap: () => context.push(
                '/read/${Uri.encodeComponent(book.id)}${page == null ? '' : '?page=$page'}',
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(10, 8, pageInset(context), 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        width: 28,
                        height: 36,
                        child: cover == null
                            ? const ColoredBox(
                                color: GrimoireColors.bgDeep,
                                child: Icon(
                                  Icons.description_outlined,
                                  size: 14,
                                  color: GrimoireColors.textMuted,
                                ),
                              )
                            : Image(
                                image: cover!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const ColoredBox(color: GrimoireColors.bgDeep),
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                          if (progress != null)
                            Text(
                              'p. $page / ${total ?? '?'}',
                              style: const TextStyle(fontSize: 11, color: GrimoireColors.accent),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: IconButton(
                key: Key('recent-remove-${book.id}'),
                tooltip: 'Remove from recently opened',
                iconSize: 14,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close),
                onPressed: () => ref.read(readingProvider.notifier).forget(book.id),
              ),
            ),
            if (progress != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 2,
                  backgroundColor: GrimoireColors.bgDeep,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

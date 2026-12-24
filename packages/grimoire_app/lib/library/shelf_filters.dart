import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import 'browse_providers.dart';
import 'library_prefs.dart';
import 'system_filters.dart';

/// The book filters in play, each as a chip's key and words.
List<(String, String)> bookFilterChips(SortFilterState state) {
  final f = state.filters;
  return [
    if (firstValue(f['genres']) case final g? when '$g'.isNotEmpty)
      ('genres', 'Genre: ${selectText(g)}'),
    if (f['productCode'] case final p? when '$p'.isNotEmpty)
      ('productCode', 'Product code: ${p == filterNone || p == filterAny ? selectText(p) : '$p…'}'),
    if (tagGroups(f['tags']).isNotEmpty) ('tags', 'Tags: ${describeTagQuery(f['tags'])}'),
    if (f['favorites'] == true) ('favorites', 'Favorites only'),
    if (f['recent'] == true) ('recent', 'Added this week'),
    if (f['explicit'] == true) ('explicit', 'Explicit only'),
    if (f['explicit'] == false) ('explicit', 'Explicit hidden'),
  ];
}

/// A shelf's controls: sort and its direction, the filters, saved filters,
/// categories or one list, and how the books are drawn.
class BookToolbar extends ConsumerWidget {
  const BookToolbar({
    super.key,
    this.trailing = const [],
    required this.list,
    required this.state,
    required this.facets,
    required this.viewMode,
    required this.onViewMode,
    required this.grouped,
    required this.onGrouped,
  });

  final String list;
  final SortFilterState state;
  final ShelfFacetsResponse facets;
  final ViewMode viewMode;
  final ValueChanged<ViewMode> onViewMode;

  /// More controls at the toolbar's end (picking many).
  final List<Widget> trailing;
  final bool grouped;
  final ValueChanged<bool> onGrouped;

  void _set(WidgetRef ref, SortFilterState next) =>
      ref.read(listSortFilterProvider.notifier).set(list, next);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onServer = ref.watch(onServerProvider);
    final active = state.activeCount;
    final sort = bookSorts.containsKey(state.sort) ? state.sort : 'title';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<String>(
              key: const Key('book-sort'),
              value: sort,
              underline: const SizedBox.shrink(),
              items: [
                for (final e in bookSorts.entries)
                  DropdownMenuItem(value: e.key, child: Text('Sort: ${e.value}')),
              ],
              // Date added reads newest first.
              onChanged: (v) =>
                  _set(ref, state.copyWith(sort: v, order: v == 'added_at' ? 'desc' : 'asc')),
            ),
            IconButton(
              key: const Key('book-order'),
              tooltip: state.descending ? 'Descending' : 'Ascending',
              icon: Icon(state.descending ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
              onPressed: () => _set(ref, state.copyWith(order: state.descending ? 'asc' : 'desc')),
            ),
            OutlinedButton.icon(
              key: const Key('book-filters'),
              icon: const Icon(Icons.filter_alt_outlined, size: 18),
              label: Text(active == 0 ? 'Filters' : 'Filters ($active)'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => BookFilterDialog(list: list, facets: facets),
              ),
            ),
            if (onServer) SavedFiltersMenu(list: list, scope: 'books', state: state),
            SegmentedButton<ViewMode>(
              key: const Key('book-view-mode'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(
                  value: ViewMode.card,
                  icon: Icon(Icons.grid_view, size: 16),
                  tooltip: 'Cards',
                ),
                ButtonSegment(
                  value: ViewMode.compact,
                  icon: Icon(Icons.apps, size: 16),
                  tooltip: 'Compact',
                ),
                ButtonSegment(
                  value: ViewMode.list,
                  icon: Icon(Icons.view_list, size: 16),
                  tooltip: 'List',
                ),
              ],
              selected: {viewMode},
              onSelectionChanged: (v) => onViewMode(v.first),
            ),
            ...trailing,
            Tooltip(
              message: 'Books by category and folder, or one list',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'By category',
                    style: TextStyle(fontSize: 13, color: GrimoireColors.textDim),
                  ),
                  Transform.scale(
                    scale: 0.75,
                    child: Switch(
                      key: const Key('book-grouped'),
                      value: grouped,
                      onChanged: onGrouped,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (active > 0) ...[
          const SizedBox(height: 8),
          ActiveFilterChips(list: list, state: state, chips: bookFilterChips(state)),
        ],
      ],
    );
  }
}

/// Every filter for a shelf's books, applied as it changes, and saving them by name.
class BookFilterDialog extends ConsumerStatefulWidget {
  const BookFilterDialog({super.key, required this.list, required this.facets});

  final String list;
  final ShelfFacetsResponse facets;

  @override
  ConsumerState<BookFilterDialog> createState() => _BookFilterDialogState();
}

class _BookFilterDialogState extends ConsumerState<BookFilterDialog> {
  final _name = TextEditingController();
  bool _asDefault = false;
  String? _saveError;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  SortFilterState get _state =>
      ref.read(listSortFilterProvider)[widget.list] ?? const SortFilterState(sort: 'title');

  void _set(SortFilterState next) =>
      ref.read(listSortFilterProvider.notifier).set(widget.list, next);

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final error = await ref
        .read(savedFiltersProvider('books').notifier)
        .save(name, _state, asDefault: _asDefault);
    if (!mounted) return;
    setState(() => _saveError = error);
    if (error == null) {
      _name.clear();
      tell(context, 'Saved "$name".');
    }
  }

  Widget _select(
    String key,
    String label,
    String all,
    List<String> options,
    SortFilterState state, {
    String Function(String)? show,
  }) {
    final value = firstValue(state.filters[key]);
    final items = <String?>[null, filterNone, filterAny, ...options];
    return DropdownButtonFormField<String?>(
      key: Key('book-filter-$key'),
      initialValue: items.contains(value) ? value as String? : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final v in items)
          DropdownMenuItem(
            value: v,
            child: Text(
              v == null
                  ? all
                  : isSpecialFilter(v)
                  ? selectText(v)
                  : (show?.call(v) ?? v),
            ),
          ),
      ],
      onChanged: (v) => _set(state.withFilter(key, v)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state =
        ref.watch(listSortFilterProvider)[widget.list] ?? const SortFilterState(sort: 'title');
    final onServer = ref.watch(onServerProvider);
    final f = widget.facets;
    final explicit = state.filters['explicit'];
    final tags = {for (final t in f.tags) t.toLowerCase()}.toList()..sort(compareNames);
    return AlertDialog(
      key: const Key('book-filter-dialog'),
      title: const Text('Filter books'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              if (f.genres.isNotEmpty)
                _select('genres', 'Genre', 'All genres', [...f.genres]..sort(compareNames), state),
              if (f.productCodePrefixes.isNotEmpty)
                _select(
                  'productCode',
                  'Product code',
                  'All product codes',
                  f.productCodePrefixes,
                  state,
                  show: (p) => '$p…',
                ),
              if (onServer) ...[
                DropdownButtonFormField<bool?>(
                  key: const Key('book-filter-explicit'),
                  initialValue: explicit is bool ? explicit : null,
                  decoration: const InputDecoration(labelText: 'Explicit content', isDense: true),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Show everything')),
                    DropdownMenuItem(value: true, child: Text('Only explicit')),
                    DropdownMenuItem(value: false, child: Text('Hide explicit')),
                  ],
                  onChanged: (v) => _set(state.withFilter('explicit', v)),
                ),
                SwitchListTile(
                  key: const Key('book-filter-favorites'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Favorites only'),
                  value: state.filters['favorites'] == true,
                  onChanged: (v) => _set(state.withFilter('favorites', v)),
                ),
                SwitchListTile(
                  key: const Key('book-filter-recent'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Added in the last week'),
                  value: state.filters['recent'] == true,
                  onChanged: (v) => _set(state.withFilter('recent', v ? true : null)),
                ),
              ],
              if (tags.isNotEmpty) ...[
                const Divider(),
                TagQueryEditor(
                  tags: tags,
                  value: state.filters['tags'],
                  onChanged: (groups) =>
                      _set(state.withFilter('tags', [for (final g in groups) g.toJson()])),
                ),
              ],
              if (!onServer && f.genres.isEmpty && tags.isEmpty)
                const Text(
                  'A folder on this computer keeps no genres or tags to filter by. Search finds '
                  'books by title.',
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
              if (onServer) ...[
                const Divider(),
                const Text('Save these filters', style: TextStyle(fontWeight: FontWeight.w600)),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('book-filter-save-name'),
                        controller: _name,
                        decoration: const InputDecoration(hintText: 'Name', isDense: true),
                        onSubmitted: (_) => _save(),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Checkbox(
                      value: _asDefault,
                      onChanged: (v) => setState(() => _asDefault = v ?? false),
                    ),
                    const Text('Default'),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('book-filter-save'),
                      onPressed: _name.text.trim().isEmpty ? null : _save,
                      child: const Text('Save'),
                    ),
                  ],
                ),
                if (_saveError != null)
                  Text(_saveError!, style: const TextStyle(color: GrimoireColors.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('book-filter-clear'),
          onPressed: state.activeCount == 0
              ? null
              : () => _set(
                  state.copyWith(filters: {if (state.search.isNotEmpty) 'search': state.search}),
                ),
          child: const Text('Clear'),
        ),
        FilledButton(
          key: const Key('book-filter-done'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

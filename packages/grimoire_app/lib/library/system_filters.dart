import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import 'browse_providers.dart';
import 'library_prefs.dart';

void tell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// One select filter on systems: its state key, what it is called, and the
/// field it reads.
typedef SelectFilter = ({
  String key,
  String label,
  String all,
  Object? Function(SystemSummary) pick,
});

const systemSelectFilters = <SelectFilter>[
  (key: 'genre', label: 'Genre', all: 'All genres', pick: _genres),
  (key: 'family', label: 'Family', all: 'All families', pick: _family),
  (key: 'parent_system', label: 'Parent system', all: 'All parent systems', pick: _parent),
  (key: 'dice', label: 'Dice and materials', all: 'All dice and materials', pick: _dice),
];

Object? _genres(SystemSummary s) => s.genres;
Object? _family(SystemSummary s) => s.systemFamily;
Object? _parent(SystemSummary s) => s.parentSystem;
Object? _dice(SystemSummary s) => s.diceMaterials;

String selectText(Object? v) => switch (v) {
  filterNone => 'None',
  filterAny => 'Any',
  _ => '$v',
};

/// The systems list's controls: sort and its direction, the filters, saved
/// filters, and how the cards are drawn. [state] is read and written through
/// [listSortFilterProvider] under [list].
class SystemToolbar extends ConsumerWidget {
  const SystemToolbar({
    super.key,
    this.trailing = const [],
    required this.list,
    required this.scope,
    required this.state,
    required this.systems,
    required this.viewMode,
    required this.onViewMode,
  });

  final String list;
  final String scope;
  final SortFilterState state;

  /// The rows the filters offer values from, before filtering.
  final List<SystemSummary> systems;
  final ViewMode viewMode;
  final ValueChanged<ViewMode> onViewMode;

  /// More controls at the toolbar's end (picking many).
  final List<Widget> trailing;

  void _set(WidgetRef ref, SortFilterState next) =>
      ref.read(listSortFilterProvider.notifier).set(list, next);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onServer = ref.watch(onServerProvider);
    final active = state.activeCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<String>(
              key: const Key('sort'),
              value: systemSorts.containsKey(state.sort) ? state.sort : 'name',
              underline: const SizedBox.shrink(),
              items: [
                for (final e in systemSorts.entries)
                  DropdownMenuItem(value: e.key, child: Text('Sort: ${e.value}')),
              ],
              onChanged: (v) => _set(ref, state.copyWith(sort: v)),
            ),
            IconButton(
              key: const Key('order'),
              tooltip: state.descending ? 'Descending' : 'Ascending',
              icon: Icon(state.descending ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
              onPressed: () => _set(ref, state.copyWith(order: state.descending ? 'asc' : 'desc')),
            ),
            OutlinedButton.icon(
              key: const Key('filters'),
              icon: const Icon(Icons.filter_alt_outlined, size: 18),
              label: Text(active == 0 ? 'Filters' : 'Filters ($active)'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => SystemFilterDialog(list: list, scope: scope, systems: systems),
              ),
            ),
            if (onServer) SavedFiltersMenu(list: list, scope: scope, state: state),
            SegmentedButton<ViewMode>(
              key: const Key('view-mode'),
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
          ],
        ),
        if (active > 0) ...[
          const SizedBox(height: 8),
          ActiveFilterChips(list: list, state: state, chips: systemFilterChips(state)),
        ],
      ],
    );
  }
}

/// The systems filters in play, each as a chip's key and words.
List<(String, String)> systemFilterChips(SortFilterState state) {
  final f = state.filters;
  return [
    for (final s in systemSelectFilters)
      if (f[s.key] != null && '${f[s.key]}'.isNotEmpty)
        (s.key, '${s.label}: ${selectText(firstValue(f[s.key]))}'),
    if (tagGroups(f['tags']).isNotEmpty) ('tags', 'Tags: ${describeTagQuery(f['tags'])}'),
    if (f['favorites'] == true) ('favorites', 'Favorites only'),
    if (f['explicit'] == true) ('explicit', 'Explicit only'),
    if (f['explicit'] == false) ('explicit', 'Explicit hidden'),
  ];
}

/// The filters in play as chips, each removable, and a way to clear them all.
class ActiveFilterChips extends ConsumerWidget {
  const ActiveFilterChips({
    super.key,
    required this.list,
    required this.state,
    required this.chips,
  });

  final String list;
  final SortFilterState state;
  final List<(String, String)> chips;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void set(SortFilterState next) => ref.read(listSortFilterProvider.notifier).set(list, next);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (key, text) in chips)
          InputChip(
            key: Key('active-$key'),
            label: Text(text, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            deleteButtonTooltipMessage: 'Remove filter',
            onDeleted: () => set(state.withFilter(key, null)),
          ),
        TextButton(
          key: const Key('filters-clear'),
          onPressed: () =>
              set(state.copyWith(filters: {if (state.search.isNotEmpty) 'search': state.search})),
          child: const Text('Clear filters'),
        ),
      ],
    );
  }
}

/// Every filter for systems, applied as it changes, and saving them by name.
class SystemFilterDialog extends ConsumerStatefulWidget {
  const SystemFilterDialog({
    super.key,
    required this.list,
    required this.scope,
    required this.systems,
  });

  final String list;
  final String scope;
  final List<SystemSummary> systems;

  @override
  ConsumerState<SystemFilterDialog> createState() => _SystemFilterDialogState();
}

class _SystemFilterDialogState extends ConsumerState<SystemFilterDialog> {
  final _name = TextEditingController();
  bool _asDefault = false;
  String? _saveError;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  SortFilterState get _state =>
      ref.read(listSortFilterProvider)[widget.list] ?? const SortFilterState();

  void _set(SortFilterState next) =>
      ref.read(listSortFilterProvider.notifier).set(widget.list, next);

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final error = await ref
        .read(savedFiltersProvider(widget.scope).notifier)
        .save(name, _state, asDefault: _asDefault);
    if (!mounted) return;
    setState(() => _saveError = error);
    if (error == null) {
      _name.clear();
      tell(context, 'Saved "$name".');
    }
  }

  Widget _select(SelectFilter f, SortFilterState state) {
    final options = filterOptions(widget.systems, f.pick);
    final value = firstValue(state.filters[f.key]);
    final items = <String?>[null, filterNone, filterAny, ...options];
    return DropdownButtonFormField<String?>(
      key: Key('filter-${f.key}'),
      initialValue: items.contains(value) ? value as String? : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: f.label, isDense: true),
      items: [
        for (final v in items)
          DropdownMenuItem(value: v, child: Text(v == null ? f.all : selectText(v))),
      ],
      onChanged: (v) => _set(state.withFilter(f.key, v)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(listSortFilterProvider)[widget.list] ?? const SortFilterState();
    final onServer = ref.watch(onServerProvider);
    final tags = filterOptions(widget.systems, (s) => s.tags);
    final explicit = state.filters['explicit'];
    return AlertDialog(
      key: const Key('filter-dialog'),
      title: const Text('Filter systems'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              for (final f in systemSelectFilters)
                if (f.key != 'parent_system' || filterOptions(widget.systems, f.pick).isNotEmpty)
                  _select(f, state),
              DropdownButtonFormField<bool?>(
                key: const Key('filter-explicit'),
                initialValue: explicit is bool ? explicit : null,
                decoration: const InputDecoration(labelText: 'Explicit content', isDense: true),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Show everything')),
                  DropdownMenuItem(value: true, child: Text('Only explicit')),
                  DropdownMenuItem(value: false, child: Text('Hide explicit')),
                ],
                onChanged: (v) => _set(state.withFilter('explicit', v)),
              ),
              if (onServer)
                SwitchListTile(
                  key: const Key('filter-favorites'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Favorites only'),
                  value: state.filters['favorites'] == true,
                  onChanged: (v) => _set(state.withFilter('favorites', v)),
                ),
              const Divider(),
              TagQueryEditor(
                tags: tags,
                value: state.filters['tags'],
                onChanged: (groups) =>
                    _set(state.withFilter('tags', [for (final g in groups) g.toJson()])),
              ),
              if (onServer) ...[
                const Divider(),
                const Text('Save these filters', style: TextStyle(fontWeight: FontWeight.w600)),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('filter-save-name'),
                        controller: _name,
                        decoration: const InputDecoration(hintText: 'Name', isDense: true),
                        onSubmitted: (_) => _save(),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Checkbox(
                      key: const Key('filter-save-default'),
                      value: _asDefault,
                      onChanged: (v) => setState(() => _asDefault = v ?? false),
                    ),
                    const Text('Default'),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('filter-save'),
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
          key: const Key('filter-clear'),
          onPressed: state.activeCount == 0
              ? null
              : () => _set(
                  state.copyWith(filters: {if (state.search.isNotEmpty) 'search': state.search}),
                ),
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

/// A grouped tag filter: every group must match, any tag inside one will do,
/// and a group can rule its tags out instead.
class TagQueryEditor extends StatelessWidget {
  const TagQueryEditor({
    super.key,
    required this.tags,
    required this.value,
    required this.onChanged,
  });

  /// The tags on offer.
  final List<String> tags;
  final Object? value;
  final ValueChanged<List<TagGroup>> onChanged;

  @override
  Widget build(BuildContext context) {
    final groups = tagGroups(value);
    // A group being built has no tags yet; it is kept while the editor shows it.
    void change(List<TagGroup> next) => onChanged(next);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Tags', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (groups.isNotEmpty)
              Text(
                describeTagQuery(value),
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
          ],
        ),
        if (tags.isEmpty)
          const Text(
            'None of these systems carry tags.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        for (var i = 0; i < groups.length; i++)
          _GroupRow(
            index: i,
            group: groups[i],
            tags: tags,
            onChanged: (g) => change([
              for (var j = 0; j < groups.length; j++)
                if (j != i) groups[j] else if (g.tags.isNotEmpty) g,
            ]),
          ),
        if (tags.isNotEmpty)
          _AddTag(
            key: const Key('tag-group-add'),
            tags: tags,
            hint: groups.isEmpty ? 'Require a tag' : 'And also a tag',
            onPicked: (t) => change([
              ...groups,
              TagGroup([t]),
            ]),
          ),
      ],
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.index,
    required this.group,
    required this.tags,
    required this.onChanged,
  });

  final int index;
  final TagGroup group;
  final List<String> tags;
  final ValueChanged<TagGroup> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('tag-group-$index'),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<bool>(
          key: Key('tag-group-mode-$index'),
          value: group.exclude,
          underline: const SizedBox.shrink(),
          isDense: true,
          items: const [
            DropdownMenuItem(value: false, child: Text('Any of')),
            DropdownMenuItem(value: true, child: Text('None of')),
          ],
          onChanged: (v) => onChanged(TagGroup(group.tags, exclude: v ?? false)),
        ),
        for (final t in group.tags)
          InputChip(
            key: Key('tag-group-$index-$t'),
            label: Text(selectText(t) == t ? t : (t == filterNone ? 'No tags' : 'Any tags')),
            visualDensity: VisualDensity.compact,
            onDeleted: () => onChanged(
              TagGroup([
                for (final x in group.tags)
                  if (x != t) x,
              ], exclude: group.exclude),
            ),
          ),
        SizedBox(
          width: 150,
          child: _AddTag(
            key: Key('tag-group-$index-add'),
            tags: [
              for (final t in tags)
                if (!group.tags.contains(t)) t,
            ],
            hint: 'or…',
            onPicked: (t) => onChanged(TagGroup([...group.tags, t], exclude: group.exclude)),
          ),
        ),
      ],
    ),
  );
}

/// A tag picked by typing, from [tags].
class _AddTag extends StatelessWidget {
  const _AddTag({super.key, required this.tags, required this.hint, required this.onPicked});

  final List<String> tags;
  final String hint;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) => Autocomplete<String>(
    optionsBuilder: (v) {
      final q = v.text.trim().toLowerCase();
      return [
        for (final t in tags)
          if (q.isEmpty || t.toLowerCase().contains(q)) t,
      ];
    },
    onSelected: onPicked,
    fieldViewBuilder: (context, controller, focus, submit) => TextField(
      controller: controller,
      focusNode: focus,
      decoration: InputDecoration(hintText: hint, isDense: true),
      onSubmitted: (v) {
        final hit = tags.where((t) => t.toLowerCase() == v.trim().toLowerCase()).firstOrNull;
        if (hit != null) {
          onPicked(hit);
          controller.clear();
        }
      },
    ),
  );
}

/// Your saved filters: one applies them, the star makes one the default this
/// list opens with, and each can be deleted.
class SavedFiltersMenu extends ConsumerWidget {
  const SavedFiltersMenu({super.key, required this.list, required this.scope, required this.state});

  final String list;
  final String scope;
  final SortFilterState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedFiltersProvider(scope)).value ?? const <SavedFilterOut>[];
    final current = saved
        .where((f) => SortFilterState.fromJson(f.state).copyWith() == state)
        .firstOrNull;
    return MenuAnchor(
      menuChildren: [
        if (saved.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'No saved filters yet. Save some from Filters.',
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          ),
        for (final f in saved)
          MenuItemButton(
            key: Key('saved-${f.name}'),
            leadingIcon: Icon(
              f.isDefault ? Icons.star : Icons.filter_alt_outlined,
              size: 16,
              color: f.isDefault ? GrimoireColors.accent : null,
            ),
            trailingIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('saved-default-${f.name}'),
                  tooltip: f.isDefault ? 'No longer the default' : 'Open with this',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(f.isDefault ? Icons.star : Icons.star_border),
                  onPressed: () async {
                    final error = await ref
                        .read(savedFiltersProvider(scope).notifier)
                        .setDefault(f.id, !f.isDefault);
                    if (error != null && context.mounted) tell(context, error);
                  },
                ),
                IconButton(
                  key: Key('saved-delete-${f.name}'),
                  tooltip: 'Delete',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final error = await ref.read(savedFiltersProvider(scope).notifier).remove(f.id);
                    if (error != null && context.mounted) tell(context, error);
                  },
                ),
              ],
            ),
            onPressed: () => ref
                .read(listSortFilterProvider.notifier)
                .set(list, SortFilterState.fromJson(f.state)),
            child: Text(f.name),
          ),
      ],
      builder: (context, menu, _) => OutlinedButton.icon(
        key: const Key('saved-filters'),
        icon: const Icon(Icons.bookmarks_outlined, size: 18),
        label: Text(current == null ? 'Saved filters' : current.name),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

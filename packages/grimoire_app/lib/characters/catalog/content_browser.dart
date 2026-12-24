import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import 'entry_detail.dart';

/// Opens the catalog picker for [contentType] and calls [onChoose] for each
/// entry the player adds. A single pick ([multiple] false) closes it.
Future<void> showContentBrowser(
  BuildContext context, {
  required GrimoireClient client,
  required String schemaId,
  required String contentType,
  Json? typeDefinition,
  bool multiple = false,
  Set<String> chosen = const {},
  String? entryNote,
  Json? sheetScope,
  required void Function(CatalogEntry entry) onChoose,
}) => showDialog<void>(
  context: context,
  builder: (_) => ContentBrowser(
    client: client,
    schemaId: schemaId,
    contentType: contentType,
    typeDefinition: typeDefinition ?? const {},
    multiple: multiple,
    chosen: chosen,
    entryNote: entryNote,
    sheetScope: sheetScope,
    onChoose: onChoose,
  ),
);

/// The picked entry's own properties, as a sheet's formulas read it.
Json pickedEntry(CatalogEntry entry) => {...?entry.data, 'name': entry.name};

/// The catalog picker: search, filter and choose entries for a sheet.
///
/// Search, filtering and paging happen on the server, as in the web app: a
/// catalog can hold thousands of entries.
class ContentBrowser extends StatefulWidget {
  const ContentBrowser({
    super.key,
    required this.client,
    required this.schemaId,
    required this.contentType,
    required this.typeDefinition,
    required this.onChoose,
    this.multiple = false,
    this.chosen = const {},
    this.entryNote,
    this.sheetScope,
  });

  final GrimoireClient client;
  final String schemaId;
  final String contentType;
  final Json typeDefinition;
  final bool multiple;

  /// Ids already on the sheet, shown as added.
  final Set<String> chosen;

  /// The field's `entry_note`: a formula shown beside each entry's name,
  /// reading the entry as `entry` beside the character.
  final String? entryNote;
  final Json? sheetScope;
  final void Function(CatalogEntry entry) onChoose;

  static const pageSize = 50;
  static const searchDelay = Duration(milliseconds: 250);

  @override
  State<ContentBrowser> createState() => _ContentBrowserState();
}

class _ContentBrowserState extends State<ContentBrowser> {
  final _search = TextEditingController();
  Timer? _searchTimer;
  var _page = 1;
  var _filters = <String, String>{};
  CatalogResponse? _result;
  Object? _error;
  var _loading = true;
  var _request = 0;
  String? _open;
  late final _chosen = {...widget.chosen};

  Map<String, String> get _depends => {
    for (final e in ((widget.typeDefinition['filter_depends'] as Json?) ?? const {}).entries)
      if (e.value is String) e.key: e.value! as String,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    try {
      final result = await widget.client.browseContent(
        widget.schemaId,
        widget.contentType,
        search: _search.text,
        page: _page,
        pageSize: ContentBrowser.pageSize,
        filters: _filters,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _result = result;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _searchChanged(String _) {
    _searchTimer?.cancel();
    _searchTimer = Timer(ContentBrowser.searchDelay, () {
      _page = 1;
      _load();
    });
  }

  void _setFilter(String field, String? value) {
    final next = Map.of(_filters);
    if (value != _filters[field]) {
      // A narrower filter that hangs off this one no longer applies.
      for (final e in _depends.entries) {
        if (e.value == field) next.remove(e.key);
      }
    }
    if (value == null || value.isEmpty) {
      next.remove(field);
    } else {
      next[field] = value;
    }
    _filters = next;
    _page = 1;
    _load();
  }

  void _choose(CatalogEntry entry) {
    widget.onChoose(entry);
    if (!widget.multiple) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _chosen.add(entry.entryId));
  }

  String get _label {
    final def = widget.typeDefinition;
    for (final key in ['label_plural', 'label']) {
      final v = def[key];
      if (v is String && v.isNotEmpty) return v;
    }
    return widget.contentType;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final result = _result;
    final total = result?.total ?? 0;
    final pages = (total / ContentBrowser.pageSize).ceil().clamp(1, 1 << 30);
    final facets = result?.filtersAvailable ?? const <String, List<FilterOption>>{};
    final size = MediaQuery.sizeOf(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 900, maxHeight: size.height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(child: Text(_label, style: text.titleMedium)),
                  Text(
                    total == 1 ? '1 entry' : '$total entries',
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: TextField(
                key: const Key('catalog-search'),
                controller: _search,
                autofocus: true,
                onChanged: _searchChanged,
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 18),
                  hintText: 'Search',
                ),
              ),
            ),
            Flexible(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (facets.isNotEmpty)
                    SizedBox(
                      width: 200,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                        children: [
                          for (final MapEntry(key: field, value: options) in facets.entries)
                            _Facet(
                              field: field,
                              label: _fieldLabel(field),
                              options: options,
                              value: _filters[field],
                              enabled: _facetEnabled(field, facets),
                              onChanged: (v) => _setFilter(field, v),
                            ),
                        ],
                      ),
                    ),
                  if (facets.isNotEmpty) const VerticalDivider(width: 1),
                  Expanded(child: _list(text)),
                ],
              ),
            ),
            if (pages > 1) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: _page > 1
                          ? () {
                              _page--;
                              _load();
                            }
                          : null,
                      child: const Text('Previous'),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Page $_page of $pages',
                      style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _page < pages
                          ? () {
                              _page++;
                              _load();
                            }
                          : null,
                      child: const Text('Next'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _fieldLabel(String field) {
    final def = ((widget.typeDefinition['fields'] as Json?) ?? const {})[field];
    final label = def is Json ? def['label'] : null;
    return label is String && label.isNotEmpty ? label : field.replaceAll('_', ' ');
  }

  /// A filter that hangs off another waits for that one to be chosen, unless
  /// some entries carry it without one.
  bool _facetEnabled(String field, Map<String, List<FilterOption>> facets) {
    final parent = _depends[field];
    if (parent == null) return true;
    if ((facets[parent] ?? const []).isEmpty) return true;
    if ((_filters[parent] ?? '').isNotEmpty) return true;
    return _result?.filtersWithoutParent?[field] ?? false;
  }

  Widget _list(TextTheme text) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          _error is GrimoireException
              ? (_error! as GrimoireException).message
              : "Couldn't load the catalog",
          style: TextStyle(color: GrimoireColors.danger),
        ),
      );
    }
    final result = _result;
    if (result == null || (_loading && result.entries.isEmpty)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (result.entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'Nothing matches.',
          style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
        ),
      );
    }
    return Stack(
      children: [
        ListView.separated(
          key: const Key('catalog-results'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          itemCount: result.entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, i) {
            final entry = result.entries[i];
            return _EntryTile(
              entry: entry,
              note: entryNoteText(
                widget.entryNote,
                noteEntry(
                  entryId: entry.entryId,
                  source: entry.source,
                  name: entry.name,
                  data: entry.data,
                ),
                widget.sheetScope,
              ),
              picked: _chosen.contains(entry.entryId),
              open: _open == '${entry.source}:${entry.entryId}',
              typeDefinition: widget.typeDefinition,
              onToggle: () => setState(() {
                final key = '${entry.source}:${entry.entryId}';
                _open = _open == key ? null : key;
              }),
              onChoose: () => _choose(entry),
            );
          },
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
      ],
    );
  }
}

class _Facet extends StatelessWidget {
  const _Facet({
    required this.field,
    required this.label,
    required this.options,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String field;
  final String label;
  final List<FilterOption> options;
  final String? value;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The server matches filters case-insensitively; show the option it matched.
    final current = value == null
        ? ''
        : options
                  .map((o) => toText(o.value))
                  .where((v) => v.trim().toLowerCase() == value!.trim().toLowerCase())
                  .firstOrNull ??
              value!;
    final values = [for (final o in options) toText(o.value)];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted)),
          const SizedBox(height: 4),
          DropdownButton<String>(
            key: Key('facet-$field'),
            isExpanded: true,
            isDense: true,
            value: current.isEmpty || values.contains(current) ? current : '',
            onChanged: enabled ? onChanged : null,
            items: [
              const DropdownMenuItem(value: '', child: Text('Any')),
              for (final o in options)
                DropdownMenuItem(
                  value: toText(o.value),
                  child: Text('${toText(o.value)} (${o.count})', overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.note,
    required this.picked,
    required this.open,
    required this.typeDefinition,
    required this.onToggle,
    required this.onChoose,
  });

  final CatalogEntry entry;
  final String note;
  final bool picked;
  final bool open;
  final Json typeDefinition;
  final VoidCallback onToggle;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: GrimoireColors.card,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: entry.name,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              if (note.isNotEmpty)
                                TextSpan(
                                  text: '   $note',
                                  style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                                ),
                            ],
                          ),
                        ),
                        if (entry.display.isNotEmpty)
                          Text(
                            entry.display,
                            style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                          ),
                        if (entry.ruleset && entry.rulesetName.isNotEmpty)
                          Text(
                            entry.rulesetName,
                            style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: GrimoireColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  picked
                      ? IconButton.outlined(
                          tooltip: 'Already added',
                          onPressed: null,
                          icon: const Icon(Icons.check, size: 16),
                        )
                      : IconButton.filled(
                          key: Key('add-${entry.entryId}'),
                          tooltip: 'Add',
                          onPressed: onChoose,
                          icon: const Icon(Icons.add, size: 16),
                        ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: EntryDetail(values: entry.data ?? const {}, typeDefinition: typeDefinition),
          ),
      ],
    );
  }
}

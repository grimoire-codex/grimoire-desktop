import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../characters/catalog/entry_detail.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'browse_providers.dart';
import '../widgets/compact.dart';

/// A compendium's lists, none when the server sends none.
extension CompendiumLists on CompendiumSummary {
  List<CompendiumType> get types => contentTypes ?? const [];
  List<CompendiumPack> get linkedPacks => packs ?? const [];
  List<CompendiumSheet> get linkedSheets => sheets ?? const [];
}

/// A system's compendium on a server: what it holds; null on a folder.
final compendiumProvider = FutureProvider.autoDispose.family<CompendiumSummary?, String>((
  ref,
  systemId,
) async {
  if (!ref.watch(onServerProvider)) return null;
  return ref.watch(activeClientProvider)!.compendium(systemId);
});

/// Whether a system has a compendium worth a tab: something in it, or
/// something linked to it.
bool hasCompendium(CompendiumSummary? c) =>
    c != null && (c.types.isNotEmpty || c.linkedPacks.isNotEmpty || c.linkedSheets.isNotEmpty);

/// Where in a compendium the reader is: its overview, one content type, or
/// one entry of it.
typedef CompendiumPlace = ({String? type, String? entry, String? origin});

/// A system's compendium: its content types to browse, a search across them
/// all, each type searched and filtered page by page, and each entry drawn
/// as the sheet's catalogue draws it. GMs and admins link content packs and
/// character sheets to it. Mirrors the web's SystemCompendium.
class CompendiumTab extends ConsumerStatefulWidget {
  const CompendiumTab({super.key, required this.systemId, required this.summary});

  final String systemId;
  final CompendiumSummary summary;

  @override
  ConsumerState<CompendiumTab> createState() => _CompendiumTabState();
}

class _CompendiumTabState extends ConsumerState<CompendiumTab> {
  CompendiumPlace _at = (type: null, entry: null, origin: null);

  void _go(CompendiumPlace place) => setState(() => _at = place);

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final body = switch (_at) {
      (type: final t?, entry: final e?, origin: final o) => _EntryPage(
        key: ValueKey('entry-$t-$e'),
        systemId: widget.systemId,
        type: t,
        entry: e,
        origin: o,
        onBack: () => _go((type: t, entry: null, origin: null)),
      ),
      (type: final t?, entry: null, origin: _) => _TypePage(
        key: ValueKey('type-$t'),
        systemId: widget.systemId,
        type: t,
        onBack: () => _go((type: null, entry: null, origin: null)),
        onOpen: (e) => _go((type: t, entry: e.entryId, origin: e.origin)),
      ),
      _ => _Overview(
        systemId: widget.systemId,
        summary: s,
        onType: (t) => _go((type: t, entry: null, origin: null)),
        onEntry: (r) => _go((type: r.contentType, entry: r.entryId, origin: r.origin)),
      ),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(pageInset(context), 8, pageInset(context), 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          body,
          if (s.linkedPacks.isNotEmpty) ...[const SizedBox(height: 24), _Credits(s.linkedPacks)],
        ],
      ),
    );
  }
}

/// The content types, a search across them, and (for GMs and admins) what is
/// linked to the compendium.
class _Overview extends ConsumerStatefulWidget {
  const _Overview({
    required this.systemId,
    required this.summary,
    required this.onType,
    required this.onEntry,
  });

  final String systemId;
  final CompendiumSummary summary;
  final ValueChanged<String> onType;
  final ValueChanged<CompendiumSearchResult> onEntry;

  @override
  ConsumerState<_Overview> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<_Overview> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _q = '';
  Future<List<CompendiumSearchResult>>? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      final q = v.trim();
      setState(() {
        _q = q;
        _results = q.length < 2
            ? null
            : ref.read(activeClientProvider)!.compendiumSearch(widget.systemId, q);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('compendium-search'),
                controller: _search,
                decoration: const InputDecoration(
                  hintText: 'Search the compendium',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                ),
                onChanged: _onSearch,
              ),
            ),
            if (s.canEdit) ...[
              const SizedBox(width: 12),
              OutlinedButton.icon(
                key: const Key('compendium-links'),
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Packs and sheets'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => CompendiumLinksDialog(systemId: widget.systemId),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (_results != null)
          FutureBuilder<List<CompendiumSearchResult>>(
            future: _results,
            builder: (context, snap) {
              if (snap.hasError) return ErrorMessage(error: snap.error!);
              final found = snap.data;
              if (found == null) return const LinearProgressIndicator();
              if (found.isEmpty) {
                return Text(
                  'Nothing in the compendium matches "$_q".',
                  style: const TextStyle(color: GrimoireColors.textMuted),
                );
              }
              return Column(
                children: [
                  for (final r in found)
                    _EntryRow(
                      key: Key('result-${r.contentType}-${r.entryId}'),
                      name: r.name,
                      meta: [r.typeLabel, r.display, if (r.ruleset) 'From ${r.rulesetName}'],
                      onTap: () => widget.onEntry(r),
                    ),
                ],
              );
            },
          )
        else if (s.types.isEmpty)
          Text(
            s.canEdit
                ? 'Nothing is in this compendium yet. Link a content pack or a character sheet '
                      'to fill it.'
                : 'Nothing is in this compendium yet.',
            style: const TextStyle(color: GrimoireColors.textMuted),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final t in s.types)
                SizedBox(
                  width: 220,
                  child: Material(
                    color: GrimoireColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: GrimoireColors.border),
                    ),
                    child: InkWell(
                      key: Key('type-${t.name}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => widget.onType(t.name),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.labelPlural.isNotEmpty ? t.labelPlural : t.label,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              t.entryCount == 1 ? '1 entry' : '${t.entryCount} entries',
                              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({super.key, required this.name, required this.meta, required this.onTap});

  final String name;
  final List<String> meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = meta.where((m) => m.trim().isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: GrimoireColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: GrimoireColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18, color: GrimoireColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One content type: searched, narrowed by its own filters, a page at a time.
class _TypePage extends ConsumerStatefulWidget {
  const _TypePage({
    super.key,
    required this.systemId,
    required this.type,
    required this.onBack,
    required this.onOpen,
  });

  final String systemId;
  final String type;
  final VoidCallback onBack;
  final ValueChanged<CompendiumEntry> onOpen;

  static const pageSize = 50;

  @override
  ConsumerState<_TypePage> createState() => _TypePageState();
}

class _TypePageState extends ConsumerState<_TypePage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _q = '';
  int _page = 1;
  Map<String, String> _filters = const {};
  CompendiumBrowseResponse? _result;
  Object? _error;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final asked = ++_asked;
    try {
      final r = await ref
          .read(activeClientProvider)!
          .compendiumBrowse(
            widget.systemId,
            widget.type,
            search: _q,
            page: _page,
            pageSize: _TypePage.pageSize,
            filters: _filters,
          );
      // Only the latest answer counts.
      if (mounted && asked == _asked) {
        setState(() {
          _result = r;
          _error = null;
        });
      }
    } on GrimoireException catch (e) {
      if (mounted && asked == _asked) setState(() => _error = e);
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _q = v.trim();
      _page = 1;
      _load();
    });
  }

  void _setFilter(String field, String? value, Map<String, String> depends) {
    final next = {..._filters};
    // Changing a parent clears the filters that narrow within it.
    for (final MapEntry(key: child, value: parent) in depends.entries) {
      if (parent == field && value != _filters[field]) next.remove(child);
    }
    if (value == null || value.isEmpty) {
      next.remove(field);
    } else {
      next[field] = value;
    }
    setState(() {
      _filters = next;
      _page = 1;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final def = r?.contentType;
    final label = def == null
        ? widget.type
        : (def.labelPlural.isNotEmpty ? def.labelPlural : def.label);
    final facets = r?.filtersAvailable ?? const <String, List<FilterOption>>{};
    final depends = def?.filterDepends ?? const <String, String>{};
    final pages = r == null
        ? 1
        : ((r.total + _TypePage.pageSize - 1) ~/ _TypePage.pageSize).clamp(1, 1 << 30);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          key: const Key('compendium-back'),
          onPressed: widget.onBack,
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Compendium'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 10),
            if (r != null)
              Text(
                r.total == 1 ? '1 entry' : '${r.total} entries',
                style: const TextStyle(color: GrimoireColors.textMuted),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('compendium-type-search'),
          controller: _search,
          decoration: InputDecoration(
            hintText: 'Search $label',
            prefixIcon: const Icon(Icons.search, size: 18),
            isDense: true,
          ),
          onChanged: _onSearch,
        ),
        if (facets.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final MapEntry(key: field, value: options) in facets.entries)
                SizedBox(width: 200, child: _facet(field, options, def, depends, facets, r!)),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (_error != null && r == null)
          ErrorMessage(error: _error!, onRetry: _load)
        else if (r == null)
          const LinearProgressIndicator()
        else if (r.entries.isEmpty)
          const Text('Nothing matches.', style: TextStyle(color: GrimoireColors.textMuted))
        else ...[
          for (final e in r.entries)
            _EntryRow(
              key: Key('entry-${e.entryId}'),
              name: e.name,
              meta: [e.display, if (e.ruleset) 'From ${e.rulesetName}'],
              onTap: () => widget.onOpen(e),
            ),
          if (pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  key: const Key('compendium-prev'),
                  tooltip: 'Previous page',
                  onPressed: _page <= 1
                      ? null
                      : () {
                          setState(() => _page--);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('Page $_page of $pages'),
                IconButton(
                  key: const Key('compendium-next'),
                  tooltip: 'Next page',
                  onPressed: _page >= pages
                      ? null
                      : () {
                          setState(() => _page++);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _facet(
    String field,
    List<FilterOption> options,
    CompendiumType? def,
    Map<String, String> depends,
    Map<String, List<FilterOption>> facets,
    CompendiumBrowseResponse r,
  ) {
    final parent = depends[field];
    // A filter that narrows within another waits for that one to be chosen.
    final waiting =
        parent != null &&
        (facets[parent]?.isNotEmpty ?? false) &&
        _filters[parent] == null &&
        r.filtersWithoutParent?[field] != true;
    final fieldDef = def?.fields?[field];
    final label = fieldDef is Map && fieldDef['label'] is String
        ? fieldDef['label'] as String
        : field;
    final chosen = _filters[field];
    final values = [for (final o in options) '${o.value}'];
    final selected = values.where((v) => v.toLowerCase() == chosen?.toLowerCase()).firstOrNull;
    return DropdownButtonFormField<String?>(
      key: Key('facet-$field'),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem(value: null, child: Text('Any')),
        for (final o in options)
          DropdownMenuItem(value: '${o.value}', child: Text('${o.value} (${o.count})')),
      ],
      onChanged: waiting ? null : (v) => _setFilter(field, v, depends),
    );
  }
}

/// One entry, drawn by the same renderer as the sheet's catalogue.
class _EntryPage extends ConsumerWidget {
  const _EntryPage({
    super.key,
    required this.systemId,
    required this.type,
    required this.entry,
    required this.origin,
    required this.onBack,
  });

  final String systemId;
  final String type;
  final String entry;
  final String? origin;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(
      compendiumEntryProvider((systemId: systemId, type: type, entry: entry, origin: origin)),
    );
    return AsyncBody(
      value: detail,
      data: (e) {
        final def = e.typeDefinition;
        final typeLabel = def.labelPlural.isNotEmpty ? def.labelPlural : def.label;
        final meta = [
          def.label,
          if (e.ruleset) 'From ${e.rulesetName}',
          if (e.source.isNotEmpty) e.source,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('compendium-back'),
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text(typeLabel.isEmpty ? 'Back' : typeLabel),
              ),
            ),
            Text(
              e.name,
              key: const Key('entry-name'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              meta.where((m) => m.isNotEmpty).join(' · '),
              style: const TextStyle(color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 14),
            EntryDetail(values: e.data ?? const {}, typeDefinition: def.toJson(), hideEmpty: true),
          ],
        );
      },
    );
  }
}

final compendiumEntryProvider = FutureProvider.autoDispose
    .family<CompendiumEntryDetail, ({String systemId, String type, String entry, String? origin})>(
      (ref, k) => ref
          .watch(activeClientProvider)!
          .compendiumEntry(k.systemId, k.type, k.entry, origin: k.origin),
    );

/// Where the compendium's contents came from, and under what license.
class _Credits extends StatelessWidget {
  const _Credits(this.packs);

  final List<CompendiumPack> packs;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('compendium-credits'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(),
      for (final p in packs)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            [
              p.name.isNotEmpty ? p.name : p.packId,
              if (p.attribution.isNotEmpty) p.attribution,
              if (p.license.isNotEmpty) p.license,
              if (!p.installed) 'no longer installed',
            ].join(' · '),
            style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ),
    ],
  );
}

/// Content packs and character sheets linked to a compendium: each tick saves
/// at once. One linked but no longer installed is still shown, to be unlinked.
class CompendiumLinksDialog extends ConsumerStatefulWidget {
  const CompendiumLinksDialog({super.key, required this.systemId});

  final String systemId;

  @override
  ConsumerState<CompendiumLinksDialog> createState() => _CompendiumLinksDialogState();
}

typedef _Option = ({String id, String name, String detail});

class _CompendiumLinksDialogState extends ConsumerState<CompendiumLinksDialog> {
  List<String>? _packs;
  List<String>? _sheets;
  List<_Option> _packOptions = const [];
  List<_Option> _sheetOptions = const [];
  Object? _error;
  bool _saving = false;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (summary, packs, schemas) = await (
        _client.compendium(widget.systemId),
        _client.contentPacks(),
        _client.characterSchemas(),
      ).wait;
      if (!mounted) return;
      final usable = [
        for (final s in schemas.schemas)
          (
            id: s.schemaId,
            name: s.name.isEmpty ? s.schemaId : s.name,
            detail: [
              s.system,
              if (s.serverWide) 'For everyone',
            ].where((x) => x.isNotEmpty).join(' · '),
          ),
      ];
      setState(() {
        _packs = [for (final p in summary.linkedPacks) p.packId];
        _sheets = [for (final s in summary.linkedSheets) s.schemaId];
        _packOptions = [
          for (final p in packs) (id: p.packId, name: p.name, detail: '${p.entryCount} entries'),
          for (final p in summary.linkedPacks)
            if (!p.installed) (id: p.packId, name: p.packId, detail: 'Not installed'),
        ];
        _sheetOptions = [
          ...usable,
          for (final s in summary.linkedSheets)
            if (!usable.any((o) => o.id == s.schemaId))
              (id: s.schemaId, name: s.name, detail: 'Not installed'),
        ];
      });
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _toggle({String? pack, String? sheet}) async {
    List<String> flip(List<String> list, String id) =>
        list.contains(id) ? [...list.where((x) => x != id)] : [...list, id];
    setState(() => _saving = true);
    try {
      final summary = await _client.setCompendiumLinks(
        widget.systemId,
        packIds: pack == null ? null : flip(_packs!, pack),
        sheetIds: sheet == null ? null : flip(_sheets!, sheet),
      );
      ref.invalidate(compendiumProvider(widget.systemId));
      if (mounted) {
        setState(() {
          _packs = [for (final p in summary.linkedPacks) p.packId];
          _sheets = [for (final s in summary.linkedSheets) s.schemaId];
          _error = null;
        });
      }
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _list(
    String title,
    List<_Option> options,
    List<String> linked,
    String empty,
    bool packs,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      if (options.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(empty, style: const TextStyle(color: GrimoireColors.textMuted)),
        ),
      for (final o in options)
        CheckboxListTile(
          key: Key('${packs ? 'pack' : 'sheet'}-link-${o.id}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: linked.contains(o.id),
          title: Text(o.name),
          subtitle: o.detail.isEmpty ? null : Text(o.detail),
          onChanged: _saving ? null : (_) => packs ? _toggle(pack: o.id) : _toggle(sheet: o.id),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('compendium-links-dialog'),
    title: const Text('Packs and sheets'),
    content: SizedBox(
      width: 480,
      child: _packs == null
          ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : ErrorMessage(error: _error!, onRetry: _load))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'What fills this system\'s compendium: content packs, and the catalogs of '
                    'character sheets. Each change is saved at once.',
                    style: TextStyle(color: GrimoireColors.textDim),
                  ),
                  const SizedBox(height: 12),
                  _list(
                    'Content packs',
                    _packOptions,
                    _packs!,
                    'No content packs are installed.',
                    true,
                  ),
                  const SizedBox(height: 12),
                  _list(
                    'Character sheets',
                    _sheetOptions,
                    _sheets!,
                    'No character sheets are installed.',
                    false,
                  ),
                  if (_error != null)
                    Text(
                      describeError(_error!),
                      style: const TextStyle(color: GrimoireColors.danger),
                    ),
                ],
              ),
            ),
    ),
    actions: [
      FilledButton(
        key: const Key('compendium-links-done'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}

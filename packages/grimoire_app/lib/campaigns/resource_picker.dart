import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_providers.dart';
import 'resource_actions.dart';

/// The library types the picker offers: those the server hasn't hidden.
List<String> offeredTypes(UISettingsResponse? settings) => [
  for (final t in pickerTypes)
    if (settings == null ||
        switch (t) {
          'map' => !settings.hideMaps,
          'token' => !settings.hideTokens,
          'audio' => !settings.hideAudio,
          _ => true,
        })
      t,
];

/// Browse the library a type at a time, by folder or by search, and tick what
/// to link. The picks, each with who will see it, are the parent's: [picked]
/// in, [onChanged] out. Mirrors the web's `ResourcePicker.tsx`.
class ResourcePicker extends ConsumerStatefulWidget {
  const ResourcePicker({
    super.key,
    required this.picked,
    required this.onChanged,
    this.systemId,
    this.pinSystem = '',
    this.exclude = const {},
    this.preselectCore = false,
    this.showVisibility = true,
  });

  final List<PickedResource> picked;
  final ValueChanged<List<PickedResource>> onChanged;

  /// Narrows books to one system and the systems under it.
  final String? systemId;

  /// The campaign's system, put first among the book folders.
  final String pinSystem;

  /// `type:id` keys already linked, left out of the lists.
  final Set<String> exclude;

  /// Ticks the system's core books once, when nothing is picked yet.
  final bool preselectCore;

  /// Whether each pick says who will see it: only a group campaign has players.
  final bool showVisibility;

  @override
  ConsumerState<ResourcePicker> createState() => _ResourcePickerState();
}

class _ResourcePickerState extends ConsumerState<ResourcePicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String _type = 'book';
  final _open = <String>{};
  bool _preselected = false;
  String? _tag;
  bool _tagBusy = false;
  String? _tagError;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  Set<String> get _pickedKeys => {for (final p in widget.picked) p.key};

  void _toggle(ResourceSearchHit hit) {
    final key = resourceKey(hit.resourceType, hit.resourceId);
    widget.onChanged(
      _pickedKeys.contains(key)
          ? [
              for (final p in widget.picked)
                if (p.key != key) p,
            ]
          : [...widget.picked, PickedResource.of(hit)],
    );
  }

  Future<void> _addTag(List<String> types) async {
    final tag = _tag;
    final client = ref.read(activeClientProvider);
    if (tag == null || client == null) return;
    setState(() {
      _tagBusy = true;
      _tagError = null;
    });
    try {
      final items = await client.taggedItems(tag);
      widget.onChanged(addTagged(widget.picked, items, types: types, exclude: widget.exclude));
      if (mounted) setState(() => _tag = null);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _tagError = describeError(e));
    } finally {
      if (mounted) setState(() => _tagBusy = false);
    }
  }

  /// Ticks the system's core books once they are known, unless something
  /// was picked first.
  void _maybePreselect() {
    final systemId = widget.systemId ?? '';
    if (!widget.preselectCore || _preselected || systemId.isEmpty) return;
    final suggested = ref.watch(suggestedResourcesProvider(systemId));
    if (!suggested.hasValue && !suggested.hasError) return;
    _preselected = true;
    final picks = suggestedPicks(suggested.value ?? const []);
    if (picks.isEmpty || widget.picked.isNotEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.picked.isEmpty) widget.onChanged(picks);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final types = offeredTypes(ref.watch(uiSettingsProvider).value);
    final type = types.contains(_type) ? _type : 'book';
    final tags = ref.watch(libraryTagsProvider).value ?? const <TagListItem>[];
    final hits = ref.watch(
      resourceSearchProvider((
        type: type,
        query: _query,
        systemId: type == 'book' ? widget.systemId : null,
      )),
    );
    _maybePreselect();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (types.length > 1) ...[
          SegmentedButton<String>(
            key: const Key('picker-type'),
            showSelectedIcon: false,
            segments: [
              for (final t in types)
                ButtonSegment(
                  value: t,
                  label: Text(resourceTypeLabels[t]!, key: Key('picker-type-$t')),
                ),
            ],
            selected: {type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _open.clear();
            }),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          key: const Key('picker-search'),
          controller: _search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: 'Search ${resourceTypeLabels[type]!.toLowerCase()} by name or folder',
            isDense: true,
          ),
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.sell_outlined, size: 16, color: GrimoireColors.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  key: const Key('picker-tag'),
                  isExpanded: true,
                  isDense: true,
                  value: _tag,
                  hint: const Text('Add everything with a tag…'),
                  items: [
                    for (final t in tags)
                      DropdownMenuItem(
                        value: t.internal,
                        child: Text('${t.display} (${t.count})', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _tag = v),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('picker-tag-add'),
                onPressed: _tag == null || _tagBusy ? null : () => _addTag(types),
                child: const Text('Add'),
              ),
            ],
          ),
          if (_tagError != null)
            Text(_tagError!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
        ],
        const SizedBox(height: 10),
        Container(
          height: 280,
          decoration: BoxDecoration(
            color: GrimoireColors.input,
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: AsyncBody(
            value: hits,
            onRetry: () => ref.invalidate(resourceSearchProvider),
            data: (all) => _tree(context, all, type),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          widget.picked.isEmpty ? 'Nothing picked yet.' : 'Picked (${widget.picked.length})',
          key: const Key('picker-count'),
          style: muted,
        ),
        if (widget.picked.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: ListView(
              shrinkWrap: true,
              children: [for (final p in widget.picked) _pickedRow(p)],
            ),
          ),
        ],
      ],
    );
  }

  Widget _tree(BuildContext context, List<ResourceSearchHit> all, String type) {
    final shown = [
      for (final h in all)
        if (!widget.exclude.contains(resourceKey(h.resourceType, h.resourceId))) h,
    ];
    final tree = buildFolderTree(shown, pin: type == 'book' ? widget.pinSystem : '');
    if (tree.isEmpty) {
      return Center(
        child: Text(
          _query.isEmpty ? 'Nothing here to link.' : 'Nothing matches "$_query".',
          style: const TextStyle(color: GrimoireColors.textMuted),
        ),
      );
    }
    // Searching opens every folder, so the matches show.
    final open = _query.isEmpty ? _open : folderKeys(tree).toSet();
    final rows = <Widget>[];
    final picked = _pickedKeys;
    void walk(List<FolderNode> nodes, int depth) {
      for (final node in nodes) {
        final items = node.allItems;
        final count = items
            .where((h) => picked.contains(resourceKey(h.resourceType, h.resourceId)))
            .length;
        final isOpen = open.contains(node.key);
        rows.add(
          _FolderRow(
            node: node,
            depth: depth,
            open: isOpen,
            checked: count == 0 ? false : (count == items.length ? true : null),
            onToggleOpen: () =>
                setState(() => isOpen ? _open.remove(node.key) : _open.add(node.key)),
            onCheck: (select) => widget.onChanged(toggleAll(widget.picked, items, select: select)),
          ),
        );
        if (!isOpen) continue;
        walk(node.folders, depth + 1);
        for (final h in node.items) {
          rows.add(
            _HitRow(
              hit: h,
              depth: depth + 1,
              checked: picked.contains(resourceKey(h.resourceType, h.resourceId)),
              onChanged: () => _toggle(h),
            ),
          );
        }
      }
    }

    walk(tree, 0);
    return ListView.builder(
      key: const Key('picker-tree'),
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i],
    );
  }

  Widget _pickedRow(PickedResource p) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(resourceIcon(p.type), size: 16, color: GrimoireColors.textMuted),
        const SizedBox(width: 8),
        Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis)),
        if (widget.showVisibility)
          DropdownButton<String>(
            key: Key('picked-vis-${p.key}'),
            isDense: true,
            value: p.visibility,
            items: [
              for (final v in resourceVisibilities)
                DropdownMenuItem(value: v, child: Text(resourceVisibilityLabels[v]!)),
            ],
            onChanged: (v) => widget.onChanged([
              for (final q in widget.picked) q.key == p.key ? q.withVisibility(v!) : q,
            ]),
          ),
        IconButton(
          key: Key('picked-remove-${p.key}'),
          tooltip: 'Take it out',
          iconSize: 18,
          visualDensity: VisualDensity.compact,
          onPressed: () => widget.onChanged([
            for (final q in widget.picked)
              if (q.key != p.key) q,
          ]),
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.node,
    required this.depth,
    required this.open,
    required this.checked,
    required this.onToggleOpen,
    required this.onCheck,
  });

  final FolderNode node;
  final int depth;
  final bool open;

  /// True when all of it is picked, false when none is, null when some is.
  final bool? checked;
  final VoidCallback onToggleOpen;
  final ValueChanged<bool> onCheck;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key('folder-${node.path}'),
    onTap: onToggleOpen,
    child: Padding(
      padding: EdgeInsets.only(left: 6.0 + depth * 18, right: 8),
      child: Row(
        children: [
          Icon(
            open ? Icons.expand_more : Icons.chevron_right,
            size: 18,
            color: GrimoireColors.textMuted,
          ),
          Checkbox(
            key: Key('folder-check-${node.path}'),
            tristate: true,
            value: checked,
            visualDensity: VisualDensity.compact,
            onChanged: (_) => onCheck(checked != true),
          ),
          const Icon(Icons.folder_outlined, size: 16, color: GrimoireColors.textDim),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${node.name} (${node.allItems.length})',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: GrimoireColors.textDim),
            ),
          ),
        ],
      ),
    ),
  );
}

class _HitRow extends ConsumerWidget {
  const _HitRow({
    required this.hit,
    required this.depth,
    required this.checked,
    required this.onChanged,
  });

  final ResourceSearchHit hit;
  final int depth;
  final bool checked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final thumb = client == null
        ? null
        : resourceThumbnail(
            client,
            type: hit.resourceType,
            id: hit.resourceId,
            hasThumbnail: hit.hasThumbnail == true,
          );
    return InkWell(
      key: Key('pick-${hit.resourceType}-${hit.resourceId}'),
      onTap: onChanged,
      child: Padding(
        padding: EdgeInsets.only(left: 30.0 + depth * 18, right: 8, top: 2, bottom: 2),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              visualDensity: VisualDensity.compact,
              onChanged: (_) => onChanged(),
            ),
            SizedBox(
              width: 24,
              height: 24,
              child: thumb == null
                  ? Icon(resourceIcon(hit.resourceType), size: 16, color: GrimoireColors.textMuted)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Image(
                        image: thumb,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          resourceIcon(hit.resourceType),
                          size: 16,
                          color: GrimoireColors.textMuted,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(hit.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// Links library items to a campaign. Pops `true` once something was linked.
class LinkResourcesDialog extends ConsumerStatefulWidget {
  const LinkResourcesDialog({super.key, required this.campaign, required this.linked});

  final CampaignOut campaign;

  /// `type:id` keys of what is linked already.
  final Set<String> linked;

  @override
  ConsumerState<LinkResourcesDialog> createState() => _LinkResourcesDialogState();
}

class _LinkResourcesDialogState extends ConsumerState<LinkResourcesDialog> {
  var _picked = <PickedResource>[];
  bool _busy = false;
  String? _error;

  Future<void> _link() async {
    final client = ref.read(activeClientProvider);
    if (client == null || _picked.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final made = await client.linkCampaignResources(widget.campaign.id, [
        for (final p in _picked) p.toAdd(),
      ]);
      if (!mounted) return;
      final skipped = _picked.length - made.length;
      if (skipped > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${made.length} of ${_picked.length} linked. The rest were linked already '
              "or aren't yours to link.",
            ),
          ),
        );
      }
      Navigator.pop(context, true);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    return AlertDialog(
      title: const Text('Link resources'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResourcePicker(
                picked: _picked,
                onChanged: (next) => setState(() => _picked = next),
                pinSystem: c.systemDisplayName,
                exclude: widget.linked,
                showVisibility: c.isGmCampaign == true,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const Key('link-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('link-save'),
          onPressed: _busy || _picked.isEmpty ? null : _link,
          child: Text(_picked.isEmpty ? 'Link' : 'Link ${_picked.length}'),
        ),
      ],
    );
  }
}

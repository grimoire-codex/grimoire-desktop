import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_members.dart' show CampaignSection;
import 'campaign_providers.dart';
import 'category_manager.dart';
import 'resource_actions.dart';
import 'resource_picker.dart';

/// Asks for any file to upload; null when cancelled.
typedef PickUploadFile = Future<Upload?> Function();

Future<Upload?> pickUploadFile() async {
  final file = await file_selector.openFile();
  if (file == null) return null;
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    // The server labels an upload by its extension, not this.
    contentType: 'application/octet-stream',
  );
}

/// How the resources panel asks for a file. Tests swap in a file of their own.
final uploadFilePickerProvider = Provider<PickUploadFile>((ref) => pickUploadFile);

/// What a campaign keeps to hand: library books, maps, tokens and audio linked
/// to it, and files uploaded to it, in the GM's categories. The GM links,
/// uploads, files, orders and shares them; a group campaign's players see
/// what is shared with them. Mirrors the web's `ResourcesPanel.tsx`.
class CampaignResources extends ConsumerStatefulWidget {
  const CampaignResources({super.key, required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<CampaignResources> createState() => _CampaignResourcesState();
}

class _CampaignResourcesState extends ConsumerState<CampaignResources> {
  /// Folded groups, by key; seeded once from the list's length.
  Set<String>? _collapsed;
  bool _busy = false;

  /// An order just sent, shown until the server's list replaces [_orderFor].
  List<String>? _order;
  List<LinkedResourceOut>? _orderFor;

  CampaignRights get _r => widget.rights;
  CampaignOut get _c => _r.campaign;

  /// The GM's controls stay hidden while the campaign is read-only.
  bool get _canEdit => _r.canManage && !_r.isArchived;

  void _changed() {
    ref.invalidate(campaignResourcesProvider(_c.id));
    ref.invalidate(campaignCategoriesProvider(_c.id));
  }

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await action(client);
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    } finally {
      _changed();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link(List<LinkedResourceOut> resources) async {
    final linked = await showDialog<bool>(
      context: context,
      builder: (_) => LinkResourcesDialog(
        campaign: _c,
        linked: {for (final r in resources) resourceKey(r.resourceType, r.resourceId)},
      ),
    );
    if (linked == true) _changed();
  }

  Future<void> _upload() async {
    final file = await ref.read(uploadFilePickerProvider)();
    if (file == null) return;
    await _run((client) async {
      await client.uploadCampaignFile(_c.id, file);
      if (mounted && _r.isGroup) {
        _tell('Uploaded ${file.filename}. Only you see it until you share it.');
      }
    });
  }

  Future<void> _manageCategories() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CategoryManager(campaign: _c),
    );
    _changed();
  }

  Future<void> _reorder(List<LinkedResourceOut> all, List<LinkedResourceOut> newGroupOrder) async {
    final ids = reorderedIds([for (final r in all) r.id], newGroupOrder);
    setState(() {
      _order = ids;
      _orderFor = all;
    });
    await _run((client) => client.reorderCampaignResources(_c.id, ids));
  }

  Future<void> _remove(LinkedResourceOut r) async {
    if (r.resourceType == 'file') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete "${r.name}"?'),
          content: const SizedBox(
            width: 400,
            child: Text('An uploaded file is deleted from the campaign when it is taken off.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm'),
              style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _run((client) => client.removeCampaignResource(_c.id, r.id));
  }

  Future<void> _update(LinkedResourceOut r, ResourceUpdate update) =>
      _run((client) => client.updateCampaignResource(_c.id, r.id, update));

  @override
  Widget build(BuildContext context) {
    final resources = ref.watch(campaignResourcesProvider(_c.id));
    final categories = ref.watch(campaignCategoriesProvider(_c.id));
    final settings = _canEdit ? ref.watch(uiSettingsProvider).value : null;
    // Uploads can be turned off for everyone but admins.
    final canUpload =
        _canEdit && settings != null && (!settings.campaignUploadsDisabled || _r.role == 'admin');
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: GrimoireColors.textMuted);
    final list = resources.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: CampaignSection(
        key: const Key('campaign-resources'),
        title: 'Resources',
        icon: Icons.collections_bookmark_outlined,
        action: !_canEdit
            ? null
            : Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    key: const Key('resources-categories'),
                    onPressed: _busy ? null : _manageCategories,
                    icon: const Icon(Icons.folder_copy_outlined, size: 16),
                    label: const Text('Categories'),
                  ),
                  if (canUpload)
                    TextButton.icon(
                      key: const Key('resources-upload'),
                      onPressed: _busy ? null : _upload,
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('Upload a file'),
                    ),
                  FilledButton.tonalIcon(
                    key: const Key('resources-link'),
                    onPressed: _busy || list == null ? null : () => _link(list),
                    icon: const Icon(Icons.add_link, size: 16),
                    label: const Text('Link resources'),
                  ),
                ],
              ),
        child: AsyncBody(
          value: resources,
          onRetry: _changed,
          data: (all) {
            final cats = categories.value ?? const <CampaignCategoryOut>[];
            if (all.isEmpty) {
              return Text(
                _canEdit
                    ? 'Nothing linked yet. Link books, maps, tokens and audio from the library, '
                          'or upload a file.'
                    : (_r.isOwner ? 'Nothing linked.' : 'Nothing shared with you yet.'),
                style: muted,
              );
            }
            if (!identical(_orderFor, all)) {
              _order = null;
              _orderFor = null;
            }
            final shown = _order == null ? all : _sorted(all, _order!);
            final collapsed = _collapsed ??= startCollapsed(all, cats)
                ? {for (final g in resourceGroups(all, cats, _c.resourceGroupOrder)) g.key}
                : <String>{};
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final g in resourceGroups(shown, cats, _c.resourceGroupOrder))
                  _Group(
                    group: g,
                    collapsed: collapsed.contains(g.key),
                    onToggle: () => setState(
                      () => collapsed.contains(g.key)
                          ? collapsed.remove(g.key)
                          : collapsed.add(g.key),
                    ),
                    canEdit: _canEdit,
                    rowBuilder: (r, index) => _ResourceRow(
                      key: ValueKey(r.id),
                      resource: r,
                      rights: _r,
                      canEdit: _canEdit && !_busy,
                      categories: cats,
                      index: index,
                      canMoveUp: canMove(g.items, index, -1),
                      canMoveDown: canMove(g.items, index, 1),
                      onMove: (direction) =>
                          _reorder(shown, moveItem(g.items, index, index + direction)),
                      onUpdate: (update) => _update(r, update),
                      onRemove: () => _remove(r),
                    ),
                    onReorder: (from, to) => _reorder(shown, moveItem(g.items, from, to)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  static List<LinkedResourceOut> _sorted(List<LinkedResourceOut> all, List<String> order) {
    final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
    return [...all]..sort((a, b) => (rank[a.id] ?? 1 << 30).compareTo(rank[b.id] ?? 1 << 30));
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.group,
    required this.collapsed,
    required this.onToggle,
    required this.canEdit,
    required this.rowBuilder,
    required this.onReorder,
  });

  final ResourceGroup group;
  final bool collapsed;
  final VoidCallback onToggle;
  final bool canEdit;
  final Widget Function(LinkedResourceOut resource, int index) rowBuilder;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final label = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: GrimoireColors.textMuted, letterSpacing: 0.8);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('group-${g.key}'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    collapsed ? Icons.chevron_right : Icons.expand_more,
                    size: 18,
                    color: GrimoireColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    g.isCategory ? Icons.folder_outlined : resourceIcon(g.type!),
                    size: 15,
                    color: GrimoireColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text('${g.label.toUpperCase()} (${g.items.length})', style: label),
                ],
              ),
            ),
          ),
          if (!collapsed)
            if (g.items.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: GrimoireColors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Empty. File a resource here from its menu.',
                  style: TextStyle(color: GrimoireColors.textMuted, fontStyle: FontStyle.italic),
                ),
              )
            else if (canEdit)
              ReorderableListView.builder(
                key: Key('reorder-${g.key}'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: g.items.length,
                onReorderItem: onReorder,
                itemBuilder: (_, i) => rowBuilder(g.items[i], i),
              )
            else
              for (var i = 0; i < g.items.length; i++) rowBuilder(g.items[i], i),
        ],
      ),
    );
  }
}

class _ResourceRow extends ConsumerStatefulWidget {
  const _ResourceRow({
    super.key,
    required this.resource,
    required this.rights,
    required this.canEdit,
    required this.categories,
    required this.index,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMove,
    required this.onUpdate,
    required this.onRemove,
  });

  final LinkedResourceOut resource;
  final CampaignRights rights;
  final bool canEdit;
  final List<CampaignCategoryOut> categories;
  final int index;
  final bool canMoveUp;
  final bool canMoveDown;
  final ValueChanged<int> onMove;
  final ValueChanged<ResourceUpdate> onUpdate;
  final VoidCallback onRemove;

  @override
  ConsumerState<_ResourceRow> createState() => _ResourceRowState();
}

class _ResourceRowState extends ConsumerState<_ResourceRow> {
  bool _hover = false;

  LinkedResourceOut get _res => widget.resource;
  String get _campaignId => widget.rights.campaign.id;

  List<PopupMenuEntry<VoidCallback>> _menu() {
    final r = _res;
    final inCategory = r.categoryId != null && widget.categories.any((c) => c.id == r.categoryId);
    return [
      if (r.resourceType != 'model')
        PopupMenuItem(
          key: const Key('resource-open'),
          value: () => openResource(context, ref, _campaignId, r),
          child: Text(openLabel(r)),
        ),
      if (canSaveCopy(r))
        PopupMenuItem(
          key: const Key('resource-save'),
          value: () => saveResourceCopy(context, ref, _campaignId, r),
          child: const Text('Save a copy…'),
        ),
      if (widget.canEdit) ...[
        const PopupMenuDivider(),
        if (widget.canMoveUp)
          PopupMenuItem(
            key: const Key('resource-up'),
            value: () => widget.onMove(-1),
            child: const Text('Move up'),
          ),
        if (widget.canMoveDown)
          PopupMenuItem(
            key: const Key('resource-down'),
            value: () => widget.onMove(1),
            child: const Text('Move down'),
          ),
        if (widget.categories.isNotEmpty) ...[
          const PopupMenuItem(enabled: false, height: 28, child: Text('File under')),
          PopupMenuItem(
            key: const Key('category-none'),
            value: () => widget.onUpdate(const ResourceUpdate(categoryId: '')),
            child: _check(
              !inCategory,
              'Its own group (${resourceTypeLabels[r.resourceType] ?? 'Files'})',
            ),
          ),
          for (final c in widget.categories)
            PopupMenuItem(
              key: Key('category-${c.id}'),
              value: () => widget.onUpdate(ResourceUpdate(categoryId: c.id)),
              child: _check(r.categoryId == c.id, c.name),
            ),
        ],
        const PopupMenuDivider(),
        PopupMenuItem(
          key: const Key('resource-remove'),
          value: widget.onRemove,
          child: Text(
            r.resourceType == 'file' ? 'Delete the file…' : 'Unlink',
            style: const TextStyle(color: GrimoireColors.danger),
          ),
        ),
      ],
    ];
  }

  static Widget _check(bool on, String label) => Row(
    children: [
      SizedBox(width: 22, child: on ? const Icon(Icons.check, size: 16) : null),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final r = _res;
    final rights = widget.rights;
    final client = ref.watch(activeClientProvider);
    final isBook = r.resourceType == 'book';
    final thumb = client == null
        ? null
        : resourceThumbnail(
            client,
            type: r.resourceType,
            id: r.resourceId,
            campaignId: _campaignId,
            hasThumbnail: r.hasThumbnail == true,
            isImage: r.isImage,
          );
    final showVisibility = rights.isGroup;
    final players = [
      for (final m in rights.campaign.members)
        if (m.isOwner != true) m,
    ];
    final menu = _menu();
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        key: Key('resource-${r.id}'),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
        decoration: BoxDecoration(
          color: _hover ? GrimoireColors.cardHover : GrimoireColors.panel,
          border: Border.all(color: GrimoireColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.canEdit)
              ReorderableDragStartListener(
                index: widget.index,
                child: const MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.drag_indicator, size: 18, color: GrimoireColors.textMuted),
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Container(
              width: isBook ? 34 : 42,
              height: isBook ? 46 : 42,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: GrimoireColors.bgDeep,
                borderRadius: BorderRadius.circular(4),
              ),
              child: thumb == null
                  ? Icon(resourceIcon(r.resourceType), size: 18, color: GrimoireColors.textMuted)
                  : Image(
                      image: thumb,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        resourceIcon(r.resourceType),
                        size: 18,
                        color: GrimoireColors.textMuted,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: openLabel(r),
                    child: InkWell(
                      key: Key('resource-name-${r.id}'),
                      onTap: r.resourceType == 'model'
                          ? null
                          : () => openResource(context, ref, _campaignId, r),
                      child: Text(
                        r.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                  if (showVisibility && !widget.canEdit)
                    Text(
                      resourceVisibilityLabels[r.visibility] ?? '',
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                  if (showVisibility &&
                      widget.canEdit &&
                      r.visibility == 'private' &&
                      players.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final m in players)
                          FilterChip(
                            key: Key('share-${r.id}-${m.userId}'),
                            label: Text(
                              (m.characterName ?? '').trim().isNotEmpty
                                  ? m.characterName!
                                  : memberName(m),
                            ),
                            visualDensity: VisualDensity.compact,
                            labelStyle: const TextStyle(fontSize: 12),
                            selected: (r.sharedUserIds ?? const []).contains(m.userId),
                            onSelected: (on) {
                              final ids = {...?r.sharedUserIds};
                              on ? ids.add(m.userId) : ids.remove(m.userId);
                              widget.onUpdate(ResourceUpdate(sharedUserIds: ids.toList()..sort()));
                            },
                          ),
                      ],
                    ),
                  ],
                  if (showVisibility &&
                      widget.canEdit &&
                      r.visibility == 'private' &&
                      (r.sharedUserIds ?? const []).isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Shared with no one yet: pick who sees it.',
                        style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                      ),
                    ),
                ],
              ),
            ),
            if (showVisibility && widget.canEdit)
              PopupMenuButton<String>(
                key: Key('visibility-${r.id}'),
                tooltip: 'Who sees it',
                onSelected: (v) => widget.onUpdate(ResourceUpdate(visibility: v)),
                itemBuilder: (_) => [
                  for (final v in resourceVisibilities)
                    PopupMenuItem(
                      key: Key('vis-$v'),
                      value: v,
                      child: _check(r.visibility == v, resourceVisibilityLabels[v]!),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        switch (r.visibility) {
                          'public' => Icons.groups_outlined,
                          'private' => Icons.person_outline,
                          _ => Icons.lock_outline,
                        },
                        size: 16,
                        color: r.visibility == 'public'
                            ? GrimoireColors.accent
                            : GrimoireColors.textDim,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        resourceVisibilityLabels[r.visibility] ?? 'GM only',
                        style: TextStyle(
                          fontSize: 12,
                          color: r.visibility == 'public'
                              ? GrimoireColors.accent
                              : GrimoireColors.textDim,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 18, color: GrimoireColors.textMuted),
                    ],
                  ),
                ),
              ),
            if (menu.isNotEmpty)
              PopupMenuButton<VoidCallback>(
                key: Key('resource-menu-${r.id}'),
                tooltip: 'More',
                itemBuilder: (_) => menu,
                onSelected: (action) => action(),
                icon: const Icon(Icons.more_horiz, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}

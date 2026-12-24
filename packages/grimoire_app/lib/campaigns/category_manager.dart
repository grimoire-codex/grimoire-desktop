import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_providers.dart';

/// The GM's resource categories: add, rename and delete them, and set the
/// order of every group on the panel, the built-in type groups included.
/// Mirrors the web's `CategoryManager.tsx`.
class CategoryManager extends ConsumerStatefulWidget {
  const CategoryManager({super.key, required this.campaign});

  final CampaignOut campaign;

  @override
  ConsumerState<CategoryManager> createState() => _CategoryManagerState();
}

class _CategoryManagerState extends ConsumerState<CategoryManager> {
  final _newName = TextEditingController();
  final _rename = TextEditingController();
  late List<String> _order = widget.campaign.resourceGroupOrder;
  String? _renaming;
  bool _busy = false;
  String? _error;

  String get _id => widget.campaign.id;

  @override
  void dispose() {
    _newName.dispose();
    _rename.dispose();
    super.dispose();
  }

  void _changed() {
    ref.invalidate(campaignCategoriesProvider(_id));
    ref.invalidate(campaignResourcesProvider(_id));
    // The group order is kept on the campaign.
    ref.invalidate(campaignProvider(_id));
  }

  Future<bool> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(client);
      _changed();
      return true;
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final name = _newName.text.trim();
    if (name.isEmpty) return;
    if (await _run((client) => client.createCampaignCategory(_id, name))) _newName.clear();
  }

  Future<void> _saveRename(String categoryId) async {
    final name = _rename.text.trim();
    if (name.isEmpty) return;
    if (await _run((client) => client.renameCampaignCategory(_id, categoryId, name))) {
      if (mounted) setState(() => _renaming = null);
    }
  }

  Future<void> _move(List<GroupOrderRow> rows, int index, int direction) async {
    final next = [...rows];
    final other = index + direction;
    final row = next.removeAt(index);
    next.insert(other, row);
    final before = _order;
    setState(() => _order = [for (final r in next) r.key]);
    final ok = await _run((client) async {
      final stored = await client.setResourceGroupOrder(_id, _order);
      final cats = [
        for (final r in next)
          if (r.isCategory) r.category!.id,
      ];
      if (cats.isNotEmpty) await client.reorderCampaignCategories(_id, cats);
      if (mounted) setState(() => _order = stored);
    });
    if (!ok && mounted) setState(() => _order = before);
  }

  Future<void> _delete(CampaignCategoryOut category) async {
    final mode = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${category.name}"?'),
        content: const SizedBox(
          width: 420,
          child: Text(
            'Its resources can go back to their own groups (Books, Maps…), or be unlinked '
            'from the campaign with it. Unlinking leaves the library as it is.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          OutlinedButton(
            key: const Key('delete-unlink'),
            style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, 'unlink'),
            child: const Text('Unlink them too'),
          ),
          FilledButton(
            key: const Key('delete-keep'),
            onPressed: () => Navigator.pop(context, 'keep'),
            child: const Text('Keep the resources'),
          ),
        ],
      ),
    );
    if (mode == null) return;
    await _run(
      (client) => client.deleteCampaignCategory(_id, category.id, unlinkItems: mode == 'unlink'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(campaignCategoriesProvider(_id));
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Categories'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Group resources your own way. The order here is the order on the campaign '
              'page, the built-in groups included.',
              style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('category-new'),
                    controller: _newName,
                    onSubmitted: (_) => _add(),
                    decoration: const InputDecoration(hintText: 'New category', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  key: const Key('category-add'),
                  onPressed: _busy ? null : _add,
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: AsyncBody(
                value: categories,
                onRetry: () => ref.invalidate(campaignCategoriesProvider(_id)),
                data: (cats) {
                  final rows = groupOrderRows(cats, _order);
                  return ListView(
                    shrinkWrap: true,
                    children: [for (var i = 0; i < rows.length; i++) _row(rows, i)],
                  );
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('category-error'),
                style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }

  Widget _row(List<GroupOrderRow> rows, int i) {
    final row = rows[i];
    final cat = row.category;
    final renaming = cat != null && _renaming == cat.id;
    return Container(
      key: Key('group-row-${row.key}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Icon(
            row.isCategory ? Icons.folder_outlined : Icons.layers_outlined,
            size: 16,
            color: GrimoireColors.textDim,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: renaming
                ? TextField(
                    key: Key('category-name-${cat.id}'),
                    controller: _rename,
                    autofocus: true,
                    onSubmitted: (_) => _saveRename(cat.id),
                    decoration: const InputDecoration(isDense: true),
                  )
                : Text.rich(
                    TextSpan(
                      text: row.label,
                      children: [
                        if (!row.isCategory)
                          const TextSpan(
                            text: '  built in',
                            style: TextStyle(color: GrimoireColors.textMuted, fontSize: 12),
                          ),
                      ],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          if (renaming) ...[
            IconButton(
              key: const Key('category-rename-save'),
              tooltip: 'Save',
              onPressed: _busy ? null : () => _saveRename(cat.id),
              icon: const Icon(Icons.check, size: 18),
            ),
            IconButton(
              tooltip: 'Cancel',
              onPressed: () => setState(() => _renaming = null),
              icon: const Icon(Icons.close, size: 18),
            ),
          ] else ...[
            IconButton(
              key: Key('group-up-${row.key}'),
              tooltip: 'Move up',
              onPressed: _busy || i == 0 ? null : () => _move(rows, i, -1),
              icon: const Icon(Icons.arrow_upward, size: 18),
            ),
            IconButton(
              key: Key('group-down-${row.key}'),
              tooltip: 'Move down',
              onPressed: _busy || i == rows.length - 1 ? null : () => _move(rows, i, 1),
              icon: const Icon(Icons.arrow_downward, size: 18),
            ),
            if (cat != null) ...[
              IconButton(
                key: Key('category-rename-${cat.id}'),
                tooltip: 'Rename',
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _renaming = cat.id;
                        _rename.text = cat.name;
                      }),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              IconButton(
                key: Key('category-delete-${cat.id}'),
                tooltip: 'Delete',
                onPressed: _busy ? null : () => _delete(cat),
                icon: const Icon(Icons.delete_outline, size: 18, color: GrimoireColors.danger),
              ),
            ] else
              const SizedBox(width: 80),
          ],
        ],
      ),
    );
  }
}

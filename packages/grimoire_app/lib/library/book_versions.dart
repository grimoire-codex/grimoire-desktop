import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'book_actions.dart' show downloadBook;
import 'book_editor.dart' show refreshBook;
import 'library_providers.dart';
import 'metadata_fields.dart';

// Two parts of a book's editor that save at once: its versions (admins) and
// the other systems' shelves it is shown on (GMs and admins). Mirrors the
// web's BookVersionsSection and BookSystemLinksSection.

/// A book's versions, the main one first: what each is, which leads, and
/// unlinking or deleting one. Admins.
class BookVersionsSection extends ConsumerStatefulWidget {
  const BookVersionsSection({super.key, required this.book});

  final BookDetail book;

  @override
  ConsumerState<BookVersionsSection> createState() => _BookVersionsSectionState();
}

class _BookVersionsSectionState extends ConsumerState<BookVersionsSection> {
  bool _busy = false;
  String? _error;

  BookDetail get b => widget.book;
  GrimoireClient get _client => ref.read(activeClientProvider)!;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      refreshBook(ref, b.id);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _describe(VersionOption v) async {
    final picked = await showDialog<({String kind, String label})>(
      context: context,
      builder: (_) => _DescribeDialog(version: v),
    );
    if (picked == null) return;
    await _run(() => _client.describeVersion('book', v.id, picked.kind, picked.label));
  }

  Future<void> _delete(VersionOption v) async {
    final deleteFile = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('version-delete-dialog'),
        title: const Text('Delete this version?'),
        content: Text(
          '${versionName(v)} (${v.filename}). Remove just its entry and leave the file in the '
          'library folder (a rescan finds it again), or delete the file too.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            key: const Key('version-delete-entry'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Remove entry only'),
          ),
          FilledButton(
            key: const Key('version-delete-file'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete file'),
          ),
        ],
      ),
    );
    if (deleteFile == null) return;
    await _run(() => _client.deleteVersion('book', v.id, deleteFile: deleteFile));
  }

  @override
  Widget build(BuildContext context) {
    final versions = versionOptions(
      id: b.id,
      filename: b.filename,
      mainId: b.variantMainId,
      mainKind: b.variantMainKind,
      mainLabel: b.variantMainLabel,
      mainFilename: b.variantMainFilename,
      variants: b.variants,
    );
    if (versions.isEmpty) return const SizedBox.shrink();
    final main = versions.first;
    return Column(
      key: const Key('versions-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel('Versions (${versions.length}) · changes here save at once'),
        for (final v in versions)
          Padding(
            key: Key('version-row-${v.id}'),
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(
                  v.isMain ? Icons.star_outline : Icons.layers_outlined,
                  size: 16,
                  color: GrimoireColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(versionName(v)),
                      if (versionFilename(v).isNotEmpty)
                        Text(
                          versionFilename(v),
                          style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('version-describe-${v.id}'),
                  tooltip: 'What this version is',
                  iconSize: 16,
                  onPressed: _busy ? null : () => _describe(v),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: Key('version-save-${v.id}'),
                  tooltip: 'Download',
                  iconSize: 16,
                  onPressed: () => downloadBook(context, ref, v.id, v.filename),
                  icon: const Icon(Icons.download_outlined),
                ),
                if (!v.isMain) ...[
                  IconButton(
                    key: Key('version-main-${v.id}'),
                    tooltip: 'Make it the main version',
                    iconSize: 16,
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _client.promoteVersion(
                              'book',
                              newMainId: v.id,
                              oldMainId: main.id,
                              // The old main keeps its description, or becomes a version.
                              kind: main.kind.isEmpty ? 'version' : main.kind,
                              label: main.label,
                            ),
                          ),
                    icon: const Icon(Icons.star_border),
                  ),
                  IconButton(
                    key: Key('version-unlink-${v.id}'),
                    tooltip: 'Unlink: a book of its own again',
                    iconSize: 16,
                    onPressed: _busy
                        ? null
                        : () => _run(() => _client.unlinkVersions('book', [v.id])),
                    icon: const Icon(Icons.link_off),
                  ),
                  IconButton(
                    key: Key('version-delete-${v.id}'),
                    tooltip: 'Delete this version',
                    iconSize: 16,
                    color: GrimoireColors.danger,
                    onPressed: _busy ? null : () => _delete(v),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ],
            ),
          ),
        if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
      ],
    );
  }
}

class _DescribeDialog extends StatefulWidget {
  const _DescribeDialog({required this.version});

  final VersionOption version;

  @override
  State<_DescribeDialog> createState() => _DescribeDialogState();
}

class _DescribeDialogState extends State<_DescribeDialog> {
  late String _kind = variantKindsFor('book').contains(widget.version.kind)
      ? widget.version.kind
      : 'version';
  late final _label = TextEditingController(text: widget.version.label);

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('version-describe-dialog'),
    title: const Text('What this version is'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('version-kind'),
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Type', isDense: true),
            items: [
              for (final k in variantKindsFor('book'))
                DropdownMenuItem(value: k, child: Text(variantKindNames[k] ?? k)),
            ],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          TextField(
            key: const Key('version-label'),
            controller: _label,
            decoration: const InputDecoration(
              labelText: 'Label (optional)',
              hintText: 'e.g. v1.2, night lighting',
              isDense: true,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('version-describe-save'),
        onPressed: () => Navigator.pop(context, (kind: _kind, label: _label.text.trim())),
        child: const Text('Save'),
      ),
    ],
  );
}

/// The systems a book is shown on besides its own.
final bookSystemsProvider = FutureProvider.autoDispose.family<List<BookSystemLinkRef>, String>(
  (ref, bookId) => ref.watch(activeClientProvider)!.bookSystems(bookId),
);

/// Every system of a game type, children included, to show a book on.
final allSystemsProvider = FutureProvider.autoDispose.family<List<SystemSummary>, String>(
  (ref, gameType) =>
      ref.watch(activeClientProvider)!.systems(gameType: gameType, includeChildren: true),
);

/// The other systems' shelves a book is shown on, each in a category of its
/// own there; added to and taken off at once. GMs and admins.
class AlsoShownInSection extends ConsumerStatefulWidget {
  const AlsoShownInSection({super.key, required this.book});

  final BookDetail book;

  @override
  ConsumerState<AlsoShownInSection> createState() => _AlsoShownInSectionState();
}

class _AlsoShownInSectionState extends ConsumerState<AlsoShownInSection> {
  String? _error;
  bool _busy = false;
  int _field = 0;

  BookDetail get b => widget.book;

  Future<void> _run(Future<void> Function(GrimoireClient c) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(activeClientProvider)!);
      ref.invalidate(bookSystemsProvider(b.id));
      refreshBook(ref, b.id);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _categories(String systemId) => orderCategories({
    ...(b.gameType == 'wargame' ? wargameCategoryOrder : ttrpgCategoryOrder),
    ...?ref.watch(shelfFacetsProvider(systemId)).value?.categories,
  }, b.gameType);

  @override
  Widget build(BuildContext context) {
    final links = ref.watch(bookSystemsProvider(b.id));
    final all = ref.watch(allSystemsProvider(b.gameType)).value ?? const <SystemSummary>[];
    final linked = {for (final l in links.value ?? const <BookSystemLinkRef>[]) l.id};
    final candidates = [
      for (final s in all)
        if (s.id != b.gameSystem?.id && !linked.contains(s.id) && s.containerKind.isEmpty) s,
    ]..sort((x, y) => compareNames(x.name, y.name));
    return Column(
      key: const Key('also-shown-in'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Also shown in · changes here save at once'),
        AsyncBody(
          value: links,
          onRetry: () => ref.invalidate(bookSystemsProvider(b.id)),
          data: (list) => Column(
            children: [
              if (list.isEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Only on its own system\'s shelf.',
                    style: TextStyle(color: GrimoireColors.textMuted),
                  ),
                ),
              for (final l in list)
                Padding(
                  key: Key('shown-in-${l.id}'),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.name)),
                      SizedBox(
                        width: 280,
                        child: DropdownButtonFormField<String?>(
                          key: Key('shown-in-category-${l.id}'),
                          initialValue: l.category,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('Its own category')),
                            for (final c in _categories(l.id))
                              DropdownMenuItem(value: c, child: Text(shelfCategoryLabel(c))),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => _run((c) => c.setBookSystemCategory(b.id, l.id, v)),
                        ),
                      ),
                      IconButton(
                        key: Key('shown-in-remove-${l.id}'),
                        tooltip: 'Take it off this shelf',
                        iconSize: 16,
                        onPressed: _busy ? null : () => _run((c) => c.removeBookSystem(b.id, l.id)),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              Autocomplete<SystemSummary>(
                key: ValueKey('shown-in-add-$_field'),
                displayStringForOption: (s) => s.name,
                optionsBuilder: (v) {
                  final q = v.text.trim().toLowerCase();
                  if (q.isEmpty) return const [];
                  return candidates.where((s) => s.name.toLowerCase().contains(q)).take(12);
                },
                onSelected: (s) {
                  _run((c) => c.addBookSystem(b.id, s.id));
                  setState(() => _field++);
                },
                fieldViewBuilder: (context, controller, focus, submit) => TextField(
                  key: const Key('shown-in-add'),
                  controller: controller,
                  focusNode: focus,
                  decoration: const InputDecoration(
                    hintText: 'Show it on another system\'s shelf…',
                    prefixIcon: Icon(Icons.add, size: 18),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
      ],
    );
  }
}

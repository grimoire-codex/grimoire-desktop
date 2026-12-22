import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/catalogue_sections.dart' show lookupProvider;
import '../settings/settings_common.dart' show confirmAction;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'codex_panel.dart';
import 'library_providers.dart';
import 'metadata_fetch_dialog.dart';
import 'metadata_fields.dart';
import 'system_filters.dart' show tell;

/// The tags in use on systems, to suggest.
final systemTagsProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final client = ref.watch(activeClientProvider)!;
  return [for (final t in await client.tagsInUse('system')) t.display];
});

/// A system's books, for choosing which one's cover it shows.
final coverChoicesProvider = FutureProvider.autoDispose.family<List<BookOut>, String>(
  (ref, systemId) async =>
      (await ref.watch(activeClientProvider)!.systemBooks(systemId, limit: 200)).books,
);

/// Everything shown after a system's metadata changes.
void refreshSystem(WidgetRef ref, String systemId) {
  ref.invalidate(systemProvider(systemId));
  ref.invalidate(systemsProvider);
}

/// A system's metadata, edited and saved together (only what changed is
/// sent); its cover, chosen from its books or uploaded, changed at once; and,
/// when it holds nothing, deleting it. GMs and admins; who can see it is an
/// admin's. Mirrors the web's SystemEditor.
class SystemEditorDialog extends ConsumerStatefulWidget {
  const SystemEditorDialog({super.key, required this.system});

  final SystemDetail system;

  @override
  ConsumerState<SystemEditorDialog> createState() => _SystemEditorDialogState();
}

class _SystemEditorDialogState extends ConsumerState<SystemEditorDialog> {
  late final Map<String, Object?> _original = systemEditFields(widget.system);
  late final Map<String, Object?> _f = {..._original};
  late String _year = widget.system.year?.toString() ?? '';
  late List<EditLink> _publishers = [
    for (final p in widget.system.publishers) (label: p.name, url: p.url),
  ];
  late List<EditLink> _links = [for (final l in widget.system.urls) (label: l.label, url: l.url)];
  late List<EditLink> _builders = [
    for (final l in widget.system.characterBuilderUrls) (label: l.label, url: l.url),
  ];
  String? _error;
  bool _saving = false;
  int _merges = 0;

  SystemDetail get s => widget.system;

  List<EditLink> _linksOf(Object? v, {String name = 'label'}) => [
    for (final l in (v as List? ?? const []).whereType<Map>())
      (label: '${l[name] ?? ''}', url: '${l['url'] ?? ''}'),
  ];

  /// Takes in fields a fetch already saved: they are saved, so not changes.
  void _merge(Map<String, Object?> saved) {
    setState(() {
      for (final MapEntry(:key, :value) in saved.entries) {
        _original[key] = value;
        _f[key] = value;
      }
      if (saved.containsKey('year')) _year = '${saved['year'] ?? ''}';
      if (saved.containsKey('publishers')) {
        _publishers = _linksOf(saved['publishers'], name: 'name');
      }
      if (saved.containsKey('urls')) _links = _linksOf(saved['urls']);
      if (saved.containsKey('character_builder_urls')) {
        _builders = _linksOf(saved['character_builder_urls']);
      }
      _merges++;
    });
    refreshSystem(ref, s.id);
  }

  Future<void> _fetch() async {
    final saved = await fetchMetadata(context, kind: 'systems', id: s.id, query: s.name);
    if (saved != null && mounted) _merge(saved);
  }

  void _set(String key, Object? value) => setState(() => _f[key] = value);

  Map<String, Object?> _edited() => {
    ..._f,
    'publishers': [
      for (final p in _publishers)
        if (p.label.trim().isNotEmpty) {'name': p.label.trim(), 'url': p.url.trim()},
    ],
    'urls': cleanLinks(_links),
    'character_builder_urls': cleanLinks(_builders),
    'year': parseDate(_year, '', '').year,
  };

  Future<void> _save() async {
    final problem = dateProblem(_year, '', '');
    final name = '${_f['name'] ?? ''}'.trim();
    if (problem != null || name.isEmpty) {
      setState(() => _error = problem ?? 'A system needs a name.');
      return;
    }
    final admin = ref.read(currentUserProvider).value?.role == 'admin';
    final changes = fieldChanges(_original, {..._edited(), 'name': name}, admin: admin);
    if (changes.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(activeClientProvider)!.updateSystem(s.id, changes);
      refreshSystem(ref, s.id);
      if (!mounted) return;
      Navigator.pop(context, true);
      tell(context, 'Saved $name.');
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = describeError(e);
        });
      }
    }
  }

  Future<void> _cover({required bool remove}) async {
    final client = ref.read(activeClientProvider)!;
    try {
      if (remove) {
        await client.removeSystemCover(s.id);
      } else {
        final image = await ref.read(imagePickerProvider)();
        if (image == null) return;
        await client.uploadSystemCover(s.id, image);
      }
      refreshSystem(ref, s.id);
      if (mounted) tell(context, remove ? 'Cover removed.' : 'Cover uploaded.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmAction(
      context,
      title: 'Delete ${s.name}?',
      message:
          'It holds no books and no other systems. Its record goes; nothing in the library '
          'folder changes.',
      action: 'Delete system',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(activeClientProvider)!.deleteSystem(s.id);
      ref.invalidate(systemsProvider);
      if (!mounted) return;
      Navigator.pop(context, true);
      context.go(
        s.parentId != null
            ? '/system/${Uri.encodeComponent(s.parentId!)}'
            : (s.gameType == 'wargame' ? '/armory' : '/library'),
      );
      tell(context, 'Deleted ${s.name}.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  List<String> _names(String list) => [
    for (final v in ref.watch(lookupProvider(list)).value ?? const <Object>[])
      switch (v) {
        GenreOut(:final name) => name,
        LookupOut(:final name) => name,
        DiceMaterialOut(:final name) => name,
        _ => '$v',
      },
  ];

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(currentUserProvider).value?.role == 'admin';
    final books = ref.watch(coverChoicesProvider(s.id)).value ?? const <BookOut>[];
    final coverBook = _f['cover_book_id'] as String?;
    final empty = s.bookCount == 0 && s.childCount == 0;
    return AlertDialog(
      key: const Key('system-editor'),
      title: Text('Edit ${s.name}'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          // Room above the first field for its floating label.
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if ((ref.watch(metadataSourcesProvider((kind: 'systems', id: s.id))).value ??
                      const <MetadataSource>[])
                  .isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    key: const Key('fetch-metadata'),
                    onPressed: _fetch,
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: const Text('Fetch metadata…'),
                  ),
                ),
              TextValueField(
                label: 'Name',
                value: '${_f['name'] ?? ''}',
                onChanged: (v) => _set('name', v),
              ),
              TextValueField(
                label: 'Description',
                value: '${_f['description'] ?? ''}',
                lines: 6,
                onChanged: (v) => _set('description', v),
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: SuggestField(
                      label: 'System family',
                      value: '${_f['system_family'] ?? ''}',
                      suggestions: _names('system-families'),
                      onChanged: (v) => _set('system_family', v),
                    ),
                  ),
                  Expanded(
                    child: SuggestField(
                      label: 'Parent system',
                      value: '${_f['parent_system'] ?? ''}',
                      suggestions: _names('parent-systems'),
                      onChanged: (v) => _set('parent_system', v),
                    ),
                  ),
                ],
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: TextValueField(
                      label: 'Edition',
                      value: '${_f['edition'] ?? ''}',
                      onChanged: (v) => _set('edition', v),
                    ),
                  ),
                  Expanded(
                    child: SuggestField(
                      label: 'License',
                      value: '${_f['license'] ?? ''}',
                      suggestions: _names('licenses'),
                      onChanged: (v) => _set('license', v),
                    ),
                  ),
                  TextValueField(
                    label: 'Year',
                    value: _year,
                    digits: true,
                    width: 110,
                    onChanged: (v) => setState(() => _year = v),
                  ),
                ],
              ),
              ChipsInput(
                label: 'Genres',
                values: [...(_f['genres'] as List).cast<String>()],
                suggestions: _names('genres'),
                onChanged: (v) => _set('genres', v),
              ),
              ChipsInput(
                label: 'Tags',
                values: [...(_f['tags'] as List).cast<String>()],
                suggestions: ref.watch(systemTagsProvider).value ?? const [],
                check: tagProblem,
                onChanged: (v) => _set('tags', v),
              ),
              ChipsInput(
                label: 'Dice and materials',
                values: [...(_f['dice_materials'] as List).cast<String>()],
                suggestions: _names('dice-materials'),
                onChanged: (v) => _set('dice_materials', v),
              ),
              LinksEditor(
                key: ValueKey('Publishers-$_merges'),
                label: 'Publishers',
                nameLabel: 'Name',
                links: _publishers,
                onChanged: (v) => setState(() => _publishers = v),
              ),
              LinksEditor(
                key: ValueKey('Links-$_merges'),
                label: 'Links',
                links: _links,
                onChanged: (v) => setState(() => _links = v),
              ),
              LinksEditor(
                key: ValueKey('Character builders-$_merges'),
                label: 'Character builders',
                links: _builders,
                onChanged: (v) => setState(() => _builders = v),
              ),
              const FieldLabel('Cover'),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      key: const Key('field-cover-book'),
                      initialValue: books.any((b) => b.id == coverBook) ? coverBook : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: "A book's cover", isDense: true),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Chosen by Grimoire')),
                        for (final b in books) DropdownMenuItem(value: b.id, child: Text(b.title)),
                      ],
                      onChanged: (v) => _set('cover_book_id', v),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('system-cover-upload'),
                    onPressed: () => _cover(remove: false),
                    icon: const Icon(Icons.image_outlined, size: 16),
                    label: const Text('Upload a cover…'),
                  ),
                  if (s.hasCover)
                    TextButton(
                      key: const Key('system-cover-remove'),
                      onPressed: () => _cover(remove: true),
                      child: const Text('Remove uploaded cover'),
                    ),
                ],
              ),
              SwitchListTile(
                key: const Key('field-explicit'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Explicit content'),
                value: _f['is_explicit'] == true,
                onChanged: (v) => _set('is_explicit', v),
              ),
              if (admin)
                AccessLevelField(
                  value: (_f['access_level'] as String?) ?? '',
                  onChanged: (v) => _set('access_level', v ?? ''),
                ),
              CodexPanel(
                kind: 'systems',
                id: s.id,
                codexId: s.codexId,
                onLinkChanged: () => refreshSystem(ref, s.id),
              ),
              if (empty) ...[
                const Divider(),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'This system holds no books and no other systems.',
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('system-delete'),
                      style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
                      onPressed: _delete,
                      child: const Text('Delete system'),
                    ),
                  ],
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  key: const Key('editor-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('editor-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

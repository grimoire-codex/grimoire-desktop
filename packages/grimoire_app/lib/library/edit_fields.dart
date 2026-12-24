import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../settings/catalogue_sections.dart' show lookupProvider;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import 'edit_drafts.dart';
import 'library_providers.dart';
import 'metadata_fields.dart';

/// The tags in use on [type] (`book`, `system`), to suggest.
final tagsInUseProvider = FutureProvider.autoDispose.family<List<String>, String>((
  ref,
  type,
) async {
  final client = ref.watch(activeClientProvider)!;
  return [for (final t in await client.tagsInUse(type)) t.display];
});

List<String> _names(WidgetRef ref, String list) => [
  for (final v in ref.watch(lookupProvider(list)).value ?? const <Object>[])
    switch (v) {
      GenreOut(:final name) => name,
      LookupOut(:final name) => name,
      DiceMaterialOut(:final name) => name,
      _ => '$v',
    },
];

/// A book's fields, editing [draft]; [onChanged] after each change.
class BookFields extends ConsumerWidget {
  const BookFields({super.key, required this.draft, required this.onChanged});

  final BookDraft draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = draft;
    final b = d.book;
    final admin = ref.watch(currentUserProvider).value?.role == 'admin';
    void set(String key, Object? value) {
      d.f[key] = value;
      onChanged();
    }

    void text(void Function() change) {
      change();
      onChanged();
    }

    final facets = b.gameSystem == null
        ? null
        : ref.watch(shelfFacetsProvider(b.gameSystem!.id)).value;
    final categories = orderCategories({
      ...(b.gameType == 'wargame' ? wargameCategoryOrder : ttrpgCategoryOrder),
      ...?facets?.categories,
    }, b.gameType);
    final category = '${d.f['category'] ?? 'core'}';
    Widget pair(Widget a, Widget c) => Row(
      spacing: 12,
      children: [
        Expanded(child: a),
        Expanded(child: c),
      ],
    );
    return KeyedSubtree(
      // Built again when values arrive from elsewhere (a fetch, apply to all).
      key: ValueKey('book-fields-${b.id}-${d.merges}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextValueField(
            label: 'Title',
            value: '${d.f['title'] ?? ''}',
            onChanged: (v) => set('title', v),
          ),
          TextValueField(
            label: 'Description',
            value: '${d.f['description'] ?? ''}',
            lines: 6,
            onChanged: (v) => set('description', v),
          ),
          if (d.otherCategory || !categories.contains(category))
            TextValueField(label: 'Category', value: category, onChanged: (v) => set('category', v))
          else
            DropdownButtonFormField<String>(
              key: const Key('field-category'),
              initialValue: category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category', isDense: true),
              items: [
                for (final c in categories)
                  DropdownMenuItem(value: c, child: Text(shelfCategoryLabel(c))),
                const DropdownMenuItem(value: '', child: Text('Another…')),
              ],
              onChanged: (v) => v == '' ? text(() => d.otherCategory = true) : set('category', v),
            ),
          ChipsInput(
            label: 'Genres',
            values: [...(d.f['genres'] as List).cast<String>()],
            suggestions: _names(ref, 'genres'),
            onChanged: (v) => set('genres', v),
          ),
          ChipsInput(
            label: 'Tags',
            values: [...(d.f['tags'] as List).cast<String>()],
            suggestions: ref.watch(tagsInUseProvider('book')).value ?? const [],
            check: tagProblem,
            onChanged: (v) => set('tags', v),
          ),
          pair(
            TextValueField(
              label: 'Authors',
              value: d.authors,
              onChanged: (v) => text(() => d.authors = v),
            ),
            TextValueField(
              label: 'Artists',
              value: d.artists,
              onChanged: (v) => text(() => d.artists = v),
            ),
          ),
          pair(
            TextValueField(
              label: 'Publisher',
              value: '${d.f['publisher'] ?? ''}',
              onChanged: (v) => set('publisher', v),
            ),
            SuggestField(
              label: 'License',
              value: '${d.f['license'] ?? ''}',
              suggestions: _names(ref, 'licenses'),
              onChanged: (v) => set('license', v),
            ),
          ),
          pair(
            TextValueField(
              label: 'ISBN',
              value: '${d.f['isbn'] ?? ''}',
              onChanged: (v) => set('isbn', v),
            ),
            TextValueField(
              label: 'Product code',
              value: '${d.f['product_code'] ?? ''}',
              onChanged: (v) => set('product_code', v),
            ),
          ),
          pair(
            TextValueField(
              label: 'Version',
              value: '${d.f['version'] ?? ''}',
              onChanged: (v) => set('version', v),
            ),
            TextValueField(
              label: 'Language',
              value: '${d.f['language'] ?? ''}',
              onChanged: (v) => set('language', v),
            ),
          ),
          Row(
            spacing: 12,
            children: [
              TextValueField(
                label: 'Year',
                value: d.year,
                digits: true,
                width: 110,
                onChanged: (v) => text(() => d.year = v),
              ),
              TextValueField(
                label: 'Month',
                value: d.month,
                digits: true,
                width: 90,
                onChanged: (v) => text(() => d.month = v),
              ),
              TextValueField(
                label: 'Day',
                value: d.day,
                digits: true,
                width: 90,
                onChanged: (v) => text(() => d.day = v),
              ),
            ],
          ),
          LinksEditor(label: 'Links', links: d.links, onChanged: (v) => text(() => d.links = v)),
          SwitchListTile(
            key: const Key('field-explicit'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Explicit content'),
            subtitle: const Text('Hidden from anyone who does not see explicit content.'),
            value: d.f['is_explicit'] == true,
            onChanged: (v) => set('is_explicit', v),
          ),
          if (admin)
            AccessLevelField(
              value: d.f['access_level'] as String?,
              allowInherit: true,
              effective: b.effectiveAccessLevel,
              onChanged: (v) => set('access_level', v),
            ),
        ],
      ),
    );
  }
}

/// A system's fields, editing [draft]; [onChanged] after each change.
/// [coverChoices] are its books, for the cover; none leaves that out.
class SystemFields extends ConsumerWidget {
  const SystemFields({super.key, required this.draft, required this.onChanged, this.coverChoices});

  final SystemDraft draft;
  final VoidCallback onChanged;
  final List<BookOut>? coverChoices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = draft;
    final admin = ref.watch(currentUserProvider).value?.role == 'admin';
    void set(String key, Object? value) {
      d.f[key] = value;
      onChanged();
    }

    void text(void Function() change) {
      change();
      onChanged();
    }

    final books = coverChoices;
    final coverBook = d.f['cover_book_id'] as String?;
    return KeyedSubtree(
      key: ValueKey('system-fields-${d.system.id}-${d.merges}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextValueField(
            label: 'Name',
            value: '${d.f['name'] ?? ''}',
            onChanged: (v) => set('name', v),
          ),
          TextValueField(
            label: 'Description',
            value: '${d.f['description'] ?? ''}',
            lines: 6,
            onChanged: (v) => set('description', v),
          ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: SuggestField(
                  label: 'System family',
                  value: '${d.f['system_family'] ?? ''}',
                  suggestions: _names(ref, 'system-families'),
                  onChanged: (v) => set('system_family', v),
                ),
              ),
              Expanded(
                child: SuggestField(
                  label: 'Parent system',
                  value: '${d.f['parent_system'] ?? ''}',
                  suggestions: _names(ref, 'parent-systems'),
                  onChanged: (v) => set('parent_system', v),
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
                  value: '${d.f['edition'] ?? ''}',
                  onChanged: (v) => set('edition', v),
                ),
              ),
              Expanded(
                child: SuggestField(
                  label: 'License',
                  value: '${d.f['license'] ?? ''}',
                  suggestions: _names(ref, 'licenses'),
                  onChanged: (v) => set('license', v),
                ),
              ),
              TextValueField(
                label: 'Year',
                value: d.year,
                digits: true,
                width: 110,
                onChanged: (v) => text(() => d.year = v),
              ),
            ],
          ),
          ChipsInput(
            label: 'Genres',
            values: [...(d.f['genres'] as List).cast<String>()],
            suggestions: _names(ref, 'genres'),
            onChanged: (v) => set('genres', v),
          ),
          ChipsInput(
            label: 'Tags',
            values: [...(d.f['tags'] as List).cast<String>()],
            suggestions: ref.watch(tagsInUseProvider('system')).value ?? const [],
            check: tagProblem,
            onChanged: (v) => set('tags', v),
          ),
          ChipsInput(
            label: 'Dice and materials',
            values: [...(d.f['dice_materials'] as List).cast<String>()],
            suggestions: _names(ref, 'dice-materials'),
            onChanged: (v) => set('dice_materials', v),
          ),
          LinksEditor(
            label: 'Publishers',
            nameLabel: 'Name',
            links: d.publishers,
            onChanged: (v) => text(() => d.publishers = v),
          ),
          LinksEditor(label: 'Links', links: d.links, onChanged: (v) => text(() => d.links = v)),
          LinksEditor(
            label: 'Character builders',
            links: d.builders,
            onChanged: (v) => text(() => d.builders = v),
          ),
          if (books != null)
            DropdownButtonFormField<String?>(
              key: const Key('field-cover-book'),
              initialValue: books.any((b) => b.id == coverBook) ? coverBook : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: "A book's cover", isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('Chosen by Grimoire')),
                for (final b in books) DropdownMenuItem(value: b.id, child: Text(b.title)),
              ],
              onChanged: (v) => set('cover_book_id', v),
            ),
          SwitchListTile(
            key: const Key('field-explicit'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Explicit content'),
            value: d.f['is_explicit'] == true,
            onChanged: (v) => set('is_explicit', v),
          ),
          if (admin)
            AccessLevelField(
              value: (d.f['access_level'] as String?) ?? '',
              onChanged: (v) => set('access_level', v ?? ''),
            ),
        ],
      ),
    );
  }
}

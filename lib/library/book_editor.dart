import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/catalogue_sections.dart' show lookupProvider;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'book_versions.dart';
import 'codex_panel.dart';
import 'metadata_fetch_dialog.dart';
import 'library_providers.dart';
import 'metadata_fields.dart';
import 'system_filters.dart' show tell;

/// The tags in use on books, to suggest.
final bookTagsProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final client = ref.watch(activeClientProvider)!;
  return [for (final t in await client.tagsInUse('book')) t.display];
});

/// Everything shown after a book's metadata changes: the book, its shelf.
void refreshBook(WidgetRef ref, String bookId) {
  ref.invalidate(bookProvider(bookId));
  ref.invalidate(shelfGroupsProvider);
  ref.invalidate(shelfPageProvider);
  ref.invalidate(shelfSearchProvider);
  ref.invalidate(shelfFacetsProvider);
}

/// Opens a book's editor; true once something was saved.
Future<bool> editBook(BuildContext context, String bookId) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => BookEditorDialog(bookId: bookId),
    ) ==
    true;

/// A book's metadata, edited and saved together (only what changed is sent),
/// and its cover, changed at once. GMs and admins; who can see it is an
/// admin's. Mirrors the web's BookEditor.
class BookEditorDialog extends ConsumerWidget {
  const BookEditorDialog({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId));
    return AsyncBody(
      value: book,
      onRetry: () => ref.invalidate(bookProvider(bookId)),
      data: (b) => _BookForm(key: ValueKey(b.id), book: b),
    );
  }
}

class _BookForm extends ConsumerStatefulWidget {
  const _BookForm({super.key, required this.book});

  final BookDetail book;

  @override
  ConsumerState<_BookForm> createState() => _BookFormState();
}

class _BookFormState extends ConsumerState<_BookForm> {
  late final Map<String, Object?> _original = bookEditFields(widget.book);
  late final Map<String, Object?> _f = {..._original};
  late String _year = widget.book.year?.toString() ?? '';
  late String _month = widget.book.month?.toString() ?? '';
  late String _day = widget.book.day?.toString() ?? '';
  late String _authors = widget.book.authors.join(', ');
  late String _artists = widget.book.artists.join(', ');
  late List<EditLink> _links = [for (final l in widget.book.urls) (label: l.label, url: l.url)];
  late bool _otherCategory = false;
  String? _error;
  bool _saving = false;
  int _coverVersion = 0;

  /// Bumped when fetched values arrive, so the link rows show them.
  int _merges = 0;

  /// Takes in fields a fetch already saved: they are saved, so not changes.
  void _merge(Map<String, Object?> saved) {
    setState(() {
      for (final MapEntry(:key, :value) in saved.entries) {
        _original[key] = value;
        _f[key] = value;
      }
      if (saved.containsKey('year')) _year = '${saved['year'] ?? ''}';
      if (saved.containsKey('month')) _month = '${saved['month'] ?? ''}';
      if (saved.containsKey('day')) _day = '${saved['day'] ?? ''}';
      if (saved['authors'] is List) _authors = (saved['authors']! as List).join(', ');
      if (saved['artists'] is List) _artists = (saved['artists']! as List).join(', ');
      if (saved['urls'] is List) {
        _links = [
          for (final l in (saved['urls']! as List).whereType<Map>())
            (label: '${l['label'] ?? ''}', url: '${l['url'] ?? ''}'),
        ];
      }
      _merges++;
    });
    refreshBook(ref, b.id);
  }

  Future<void> _fetch() async {
    final saved = await fetchMetadata(context, kind: 'books', id: b.id, query: b.title);
    if (saved != null && mounted) _merge(saved);
  }

  BookDetail get b => widget.book;

  void _set(String key, Object? value) => setState(() => _f[key] = value);

  Map<String, Object?> _edited() {
    final date = parseDate(_year, _month, _day);
    return {
      ..._f,
      'category': slugify('${_f['category'] ?? ''}').isEmpty
          ? 'core'
          : slugify('${_f['category']}'),
      'authors': splitCsv(_authors),
      'artists': splitCsv(_artists),
      'urls': cleanLinks(_links),
      'year': date.year,
      'month': date.month,
      'day': date.day,
    };
  }

  Future<void> _save() async {
    final problem = dateProblem(_year, _month, _day);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final admin = ref.read(currentUserProvider).value?.role == 'admin';
    final changes = fieldChanges(_original, _edited(), admin: admin, book: true);
    if (changes.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(activeClientProvider)!.updateBook(b.id, changes);
      refreshBook(ref, b.id);
      if (!mounted) return;
      Navigator.pop(context, true);
      tell(context, 'Saved ${changes['title'] ?? b.title}.');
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
        await client.removeBookCover(b.id);
      } else {
        final image = await ref.read(imagePickerProvider)();
        if (image == null) return;
        await client.uploadBookCover(b.id, image);
      }
      refreshBook(ref, b.id);
      if (mounted) setState(() => _coverVersion++);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(currentUserProvider).value?.role == 'admin';
    final library = ref.watch(activeLibraryProvider);
    final facets = b.gameSystem == null
        ? null
        : ref.watch(shelfFacetsProvider(b.gameSystem!.id)).value;
    final known = {
      ...(b.gameType == 'wargame' ? wargameCategoryOrder : ttrpgCategoryOrder),
      ...?facets?.categories,
    };
    final categories = orderCategories(known, b.gameType);
    final category = '${_f['category'] ?? 'core'}';
    final genres = [
      for (final g in ref.watch(lookupProvider('genres')).value ?? const <Object>[])
        if (g is GenreOut) g.name,
    ];
    final licenses = [
      for (final l in ref.watch(lookupProvider('licenses')).value ?? const <Object>[])
        if (l is LookupOut) l.name,
    ];
    final tags = ref.watch(bookTagsProvider).value ?? const <String>[];
    final cover = b.hasThumbnail == false
        ? null
        : library?.bookCover(b.id, version: '${b.coverVersion}-$_coverVersion');
    return AlertDialog(
      key: const Key('book-editor'),
      title: Text('Edit ${b.title}'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          // Room above the first field for its floating label.
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 140,
                    height: 196,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: GrimoireColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: cover == null
                        ? const _NoCover()
                        : Image(
                            image: cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const _NoCover(),
                          ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('cover-upload'),
                    onPressed: () => _cover(remove: false),
                    icon: const Icon(Icons.image_outlined, size: 16),
                    label: const Text('New cover…'),
                  ),
                  if (b.hasCustomCover)
                    TextButton(
                      key: const Key('cover-remove'),
                      onPressed: () => _cover(remove: true),
                      child: const Text('Use the first page'),
                    ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if ((ref.watch(metadataSourcesProvider((kind: 'books', id: b.id))).value ??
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
                      label: 'Title',
                      value: '${_f['title'] ?? ''}',
                      onChanged: (v) => _set('title', v),
                    ),
                    TextValueField(
                      label: 'Description',
                      value: '${_f['description'] ?? ''}',
                      lines: 6,
                      onChanged: (v) => _set('description', v),
                    ),
                    if (_otherCategory || !categories.contains(category))
                      TextValueField(
                        label: 'Category',
                        value: category,
                        onChanged: (v) => _set('category', v),
                      )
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
                        onChanged: (v) {
                          if (v == '') {
                            setState(() => _otherCategory = true);
                          } else {
                            _set('category', v);
                          }
                        },
                      ),
                    ChipsInput(
                      label: 'Genres',
                      values: [...(_f['genres'] as List).cast<String>()],
                      suggestions: genres,
                      onChanged: (v) => _set('genres', v),
                    ),
                    ChipsInput(
                      label: 'Tags',
                      values: [...(_f['tags'] as List).cast<String>()],
                      suggestions: tags,
                      check: tagProblem,
                      onChanged: (v) => _set('tags', v),
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextValueField(
                            label: 'Authors',
                            value: _authors,
                            onChanged: (v) => setState(() => _authors = v),
                          ),
                        ),
                        Expanded(
                          child: TextValueField(
                            label: 'Artists',
                            value: _artists,
                            onChanged: (v) => setState(() => _artists = v),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextValueField(
                            label: 'Publisher',
                            value: '${_f['publisher'] ?? ''}',
                            onChanged: (v) => _set('publisher', v),
                          ),
                        ),
                        Expanded(
                          child: SuggestField(
                            label: 'License',
                            value: '${_f['license'] ?? ''}',
                            suggestions: licenses,
                            onChanged: (v) => _set('license', v),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextValueField(
                            label: 'ISBN',
                            value: '${_f['isbn'] ?? ''}',
                            onChanged: (v) => _set('isbn', v),
                          ),
                        ),
                        Expanded(
                          child: TextValueField(
                            label: 'Product code',
                            value: '${_f['product_code'] ?? ''}',
                            onChanged: (v) => _set('product_code', v),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextValueField(
                            label: 'Version',
                            value: '${_f['version'] ?? ''}',
                            onChanged: (v) => _set('version', v),
                          ),
                        ),
                        Expanded(
                          child: TextValueField(
                            label: 'Language',
                            value: '${_f['language'] ?? ''}',
                            onChanged: (v) => _set('language', v),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        TextValueField(
                          label: 'Year',
                          value: _year,
                          digits: true,
                          width: 110,
                          onChanged: (v) => setState(() => _year = v),
                        ),
                        TextValueField(
                          label: 'Month',
                          value: _month,
                          digits: true,
                          width: 90,
                          onChanged: (v) => setState(() => _month = v),
                        ),
                        TextValueField(
                          label: 'Day',
                          value: _day,
                          digits: true,
                          width: 90,
                          onChanged: (v) => setState(() => _day = v),
                        ),
                      ],
                    ),
                    LinksEditor(
                      key: ValueKey('links-$_merges'),
                      label: 'Links',
                      links: _links,
                      onChanged: (v) => setState(() => _links = v),
                    ),
                    SwitchListTile(
                      key: const Key('field-explicit'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Explicit content'),
                      subtitle: const Text('Hidden from anyone who does not see explicit content.'),
                      value: _f['is_explicit'] == true,
                      onChanged: (v) => _set('is_explicit', v),
                    ),
                    if (admin)
                      AccessLevelField(
                        value: _f['access_level'] as String?,
                        allowInherit: true,
                        effective: b.effectiveAccessLevel,
                        onChanged: (v) => _set('access_level', v),
                      ),
                    if (admin && b.variants.isNotEmpty) ...[
                      const Divider(),
                      BookVersionsSection(book: b),
                    ],
                    const Divider(),
                    AlsoShownInSection(book: b),
                    CodexPanel(
                      kind: 'books',
                      id: b.id,
                      codexId: b.codexId,
                      onLinkChanged: () => refreshBook(ref, b.id),
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        key: const Key('editor-error'),
                        style: const TextStyle(color: GrimoireColors.danger),
                      ),
                  ],
                ),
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

class _NoCover extends StatelessWidget {
  const _NoCover();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: GrimoireColors.bgDeep,
    child: Center(child: Icon(Icons.menu_book_outlined, color: GrimoireColors.textMuted)),
  );
}

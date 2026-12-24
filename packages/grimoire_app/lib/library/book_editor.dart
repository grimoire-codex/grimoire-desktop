import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'book_versions.dart';
import 'codex_panel.dart';
import 'metadata_fetch_dialog.dart';
import 'edit_drafts.dart';
import 'edit_fields.dart';
import 'library_providers.dart';
import 'system_filters.dart' show tell;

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
  late final _draft = BookDraft(widget.book);
  String? _error;
  bool _saving = false;
  int _coverVersion = 0;

  BookDetail get b => widget.book;

  @override
  void didUpdateWidget(_BookForm old) {
    super.didUpdateWidget(old);
    // A fresh copy (after a cover or version change) keeps what is being edited.
    _draft.book = widget.book;
  }

  Future<void> _fetch() async {
    final saved = await fetchMetadata(context, kind: 'books', id: b.id, query: b.title);
    if (saved == null || !mounted) return;
    setState(() => _draft.merge(saved));
    refreshBook(ref, b.id);
  }

  Future<void> _save() async {
    final problem = _draft.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final admin = ref.read(currentUserProvider).value?.role == 'admin';
    final changes = _draft.changes(admin: admin);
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
    final cover = b.hasThumbnail == false
        ? null
        : library?.bookCover(b.id, version: '${b.coverVersion}-$_coverVersion');
    final canFetch =
        (ref.watch(metadataSourcesProvider((kind: 'books', id: b.id))).value ??
                const <MetadataSource>[])
            .isNotEmpty;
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
                    if (canFetch)
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          key: const Key('fetch-metadata'),
                          onPressed: _fetch,
                          icon: const Icon(Icons.cloud_download_outlined, size: 16),
                          label: const Text('Fetch metadata…'),
                        ),
                      ),
                    BookFields(draft: _draft, onChanged: () => setState(() {})),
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

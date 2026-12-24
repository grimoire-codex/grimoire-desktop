import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../library/browse_providers.dart' show onServerProvider;
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

// Bookmarks: pages of a book kept on the server, shared with the web reader.
// A folder on this computer keeps none, and its reader leaves them out.

/// The signed-in user's bookmarks in one book, by page.
class Bookmarks extends AsyncNotifier<List<BookmarkOut>> {
  Bookmarks(this.bookId);

  final String bookId;

  @override
  Future<List<BookmarkOut>> build() async {
    final client = ref.watch(onServerProvider) ? ref.watch(activeClientProvider) : null;
    if (client == null) return const [];
    return _sorted(await client.bookmarks(bookId));
  }

  static List<BookmarkOut> _sorted(List<BookmarkOut> marks) =>
      [...marks]..sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

  /// Makes one change and reads the list again; a readable error, or null.
  Future<String?> _change(Future<void> Function(GrimoireClient client) call) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return null;
    try {
      await call(client);
      final marks = _sorted(await client.bookmarks(bookId));
      if (ref.mounted) state = AsyncData(marks);
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }

  Future<String?> add(int page) => _change((c) => c.addBookmark(bookId, page));

  Future<String?> rename(String id, String label) => _change((c) => c.renameBookmark(id, label));

  Future<String?> remove(String id) => _change((c) => c.deleteBookmark(id));
}

final bookmarksProvider = AsyncNotifierProvider.autoDispose
    .family<Bookmarks, List<BookmarkOut>, String>(Bookmarks.new);

String bookmarkTitle(BookmarkOut mark) {
  final label = mark.label?.trim() ?? '';
  return label.isEmpty ? 'Page ${mark.pageNumber}' : label;
}

/// A book's bookmarks, with adding the open page at the top.
class BookmarkList extends ConsumerWidget {
  const BookmarkList({
    super.key,
    required this.bookId,
    required this.currentPage,
    required this.onSelect,
  });

  final String bookId;
  final int currentPage;
  final ValueChanged<int> onSelect;

  Future<void> _tell(BuildContext context, Future<String?> change) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await change;
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, BookmarkOut mark) async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(label: mark.label ?? ''),
    );
    if (label == null || !context.mounted) return;
    await _tell(context, ref.read(bookmarksProvider(bookId).notifier).rename(mark.id, label));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marks = ref.watch(bookmarksProvider(bookId));
    final change = ref.read(bookmarksProvider(bookId).notifier);
    final marked = marks.value?.any((m) => m.pageNumber == currentPage) ?? false;
    return Column(
      children: [
        ListTile(
          key: const Key('bookmark-add'),
          dense: true,
          enabled: !marked,
          leading: Icon(marked ? Icons.bookmark : Icons.bookmark_add_outlined, size: 20),
          title: Text(marked ? 'Page $currentPage is bookmarked' : 'Bookmark page $currentPage'),
          onTap: () => _tell(context, change.add(currentPage)),
        ),
        const Divider(height: 1),
        Expanded(
          child: AsyncBody(
            value: marks,
            onRetry: () => ref.invalidate(bookmarksProvider(bookId)),
            data: (list) => list.isEmpty
                ? const Center(
                    child: Text(
                      'No bookmarks yet.',
                      style: TextStyle(color: GrimoireColors.textMuted),
                    ),
                  )
                : ListView(
                    children: [
                      for (final m in list)
                        ListTile(
                          key: Key('bookmark-${m.id}'),
                          dense: true,
                          contentPadding: const EdgeInsets.only(left: 16, right: 4),
                          title: Text(
                            bookmarkTitle(m),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: (m.label?.trim() ?? '').isEmpty
                              ? null
                              : Text('Page ${m.pageNumber}'),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Bookmark actions',
                            icon: const Icon(Icons.more_vert, size: 18),
                            onSelected: (v) => switch (v) {
                              'rename' => _rename(context, ref, m),
                              _ => _tell(context, change.remove(m.id)),
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'rename', child: Text('Rename')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                          onTap: () => onSelect(m.pageNumber),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.label});

  final String label;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _label = TextEditingController(text: widget.label);

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_label.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename bookmark'),
    content: TextField(
      key: const Key('bookmark-label'),
      controller: _label,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Label'),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(key: const Key('bookmark-save'), onPressed: _done, child: const Text('Rename')),
    ],
  );
}

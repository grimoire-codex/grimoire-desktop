import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart' show uiSettingsProvider;
import '../media/add_to_campaign.dart';
import '../share/share_links.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/save_file.dart';
import 'book_editor.dart';
import 'browse_providers.dart';
import 'library_providers.dart';
import 'reading.dart';
import 'system_filters.dart' show tell;
import '../offline/offline_button.dart';
import '../offline/offline_items.dart';

enum _Action {
  details,
  edit,
  favorite,
  campaign,
  download,
  offline,
  share,
  versions,
  reset,
  reocr,
  rescan,
}

/// Opens a book's menu at [position]: its details, favorite, adding it to a
/// campaign, downloading it or one of its versions, a share link, starting it over, and, for
/// GMs and admins, reading it again. Mirrors the web's BookActionsMenu.
Future<void> showBookMenu(
  BuildContext context,
  WidgetRef ref,
  BookOut book,
  RelativeRect position,
) async {
  final onServer = ref.read(onServerProvider);
  final role = ref.read(currentUserProvider).value?.role;
  final guest = ref.read(isGuestProvider);
  final hideCampaigns = ref.read(uiSettingsProvider).value?.hideCampaigns == true;
  final favorite = ref.read(favoritesProvider).value?.contains('book:${book.id}') ?? false;
  final started = ref.read(readingProvider).pages.containsKey(book.id);
  final editor = onServer && (role == 'admin' || role == 'gm');
  final share = ref.read(canShareProvider);
  final kept = ref.read(offlineItemProvider((type: 'book', id: book.id)));
  final pdf = book.mimeType == null || book.mimeType == 'application/pdf';
  final processed = book.indexed == true || book.indexFailed == true;

  PopupMenuItem<_Action> item(_Action a, IconData icon, String text) => PopupMenuItem(
    key: Key('book-action-${a.name}'),
    value: a,
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 12),
        Flexible(child: Text(text)),
      ],
    ),
  );

  final picked = await showMenu<_Action>(
    context: context,
    position: position,
    items: [
      item(_Action.details, Icons.info_outline, 'View details'),
      if (editor) item(_Action.edit, Icons.edit_outlined, 'Edit metadata…'),
      if (onServer)
        item(
          _Action.favorite,
          favorite ? Icons.favorite : Icons.favorite_border,
          favorite ? 'Remove from favorites' : 'Add to favorites',
        ),
      if (onServer && !guest && !hideCampaigns)
        item(_Action.campaign, Icons.playlist_add, 'Add to campaign…'),
      if (onServer) item(_Action.download, Icons.download_outlined, 'Download'),
      if (ref.read(canKeepOfflineProvider))
        item(_Action.offline, offlineIcon(kept), offlineLabel(kept)),
      if (share) item(_Action.share, Icons.share_outlined, 'Share link…'),
      if (book.variantCount > 0)
        item(_Action.versions, Icons.layers_outlined, 'Versions (${book.variantCount + 1})…'),
      if (started) item(_Action.reset, Icons.restart_alt, 'Reset reading progress'),
      if (editor && pdf && processed) ...[
        if (book.canReocr)
          item(_Action.reocr, Icons.document_scanner_outlined, 'Re-OCR…')
        else
          item(_Action.rescan, Icons.sync, 'Re-scan & re-index'),
      ],
    ],
  );
  if (picked == null || !context.mounted) return;
  final client = ref.read(activeClientProvider);
  switch (picked) {
    case _Action.details:
      await showDialog<void>(
        context: context,
        builder: (_) => BookDetailsDialog(bookId: book.id),
      );
    case _Action.edit:
      await editBook(context, book.id);
    case _Action.favorite:
      final error = await ref.read(favoritesProvider.notifier).toggle('book', book.id);
      if (error != null && context.mounted) tell(context, error);
    case _Action.campaign:
      await addToCampaign(
        context,
        type: 'book',
        id: book.id,
        name: book.title,
        userId: ref.read(currentUserProvider).value?.id,
      );
    case _Action.download:
      await downloadBook(context, ref, book.id, book.filename);
    case _Action.offline:
      toggleOffline(context, ref, type: 'book', id: book.id, title: book.title);
    case _Action.share:
      await showShareDialog(context, type: 'book', id: book.id, title: book.title);
    case _Action.versions:
      await showDialog<void>(
        context: context,
        builder: (_) => VersionsDialog(bookId: book.id),
      );
    case _Action.reset:
      ref.read(readingProvider.notifier).reset(book.id);
      tell(context, 'Progress reset. ${book.title} opens at its first page.');
    case _Action.reocr:
      await showDialog<void>(
        context: context,
        builder: (_) => ReocrDialog(book: book),
      );
    case _Action.rescan:
      try {
        await client!.rescanBook(book.id);
        if (context.mounted) tell(context, 'Re-scan queued for ${book.title}.');
      } on GrimoireException catch (e) {
        if (context.mounted) tell(context, 'Failed to queue the re-scan: ${describeError(e)}');
      }
  }
}

/// Saves book [id]'s file where the reader picks.
Future<void> downloadBook(BuildContext context, WidgetRef ref, String id, String filename) async {
  final client = ref.read(activeClientProvider);
  if (client == null) return;
  try {
    final saved = await ref.read(saveStreamProvider)(filename, () {
      tell(context, 'Downloading $filename…');
      return client.streamBookFile(id);
    });
    if (saved != null && context.mounted) tell(context, 'Saved to $saved');
  } on GrimoireException catch (e) {
    if (context.mounted) tell(context, describeError(e));
  } on FileSystemException catch (e) {
    if (context.mounted) tell(context, "Couldn't save the file: ${e.message}");
  }
}

/// The menu button on a book, opening [showBookMenu] beside itself.
class BookMenuButton extends ConsumerWidget {
  const BookMenuButton({super.key, required this.book, this.size = 18});

  final BookOut book;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    key: Key('book-menu-${book.id}'),
    tooltip: 'More actions',
    visualDensity: VisualDensity.compact,
    iconSize: size,
    style: IconButton.styleFrom(
      backgroundColor: GrimoireColors.bgDeep.withValues(alpha: 0.55),
      minimumSize: Size.square(size + 12),
      padding: EdgeInsets.zero,
    ),
    icon: const Icon(Icons.more_vert),
    onPressed: () {
      final box = context.findRenderObject()! as RenderBox;
      final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
      final at = box.localToGlobal(Offset(0, box.size.height), ancestor: overlay);
      showBookMenu(
        context,
        ref,
        book,
        RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size),
      );
    },
  );
}

/// The menu opened where the pointer is, for a right-click on a book.
void showBookMenuAt(BuildContext context, WidgetRef ref, BookOut book, Offset global) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final at = overlay.globalToLocal(global);
  showBookMenu(
    context,
    ref,
    book,
    RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size),
  );
}

/// Everything known about a book, as the web's details window shows it.
class BookDetailsDialog extends ConsumerWidget {
  const BookDetailsDialog({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId));
    final library = ref.watch(activeLibraryProvider);
    return AlertDialog(
      key: const Key('book-details'),
      title: Text(book.value?.title ?? 'Book'),
      content: SizedBox(
        width: 620,
        child: AsyncBody(
          value: book,
          onRetry: () => ref.invalidate(bookProvider(bookId)),
          data: (b) {
            final cover = b.hasThumbnail == false
                ? null
                : library?.bookCover(b.id, version: b.coverVersion);
            final published = [
              if (b.year != null) '${b.year}',
              if (b.month != null) b.month.toString().padLeft(2, '0'),
              if (b.day != null) b.day.toString().padLeft(2, '0'),
            ].join('-');
            final rows = <(String, String)>[
              if (b.category case final c? when c.isNotEmpty) ('Category', shelfCategoryLabel(c)),
              if (b.factions.isNotEmpty) ('Factions', b.factions.map((f) => f.name).join(', ')),
              if (b.authors.isNotEmpty) ('Authors', b.authors.join(', ')),
              if (b.artists.isNotEmpty) ('Artists', b.artists.join(', ')),
              if (b.publisher case final p? when p.isNotEmpty) ('Publisher', p),
              if (published.isNotEmpty) ('Published', published),
              if (b.genres.isNotEmpty) ('Genres', b.genres.join(', ')),
              if (b.license.isNotEmpty) ('License', b.license),
              if (b.isbn.isNotEmpty) ('ISBN', b.isbn),
              if (b.version.isNotEmpty) ('Version', b.version),
              if (b.language.isNotEmpty) ('Language', b.language),
              if (b.pageCount != null) ('Pages', '${b.pageCount}'),
              if (b.fileSize != null) ('Size', formatFileSize(b.fileSize)),
              if (_format(b) case final f?) ('Format', f),
              if (b.productCode.isNotEmpty) ('Product code', b.productCode),
              if (b.linkedSystems.isNotEmpty)
                ('Also on', b.linkedSystems.map((s) => s.name).join(', ')),
              if (b.relativePath case final p? when p.isNotEmpty) ('Path', p),
            ];
            return SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 150,
                      height: 210,
                      child: cover == null
                          ? const ColoredBox(
                              color: GrimoireColors.card,
                              child: Icon(
                                Icons.menu_book_outlined,
                                color: GrimoireColors.textMuted,
                              ),
                            )
                          : Image(
                              image: cover,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const ColoredBox(
                                color: GrimoireColors.card,
                                child: Icon(
                                  Icons.menu_book_outlined,
                                  color: GrimoireColors.textMuted,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (label, value) in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    label,
                                    style: const TextStyle(color: GrimoireColors.textMuted),
                                  ),
                                ),
                                Expanded(child: SelectableText(value, key: Key('detail-$label'))),
                              ],
                            ),
                          ),
                        if ((b.description ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            b.description!.trim(),
                            style: const TextStyle(color: GrimoireColors.textDim),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }

  /// The file's kind, from its extension or else its media type; null when neither says.
  static String? _format(BookDetail b) {
    final ext = b.filename.contains('.') ? b.filename.split('.').last.toUpperCase() : '';
    return ext.isNotEmpty ? ext : b.mimeType;
  }
}

/// A book's versions: each to open, or to download from a server.
class VersionsDialog extends ConsumerWidget {
  const VersionsDialog({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId));
    final onServer = ref.watch(onServerProvider);
    return AlertDialog(
      key: const Key('book-versions'),
      title: const Text('Versions'),
      content: SizedBox(
        width: 480,
        child: AsyncBody(
          value: book,
          onRetry: () => ref.invalidate(bookProvider(bookId)),
          data: (b) {
            final versions = versionOptions(
              id: b.id,
              filename: b.filename,
              mainId: b.variantMainId,
              mainKind: b.variantMainKind,
              mainLabel: b.variantMainLabel,
              mainFilename: b.variantMainFilename,
              variants: b.variants,
            );
            if (versions.isEmpty) return const Text('This book has no other versions.');
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final v in versions)
                  ListTile(
                    key: Key('version-${v.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(v.isMain ? Icons.star_outline : Icons.layers_outlined, size: 18),
                    title: Text(versionName(v)),
                    subtitle: versionFilename(v).isEmpty ? null : Text(versionFilename(v)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (v.id == b.id)
                          const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Text(
                              'This one',
                              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                            ),
                          ),
                        IconButton(
                          key: Key('version-open-${v.id}'),
                          tooltip: 'Open',
                          icon: const Icon(Icons.chrome_reader_mode_outlined, size: 18),
                          onPressed: () {
                            Navigator.pop(context);
                            context.push('/read/${Uri.encodeComponent(v.id)}');
                          },
                        ),
                        if (onServer)
                          IconButton(
                            key: Key('version-download-${v.id}'),
                            tooltip: 'Download',
                            icon: const Icon(Icons.download_outlined, size: 18),
                            onPressed: () => downloadBook(
                              context,
                              ref,
                              v.id,
                              v.filename.isEmpty ? '${b.title}.pdf' : v.filename,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

/// Re-reads a scanned book with OCR, at a resolution of the reader's choosing.
class ReocrDialog extends ConsumerStatefulWidget {
  const ReocrDialog({super.key, required this.book});

  final BookOut book;

  @override
  ConsumerState<ReocrDialog> createState() => _ReocrDialogState();
}

class _ReocrDialogState extends ConsumerState<ReocrDialog> {
  late final _dpi = TextEditingController(
    text: widget.book.ocrDpi == null ? '' : '${widget.book.ocrDpi}',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _dpi.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final text = _dpi.text.trim();
    final dpi = text.isEmpty ? null : int.tryParse(text);
    if (text.isNotEmpty && (dpi == null || dpi < 72 || dpi > 600)) {
      setState(() => _error = 'Use a resolution from 72 to 600, or leave it blank.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(activeClientProvider)!.reocrBook(widget.book.id, ocrDpi: dpi);
      if (!mounted) return;
      Navigator.pop(context);
      tell(context, 'Re-OCR queued for ${widget.book.title}.');
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Failed to queue the re-OCR: ${describeError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('reocr-dialog'),
    title: const Text('Re-OCR'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reads this scanned book again. Leave the resolution blank for the default, or '
            'raise it (300, say) for a sharper read. It runs in the background.',
            style: TextStyle(color: GrimoireColors.textDim),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reocr-dpi'),
            controller: _dpi,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'OCR resolution (DPI)',
              hintText: 'e.g. 300',
            ),
            onSubmitted: (_) => _run(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('reocr-run'),
        onPressed: _busy ? null : _run,
        child: Text(_busy ? 'Working…' : 'Run'),
      ),
    ],
  );
}

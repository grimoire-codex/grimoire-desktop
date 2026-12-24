import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/cover_tile.dart';
import 'library_prefs.dart';
import 'book_actions.dart';
import 'bulk.dart' show SelectMark;
import 'library_providers.dart';
import 'reading.dart';
import 'system_card.dart';

/// What a book's tile says under its title: its category (left out on a
/// shelf already split by category) and its pages.
String bookSubtitle(BookOut book, {bool showCategory = true}) => [
  if (showCategory && book.category != null && book.category!.isNotEmpty)
    shelfCategoryLabel(book.category!),
  if (book.pageCount != null) '${book.pageCount} pages',
].join(' · ');

void openBook(BuildContext context, BookOut book) =>
    context.push('/read/${Uri.encodeComponent(book.id)}');

/// A badge on a book row.
class BookBadgeChip extends StatelessWidget {
  const BookBadgeChip(this.badge, {super.key});

  final BookBadge badge;

  @override
  Widget build(BuildContext context) {
    final color = badge.warn ? GrimoireColors.warning : GrimoireColors.textDim;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(badge.text, style: TextStyle(fontSize: 11, color: color)),
    );
    return badge.tip == null ? chip : Tooltip(message: badge.tip!, child: chip);
  }
}

/// One book on a shelf, drawn as [mode] says: a cover with its heart, or a
/// row with everything its badges tell.
class BookTile extends ConsumerWidget {
  const BookTile({
    super.key,
    required this.book,
    this.mode = ViewMode.card,
    this.showCategory = true,
    this.selected,
    this.onSelect,
  });

  final BookOut book;
  final ViewMode mode;
  final bool showCategory;

  /// Whether it is picked, while picking; null otherwise.
  final bool? selected;

  /// Picks it or drops it, in place of opening it.
  final VoidCallback? onSelect;

  void _open(BuildContext context) => selected != null ? onSelect?.call() : openBook(context, book);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(activeLibraryProvider);
    final cover = book.hasThumbnail == false
        ? null
        : library?.bookCover(book.id, version: book.coverVersion);
    final badges = bookBadges(book, DateTime.now().toUtc());
    final progress = ref.watch(readingProvider.select((r) => r.progress(book.id, book.pageCount)));
    final page = ref.watch(readingProvider.select((r) => r.pages[book.id]));
    final tile = GestureDetector(
      onSecondaryTapDown: (d) => showBookMenuAt(context, ref, book, d.globalPosition),
      child: _tile(context, ref, cover, badges, progress, page),
    );
    return selected == null ? tile : SelectMark(selected: selected!, child: tile);
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    ImageProvider? cover,
    List<BookBadge> badges,
    double? progress,
    int? page,
  ) {
    if (mode != ViewMode.list) {
      // A card has room for one: the one that matters most.
      final first = badges
          .where((b) => b.text == 'New' || b.text == 'Missing' || b.text == '18+')
          .firstOrNull;
      return CoverTile(
        title: book.title,
        subtitle: bookSubtitle(book, showCategory: showCategory),
        image: cover,
        // While picking, the tick sits where the badge would.
        badge: mode == ViewMode.compact || selected != null ? null : first?.text,
        corner: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FavoriteHeart(type: 'book', id: book.id, size: mode == ViewMode.compact ? 14 : 18),
            BookMenuButton(book: book, size: mode == ViewMode.compact ? 14 : 18),
          ],
        ),
        progress: progress,
        onTap: () => _open(context),
      );
    }
    return Material(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 36,
                  height: 48,
                  child: cover == null
                      ? const ColoredBox(
                          color: GrimoireColors.panel,
                          child: Icon(
                            Icons.menu_book_outlined,
                            size: 18,
                            color: GrimoireColors.textMuted,
                          ),
                        )
                      : Image(
                          image: cover,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const ColoredBox(color: GrimoireColors.panel),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      [
                        bookSubtitle(book, showCategory: showCategory),
                        if (page != null && book.pageCount != null) 'p. $page / ${book.pageCount}',
                      ].where((t) => t.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                    if (progress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, right: 40),
                        child: LinearProgressIndicator(
                          key: const Key('reading-progress'),
                          value: progress,
                          minHeight: 2,
                          backgroundColor: GrimoireColors.bgDeep,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 4,
                  runSpacing: 4,
                  children: [for (final b in badges) BookBadgeChip(b)],
                ),
              ),
              FavoriteHeart(type: 'book', id: book.id, size: 16),
              BookMenuButton(book: book, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

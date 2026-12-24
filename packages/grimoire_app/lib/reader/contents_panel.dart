import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import 'bookmarks.dart';
import 'toc_panel.dart';

/// A book's outline and its bookmarks, whichever of the two it can have:
/// beside the pages in a window, in a sheet over them on a phone.
class ContentsPanel extends StatelessWidget {
  const ContentsPanel({
    super.key,
    required this.bookId,
    required this.toc,
    required this.bookmarks,
    required this.currentPage,
    required this.onSelect,
  });

  final String bookId;
  final List<TocEntry> toc;

  /// Whether the open library keeps bookmarks.
  final bool bookmarks;
  final int currentPage;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final outline = toc.isEmpty
        ? const Center(
            child: Text(
              'This book has no table of contents.',
              textAlign: TextAlign.center,
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          )
        : TocPanel(entries: toc, currentPage: currentPage, onSelect: onSelect);
    if (!bookmarks) return outline;
    return DefaultTabController(
      length: 2,
      // A book without an outline opens on its bookmarks.
      initialIndex: toc.isEmpty ? 1 : 0,
      child: Material(
        color: GrimoireColors.sidebar,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Contents', height: 40),
                Tab(text: 'Bookmarks', height: 40),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  outline,
                  BookmarkList(bookId: bookId, currentPage: currentPage, onSelect: onSelect),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

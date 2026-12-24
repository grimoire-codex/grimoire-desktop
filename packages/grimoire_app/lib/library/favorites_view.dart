import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'browse_providers.dart';
import 'item_tile.dart';
import 'library_prefs.dart';
import 'library_view.dart' show GridGeometry;
import '../widgets/compact.dart';

/// Everything favorited, as the server describes each, kept in step with the
/// hearts (a heart turned off here takes its item away).
final favoriteItemsProvider = FutureProvider.autoDispose<List<LibraryItem>>((ref) async {
  // Read again whenever a heart changes.
  ref.watch(favoritesProvider);
  final client = ref.watch(activeClientProvider)!;
  return [for (final j in await client.favoriteItems()) LibraryItem(j)];
});

/// What a person has favorited: tags as chips that open them, then each kind
/// of item in a section of its own, folded away when asked. Mirrors the web's
/// FavoritesView.
class FavoritesView extends ConsumerWidget {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(favoriteItemsProvider);
    final text = Theme.of(context).textTheme;
    return AsyncBody(
      value: items,
      onRetry: () => ref.invalidate(favoriteItemsProvider),
      data: (all) {
        final keep = ref.watch(favoritesProvider).value ?? const <String>{};
        // A heart just turned off goes at once, before the list is read again.
        final shown = [
          for (final i in all)
            if (keep.contains('${i.type}:${i.id}')) i,
        ];
        final tags = [
          for (final i in shown)
            if (i.type == 'tag') i,
        ];
        final folded = {
          ...((ref.watch(libraryPrefsProvider)['favoritesFolded'] as List?) ?? const []),
        };
        return CustomScrollView(
          key: const Key('favorites'),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 8),
              sliver: SliverToBoxAdapter(child: Text('Favorites', style: text.headlineSmall)),
            ),
            if (shown.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(pageInset(context)),
                  child: const Text(
                    'Nothing yet. Tap the heart on a system, book, map, token, track or tag to keep '
                    'it here.',
                    style: TextStyle(color: GrimoireColors.textMuted),
                  ),
                ),
              ),
            if (tags.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pageInset(context), 4, pageInset(context), 12),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in tags)
                        ActionChip(
                          key: Key('fav-tag-${t.id}'),
                          avatar: const Icon(Icons.sell_outlined, size: 16),
                          label: Text(t.title),
                          onPressed: () => context.go('/tags?tag=${Uri.encodeComponent(t.id)}'),
                        ),
                    ],
                  ),
                ),
              ),
            for (final MapEntry(key: kind, value: heading) in itemKinds.entries)
              if (shown.where((i) => i.type == kind).toList() case final list
                  when list.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _Heading(
                    key: Key('fav-section-$kind'),
                    text: heading,
                    count: list.length,
                    open: !folded.contains(kind),
                    onToggle: () => ref.read(libraryPrefsProvider.notifier).set('favoritesFolded', [
                      for (final k in folded)
                        if (k != kind) k,
                      if (!folded.contains(kind)) kind,
                    ]),
                  ),
                ),
                if (!folded.contains(kind))
                  SliverLayoutBuilder(
                    builder: (context, c) => SliverPadding(
                      padding: EdgeInsets.fromLTRB(pageInset(context), 6, pageInset(context), 16),
                      sliver: SliverGrid.builder(
                        gridDelegate: GridGeometry(ViewMode.card, c.crossAxisExtent - 56).delegate,
                        itemCount: list.length,
                        itemBuilder: (_, i) => LibraryItemTile(item: list[i]),
                      ),
                    ),
                  ),
              ],
          ],
        );
      },
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({
    super.key,
    required this.text,
    required this.count,
    required this.open,
    required this.onToggle,
  });

  final String text;
  final int count;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pageInset(context, wide: 20), 10, pageInset(context), 0),
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            Icon(open ? Icons.expand_more : Icons.chevron_right, size: 18),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Text('$count', style: const TextStyle(color: GrimoireColors.textMuted)),
          ],
        ),
      ),
    ),
  );
}

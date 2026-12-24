import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/cover_tile.dart';
import 'browse_providers.dart';
import 'bulk.dart' show SelectMark;
import 'library_prefs.dart';
import 'library_providers.dart';

/// A heart that favorites [type] [id] on a server's library; nothing on a
/// folder's, which keeps no favorites.
class FavoriteHeart extends ConsumerWidget {
  const FavoriteHeart({super.key, required this.type, required this.id, this.size = 18});

  final String type;
  final String id;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(onServerProvider)) return const SizedBox.shrink();
    final on = ref.watch(favoritesProvider).value?.contains('$type:$id') ?? false;
    return IconButton(
      key: Key('fav-$type-$id'),
      tooltip: on ? 'Remove from favorites' : 'Add to favorites',
      visualDensity: VisualDensity.compact,
      iconSize: size,
      style: IconButton.styleFrom(
        backgroundColor: GrimoireColors.bgDeep.withValues(alpha: 0.55),
        minimumSize: Size.square(size + 12),
        padding: EdgeInsets.zero,
      ),
      color: on ? GrimoireColors.danger : GrimoireColors.textDim,
      icon: Icon(on ? Icons.favorite : Icons.favorite_border),
      onPressed: () async {
        final error = await ref.read(favoritesProvider.notifier).toggle(type, id);
        if (error != null && context.mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(error)));
        }
      },
    );
  }
}

String systemSubtitle(SystemSummary system) {
  if (system.childCount > 0) {
    final books = system.collectionBookCount > 0 ? system.collectionBookCount : system.bookCount;
    return '${system.childCount} games · $books books';
  }
  return system.bookCount == 1 ? '1 book' : '${system.bookCount} books';
}

void openSystem(BuildContext context, SystemSummary system) =>
    context.go('/system/${Uri.encodeComponent(system.id)}');

/// One system in a grid or list, drawn as [mode] says.
class SystemCard extends ConsumerWidget {
  const SystemCard({
    super.key,
    required this.system,
    this.mode = ViewMode.card,
    this.selected,
    this.onSelect,
  });

  final SystemSummary system;
  final ViewMode mode;

  /// Whether it is picked, while picking; null otherwise.
  final bool? selected;

  /// Picks it or drops it, in place of opening it.
  final VoidCallback? onSelect;

  void _open(BuildContext context) =>
      selected != null ? onSelect?.call() : openSystem(context, system);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = _card(context, ref);
    return selected == null ? card : SelectMark(selected: selected!, child: card);
  }

  Widget _card(BuildContext context, WidgetRef ref) {
    final library = ref.watch(activeLibraryProvider);
    final cover = library?.systemCover(system);
    final label = containerLabel(system.containerKind);
    if (mode != ViewMode.list) {
      return CoverTile(
        title: system.name,
        subtitle: systemSubtitle(system),
        image: cover,
        badge: label.isEmpty || mode == ViewMode.compact || selected != null ? null : label,
        corner: FavoriteHeart(
          type: 'system',
          id: system.id,
          size: mode == ViewMode.compact ? 14 : 18,
        ),
        placeholderIcon: Icons.collections_bookmark_outlined,
        onTap: () => _open(context),
      );
    }
    final detail = [
      if (label.isNotEmpty) label,
      systemSubtitle(system),
      if (system.systemFamily.isNotEmpty) system.systemFamily,
      if (system.year != null) '${system.year}',
    ].join(' · ');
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
                            Icons.collections_bookmark_outlined,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(system.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                  ],
                ),
              ),
              for (final tag in system.tags.take(3))
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Chip(
                    label: Text(tag, style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: EdgeInsets.zero,
                  ),
                ),
              FavoriteHeart(type: 'system', id: system.id, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

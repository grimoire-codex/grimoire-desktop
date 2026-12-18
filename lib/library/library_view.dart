import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import '../widgets/cover_tile.dart';
import '../widgets/images.dart';
import 'library_providers.dart';

/// Cover grid geometry shared by systems and books.
const coverGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 176,
  mainAxisSpacing: 20,
  crossAxisSpacing: 16,
  childAspectRatio: 0.6,
);

/// The open library's game systems: role-playing games ([gameType] `ttrpg`) or
/// wargames (`wargame`, the Armory).
class LibraryView extends ConsumerStatefulWidget {
  const LibraryView({super.key, required this.gameType, required this.title});

  final String gameType;
  final String title;

  @override
  ConsumerState<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends ConsumerState<LibraryView> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final systems = ref.watch(systemsProvider(widget.gameType));
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
          child: Row(
            children: [
              Text(widget.title, style: text.headlineSmall),
              const SizedBox(width: 12),
              if (systems.value != null)
                Text(
                  '${systems.value!.length} systems',
                  style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                ),
              const Spacer(),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('system-filter'),
                  decoration: const InputDecoration(
                    hintText: 'Filter systems',
                    prefixIcon: Icon(Icons.filter_list, size: 18),
                  ),
                  onChanged: (v) => setState(() => _filter = v.trim().toLowerCase()),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncBody(
            value: systems,
            onRetry: () => ref.invalidate(systemsProvider(widget.gameType)),
            data: (all) {
              final shown = _filter.isEmpty
                  ? all
                  : [
                      for (final s in all)
                        if (s.name.toLowerCase().contains(_filter)) s,
                    ];
              if (all.isEmpty) {
                return Center(
                  child: Text(
                    'Nothing here yet.',
                    style: text.bodyLarge?.copyWith(color: GrimoireColors.textMuted),
                  ),
                );
              }
              return SystemGrid(systems: shown);
            },
          ),
        ),
      ],
    );
  }
}

/// A grid of system covers; a tap opens the system.
class SystemGrid extends ConsumerWidget {
  const SystemGrid({super.key, required this.systems, this.shrinkWrap = false});

  final List<SystemSummary> systems;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final images = ref.watch(sourceImagesProvider);
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      gridDelegate: coverGridDelegate,
      itemCount: systems.length,
      itemBuilder: (context, i) {
        final system = systems[i];
        return CoverTile(
          key: ValueKey(system.id),
          title: system.name,
          subtitle: systemSubtitle(system),
          image: images?.systemCover(system),
          placeholderIcon: Icons.collections_bookmark_outlined,
          onTap: () => context.go('/system/${Uri.encodeComponent(system.id)}'),
        );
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

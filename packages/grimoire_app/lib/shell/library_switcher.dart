import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import '../app/app_host.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';

IconData sourceIcon(SourceKind kind) =>
    kind == SourceKind.local ? Icons.laptop_mac_outlined : Icons.dns_outlined;

/// The library dropdown at the top of the sidebar: switch, add or manage libraries.
class LibrarySwitcher extends ConsumerWidget {
  const LibrarySwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sourcesProvider).value;
    final active = state?.active;
    final local = ref.watch(appHostProvider).localLibraries;
    final text = Theme.of(context).textTheme;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(GrimoireColors.panel),
        minimumSize: WidgetStatePropertyAll(Size(224, 0)),
      ),
      menuChildren: [
        for (final source in state?.sources ?? const <Source>[])
          MenuItemButton(
            leadingIcon: Icon(sourceIcon(source.kind), size: 18),
            trailingIcon: source.id == active?.id
                ? const Icon(Icons.check, size: 16, color: GrimoireColors.accent)
                : null,
            onPressed: () async {
              await ref.read(sourcesProvider.notifier).select(source.id);
              if (context.mounted) context.go('/library');
            },
            child: Text(source.name),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.dns_outlined, size: 18),
          onPressed: () => context.go('/connect'),
          child: const Text('Connect to a server…'),
        ),
        if (local != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 18),
            onPressed: () => local.add(context, ref),
            child: const Text('Add a folder…'),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.tune, size: 18),
          onPressed: () => context.go('/sources'),
          child: const Text('Manage libraries'),
        ),
      ],
      builder: (context, controller, _) => InkWell(
        key: const Key('library-switcher'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(
                active == null ? Icons.library_books_outlined : sourceIcon(active.kind),
                size: 18,
                color: GrimoireColors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      active?.name ?? 'No library',
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall,
                    ),
                    if (active != null)
                      Text(
                        active.kind == SourceKind.local
                            ? local?.describe(active) ?? ''
                            : active.baseUrl.host,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.unfold_more, size: 16, color: GrimoireColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grimoire_app/app/theme.dart';
import 'package:grimoire_app/library/library_providers.dart';

import 'local_library.dart';

/// For a local library, in the sidebar: what indexing is doing, and a Rescan button.
class LocalStatus extends ConsumerWidget {
  const LocalStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(activeLibraryProvider);
    if (library is! LocalLibrary) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder<IndexStatus>(
      valueListenable: library.status,
      builder: (context, status, _) {
        final label = status.scanning
            ? 'Looking for books…'
            : status.total > 0
            ? 'Indexing ${status.done + 1} of ${status.total}'
            : [
                status.books == 1 ? '1 book' : '${status.books} books',
                if (status.failed > 0) '${status.failed} unreadable',
              ].join(' · ');
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      key: const Key('local-status'),
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Look for new and changed books',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    onPressed: status.busy ? null : library.refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (status.busy)
                LinearProgressIndicator(
                  value: status.total > 0 ? status.done / status.total : null,
                  minHeight: 2,
                ),
            ],
          ),
        );
      },
    );
  }
}

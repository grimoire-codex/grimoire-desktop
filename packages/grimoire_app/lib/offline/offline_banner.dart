import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import 'offline_items.dart';
import 'reachability.dart';

/// Says that the server can't be reached, for as long as it can't, with the
/// way to what is on this device.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(reachabilityProvider)) return const SizedBox.shrink();
    final some = ref.watch(openOfflineItemsProvider).any((i) => i.isReady);
    return Material(
      key: const Key('offline-banner'),
      color: GrimoireColors.panel,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 18, color: GrimoireColors.warning),
            const SizedBox(width: 10),
            const Expanded(child: Text("Can't reach the server.", style: TextStyle(fontSize: 13))),
            if (some && path != '/downloads')
              TextButton(
                key: const Key('offline-downloads'),
                onPressed: () => context.go('/downloads'),
                child: const Text('Downloads'),
              ),
            TextButton(
              key: const Key('offline-retry'),
              onPressed: () => ref.read(reachabilityProvider.notifier).check(),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../library/browse_providers.dart' show onServerProvider;
import 'offline_items.dart';

/// Whether the open library's items can be kept on this device: a server's,
/// for its users. A local library is on this device as it is.
final canKeepOfflineProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(onServerProvider) && !ref.watch(isGuestProvider),
);

/// What choosing [offlineLabel] would do, in words.
String offlineLabel(OfflineItem? item) => switch (item?.status) {
  null || OfflineStatus.failed => 'Keep offline',
  OfflineStatus.ready => 'Remove offline copy',
  _ => 'Stop downloading',
};

IconData offlineIcon(OfflineItem? item) => switch (item?.status) {
  null || OfflineStatus.failed => Icons.download_for_offline_outlined,
  OfflineStatus.ready => Icons.offline_pin,
  _ => Icons.downloading,
};

/// Keeps an item of the open library on this device, or takes it off again,
/// and says so.
void toggleOffline(
  BuildContext context,
  WidgetRef ref, {
  required String type,
  required String id,
  required String title,
}) {
  final source = ref.read(activeSourceIdProvider);
  if (source == null) return;
  final items = ref.read(offlineItemsProvider.notifier);
  final item = ref.read(offlineItemsProvider)[offlineKey(source, type, id)];
  final String said;
  if (item == null || item.status == OfflineStatus.failed) {
    items.keep(sourceId: source, type: type, id: id, title: title);
    said = 'Downloading $title. Find it under Downloads.';
  } else {
    said = item.isReady ? 'Removed the offline copy of $title.' : 'Stopped downloading $title.';
    items.remove(item.key);
  }
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(said)));
}

/// The button on an item's page that keeps it offline.
class OfflineButton extends ConsumerWidget {
  const OfflineButton({super.key, required this.type, required this.id, required this.title});

  final String type;
  final String id;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canKeepOfflineProvider)) return const SizedBox.shrink();
    final item = ref.watch(offlineItemProvider((type: type, id: id)));
    return IconButton(
      key: Key('$type-offline'),
      tooltip: offlineLabel(item),
      icon: Icon(offlineIcon(item)),
      onPressed: () => toggleOffline(context, ref, type: type, id: id, title: title),
    );
  }
}

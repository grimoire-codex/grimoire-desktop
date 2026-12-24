import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../app/app_host.dart';
import '../app/theme.dart';
import '../media/zoom_image.dart';
import '../reader/local_page_image.dart';
import '../reader/pdf_reader.dart';
import '../widgets/open_file.dart';
import 'offline_items.dart';

const _pictures = {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'};

/// A copy that has no page of its own to open in: a map or token drawn from
/// its file, and anything else handed to another app.
class OfflineItemView extends ConsumerStatefulWidget {
  const OfflineItemView({super.key, required this.type, required this.id});

  final String type;
  final String id;

  @override
  ConsumerState<OfflineItemView> createState() => _OfflineItemViewState();
}

class _OfflineItemViewState extends ConsumerState<OfflineItemView> {
  int _page = 1;
  int _pages = 1;
  String? _counted;

  /// Learns how many pages a PDF map has, once per file.
  Future<void> _count(String path) async {
    if (_counted == path) return;
    _counted = path;
    try {
      final n = await ref.read(pdfReaderProvider).pageCount(path);
      if (mounted) setState(() => _pages = n);
    } on Object {
      // The picture's own error says it can't be read.
    }
  }

  Future<void> _openElsewhere(OfflineItem item) async {
    final file = ref.read(offlineItemsProvider.notifier).file(item);
    final messenger = ScaffoldMessenger.of(context);
    final device = ref.read(appHostProvider).device;
    final opened = await ref.read(openFileProvider)(item.filename, await file.readAsBytes());
    if (!opened) {
      messenger.showSnackBar(
        SnackBar(content: Text('No app on this $device opens ${item.filename}.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(offlineItemProvider((type: widget.type, id: widget.id)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.canPop() ? context.pop() : context.go('/downloads'),
              ),
              Expanded(
                child: Text(
                  item?.title ?? 'Downloads',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: item == null || !item.isReady ? _message(null) : _body(item)),
      ],
    );
  }

  Widget _message(OfflineItem? item) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item == null
                ? "This isn't downloaded any more."
                : "This kind of file can't be shown here.",
            textAlign: TextAlign.center,
            style: const TextStyle(color: GrimoireColors.textMuted),
          ),
          if (item != null && canOpenFile(item.filename)) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('offline-open'),
              onPressed: () => _openElsewhere(item),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Open in another app'),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _body(OfflineItem item) {
    final file = ref.read(offlineItemsProvider.notifier).file(item);
    if (_pictures.contains(p.extension(item.filename).toLowerCase())) {
      return ZoomImage(
        image: FileImage(file),
        error: "This picture couldn't be read.",
        fit: item.type == 'token' ? BoxFit.scaleDown : BoxFit.contain,
      );
    }
    if (!item.isPdf) return _message(item);
    _count(file.path);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ZoomImage(
            image: LocalPageImage(
              'offline/${file.path}/$_page/2400',
              () => ref.read(pdfReaderProvider).renderPage(file.path, _page, pixelWidth: 2400),
            ),
            error: "This page couldn't be read.",
          ),
        ),
        if (_pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous page',
                onPressed: _page > 1 ? () => setState(() => _page--) : null,
                icon: const Icon(Icons.navigate_before),
              ),
              Text('$_page of $_pages'),
              IconButton(
                tooltip: 'Next page',
                onPressed: _page < _pages ? () => setState(() => _page++) : null,
                icon: const Icon(Icons.navigate_next),
              ),
            ],
          ),
      ],
    );
  }
}

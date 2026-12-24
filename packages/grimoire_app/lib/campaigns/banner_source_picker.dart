import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_providers.dart';
import 'resource_actions.dart';
import 'resource_picker.dart' show offeredTypes;

/// A picture Grimoire already holds, as the banner endpoint names it.
typedef BannerSource = ({String type, String id});

const _sourceLabels = {
  'campaign_file': 'This campaign',
  'map': 'Maps',
  'token': 'Tokens',
  'book': 'Book covers',
  'audio': 'Album art',
};

/// Picks a banner from pictures already in Grimoire: the campaign's own
/// uploaded images, library maps and tokens, book covers and album art. Pops
/// with the choice.
class BannerSourcePicker extends ConsumerStatefulWidget {
  const BannerSourcePicker({super.key, required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<BannerSourcePicker> createState() => _BannerSourcePickerState();
}

class _BannerSourcePickerState extends ConsumerState<BannerSourcePicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String? _type;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = offeredTypes(ref.watch(uiSettingsProvider).value);
    final campaignImages = [
      for (final r in ref.watch(campaignResourcesProvider(widget.campaignId)).value ?? const [])
        if (r.resourceType == 'file' && r.isImage) r,
    ];
    final types = [
      if (campaignImages.isNotEmpty) 'campaign_file',
      for (final t in ['map', 'token', 'book', 'audio'])
        if (library.contains(t)) t,
    ];
    final type = types.contains(_type) ? _type! : types.first;
    return AlertDialog(
      title: const Text('Choose a banner from Grimoire'),
      content: SizedBox(
        width: 680,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              key: const Key('banner-source-type'),
              showSelectedIcon: false,
              segments: [
                for (final t in types)
                  ButtonSegment(
                    value: t,
                    label: Text(_sourceLabels[t]!, key: Key('banner-source-$t')),
                  ),
              ],
              selected: {type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            if (type != 'campaign_file') ...[
              const SizedBox(height: 10),
              TextField(
                key: const Key('banner-source-search'),
                controller: _search,
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 250), () {
                    if (mounted) setState(() => _query = v.trim());
                  });
                },
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search, size: 18),
                  hintText: 'Search by name or folder',
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: type == 'campaign_file'
                  ? _grid([
                      for (final r in campaignImages)
                        (
                          source: (type: 'campaign_file', id: r.resourceId),
                          name: r.name,
                          image: _thumb(type: 'file', id: r.resourceId, isImage: true),
                        ),
                    ])
                  : AsyncBody(
                      value: ref.watch(
                        resourceSearchProvider((type: type, query: _query, systemId: null)),
                      ),
                      onRetry: () => ref.invalidate(resourceSearchProvider),
                      data: (hits) => _grid([
                        // Only what has a picture to take.
                        for (final h in hits)
                          if (h.hasThumbnail == true)
                            (
                              source: (type: type, id: h.resourceId),
                              name: h.name,
                              image: _thumb(type: type, id: h.resourceId, hasThumbnail: true),
                            ),
                      ]),
                    ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }

  ImageProvider? _thumb({
    required String type,
    required String id,
    bool hasThumbnail = false,
    bool isImage = false,
  }) {
    final client = ref.read(activeClientProvider);
    if (client == null) return null;
    return resourceThumbnail(
      client,
      type: type,
      id: id,
      campaignId: widget.campaignId,
      hasThumbnail: hasThumbnail,
      isImage: isImage,
    );
  }

  Widget _grid(List<({BannerSource source, String name, ImageProvider? image})> tiles) {
    if (tiles.isEmpty) {
      return Center(
        child: Text(
          _query.isEmpty ? 'No pictures here.' : 'Nothing matches "$_query".',
          style: const TextStyle(color: GrimoireColors.textMuted),
        ),
      );
    }
    return GridView.builder(
      key: const Key('banner-source-grid'),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: tiles.length,
      itemBuilder: (context, i) {
        final t = tiles[i];
        return InkWell(
          key: Key('banner-pick-${t.source.type}-${t.source.id}'),
          borderRadius: BorderRadius.circular(6),
          onTap: () => Navigator.pop(context, t.source),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: ColoredBox(
                    color: GrimoireColors.bgDeep,
                    child: t.image == null
                        ? const SizedBox.expand()
                        : Image(
                            image: t.image!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.expand(),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
              ),
            ],
          ),
        );
      },
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import '../../widgets/grimoire_image.dart';
import '../../widgets/pick_image.dart';
import '../campaign_providers.dart';

/// The picture a map page shows, as this user is allowed to fetch it; null
/// when there is none to draw.
GrimoireImage? mapPageImage(GrimoireClient client, String campaignId, WikiMapOut? map) {
  final id = map?.id;
  if (id == null) return null;
  return switch (map!.source) {
    'library' => GrimoireImage('map/$id/page/w3000', () => client.mapImage(id, width: 3000)),
    'file' => _fileImage(client, campaignId, id),
    _ => null,
  };
}

GrimoireImage _fileImage(GrimoireClient client, String campaignId, String fileId) => GrimoireImage(
  'campaign/$campaignId/file/$fileId',
  () async => (await client.campaignFile(campaignId, fileId)).bytes,
);

/// A small picture of a library map: its thumbnail, or a small render while
/// it has none.
GrimoireImage _mapThumb(GrimoireClient client, String mapId, bool? hasThumbnail) =>
    hasThumbnail == true
    ? GrimoireImage('map/$mapId/thumbnail', () => client.mapThumbnail(mapId))
    : GrimoireImage('map/$mapId/page/w480', () => client.mapImage(mapId, width: 480));

/// Asks for the picture of a map page: an image map linked to the campaign or
/// one of its images, shown as tiles since maps are told apart by sight. The
/// GM can also search the library, which links the map first so everyone who
/// sees the page can open it, or upload an image.
Future<MapChoice?> pickMap(
  BuildContext context,
  CampaignRights rights, {
  required String pageVisibility,
}) => showDialog<MapChoice>(
  context: context,
  builder: (_) => _MapPicker(rights: rights, pageVisibility: pageVisibility),
);

class _MapPicker extends ConsumerStatefulWidget {
  const _MapPicker({required this.rights, required this.pageVisibility});

  final CampaignRights rights;

  /// The map page's visibility: a library map linked from here follows it.
  final String pageVisibility;

  @override
  ConsumerState<_MapPicker> createState() => _MapPickerState();
}

class _MapPickerState extends ConsumerState<_MapPicker> {
  Timer? _debounce;
  String _query = '';
  List<ResourceSearchHit>? _hits;
  bool _busy = false;
  String? _error;

  String get _campaignId => widget.rights.campaign.id;
  bool get _gm => widget.rights.canManage;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _hits = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      _query = q;
      try {
        final hits = await ref
            .read(activeClientProvider)!
            .searchResources(query: q, resourceType: 'map');
        if (mounted && _query == q) {
          setState(
            () => _hits = [
              for (final h in hits)
                if (isImageMapName(h.name)) h,
            ],
          );
        }
      } on GrimoireException {
        if (mounted && _query == q) setState(() => _hits = const []);
      }
    });
  }

  Future<void> _run(Future<MapChoice> Function() step) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final choice = await step();
      if (mounted) Navigator.pop(context, choice);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  Future<void> _pickHit(ResourceSearchHit hit, Set<String> linkedMaps) => _run(() async {
    if (!linkedMaps.contains(hit.resourceId)) {
      // Seen by whoever sees the page: a public page links it public.
      await ref.read(activeClientProvider)!.linkCampaignResources(_campaignId, [
        ResourceAdd(
          resourceType: 'map',
          resourceId: hit.resourceId,
          visibility: widget.pageVisibility == 'group' ? 'public' : 'gm',
        ),
      ]);
      ref.invalidate(campaignResourcesProvider(_campaignId));
    }
    return MapChoice.library(hit.resourceId, hit.name);
  });

  Future<void> _upload() async {
    final image = await ref.read(imagePickerProvider)();
    if (image == null) return;
    await _run(() async {
      final made = await ref.read(activeClientProvider)!.uploadCampaignFile(_campaignId, image);
      ref.invalidate(campaignResourcesProvider(_campaignId));
      return MapChoice.file(made.resourceId, made.name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(activeClientProvider);
    final resources = ref.watch(campaignResourcesProvider(_campaignId));
    return AlertDialog(
      key: const Key('map-picker'),
      title: const Text('Choose a map'),
      content: SizedBox(
        width: 620,
        height: 480,
        child: client == null
            ? const SizedBox.shrink()
            : AsyncBody(
                value: resources,
                onRetry: () => ref.invalidate(campaignResourcesProvider(_campaignId)),
                data: (list) => _body(client, list),
              ),
      ),
      actions: [
        if (_gm)
          TextButton.icon(
            key: const Key('map-upload'),
            onPressed: _busy ? null : _upload,
            icon: const Icon(Icons.upload_outlined, size: 18),
            label: const Text('Upload image'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ],
    );
  }

  Widget _body(GrimoireClient client, List<LinkedResourceOut> list) {
    final choices = [
      for (final r in list)
        if ((r.resourceType == 'map' && isImageMapName(r.name)) ||
            (r.resourceType == 'file' && r.isImage))
          r,
    ];
    final linkedMaps = {
      for (final r in choices)
        if (r.resourceType == 'map') r.resourceId,
    };
    final hits = _hits;
    return ListView(
      children: [
        const _Heading('In this campaign'),
        if (choices.isEmpty)
          Text(
            _gm
                ? 'No image maps are linked yet. Find one in the library below, or upload one.'
                : 'No image maps are linked to this campaign yet. The GM can link one.',
            style: const TextStyle(color: GrimoireColors.textMuted),
          )
        else
          _grid([
            for (final r in choices)
              _MapTile(
                key: Key('map-choice-${r.id}'),
                name: r.name,
                isMap: r.resourceType == 'map',
                image: r.resourceType == 'map'
                    ? _mapThumb(client, r.resourceId, r.hasThumbnail)
                    : _fileImage(client, _campaignId, r.resourceId),
                onTap: _busy
                    ? null
                    : () => Navigator.pop(
                        context,
                        r.resourceType == 'map'
                            ? MapChoice.library(r.resourceId, r.name)
                            : MapChoice.file(r.resourceId, r.name),
                      ),
              ),
          ]),
        if (_gm) ...[
          const SizedBox(height: 18),
          const _Heading('From the library'),
          TextField(
            key: const Key('map-search'),
            decoration: const InputDecoration(
              hintText: 'Search the library’s maps…',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: _search,
          ),
          const SizedBox(height: 8),
          if (hits != null && hits.isEmpty)
            const Text('No image maps match.', style: TextStyle(color: GrimoireColors.textMuted)),
          if (hits != null && hits.isNotEmpty)
            _grid([
              for (final h in hits)
                _MapTile(
                  key: Key('map-hit-${h.resourceId}'),
                  name: h.name,
                  subtitle: h.subtitle,
                  isMap: true,
                  image: _mapThumb(client, h.resourceId, h.hasThumbnail),
                  onTap: _busy ? null : () => _pickHit(h, linkedMaps),
                ),
            ]),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
          ),
      ],
    );
  }

  Widget _grid(List<Widget> tiles) => GridView.extent(
    maxCrossAxisExtent: 150,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    childAspectRatio: 0.95,
    children: tiles,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 0.6,
        fontWeight: FontWeight.w600,
        color: GrimoireColors.textMuted,
      ),
    ),
  );
}

/// One choice: the map's picture over its name.
class _MapTile extends StatelessWidget {
  const _MapTile({
    super.key,
    required this.name,
    required this.isMap,
    required this.image,
    required this.onTap,
    this.subtitle = '',
  });

  final String name;
  final String subtitle;
  final bool isMap;
  final ImageProvider image;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    child: Material(
      color: GrimoireColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: GrimoireColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image(
                    image: image,
                    fit: BoxFit.cover,
                    semanticLabel: name,
                    errorBuilder: (_, _, _) => Icon(
                      isMap ? Icons.map_outlined : Icons.image_outlined,
                      color: GrimoireColors.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

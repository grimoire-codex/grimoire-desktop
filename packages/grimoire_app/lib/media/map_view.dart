import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import 'gallery.dart';
import 'maps.dart';
import 'media_page.dart';
import 'media_providers.dart';
import 'zoom_image.dart';

final mapDetailProvider = FutureProvider.autoDispose.family<MapDetailResponse, String>(
  (ref, id) => ref.watch(activeClientProvider)!.map(id),
);

/// One map: shown to pan and zoom (a PDF a page at a time), with its details,
/// grid, tags and versions beside it. Mirrors the web's `MapDetailView`.
class MapView extends ConsumerWidget {
  const MapView({super.key, required this.mapId});

  final String mapId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(mapDetailProvider(mapId));
    return AsyncBody(
      value: map,
      onRetry: () => ref.invalidate(mapDetailProvider(mapId)),
      data: (m) => _MapPage(key: ValueKey(m.id), map: m),
    );
  }
}

class _MapPage extends ConsumerStatefulWidget {
  const _MapPage({super.key, required this.map});

  final MapDetailResponse map;

  @override
  ConsumerState<_MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<_MapPage> {
  int _page = 1;
  bool _editingGrid = false;

  MapDetailResponse get _m => widget.map;
  MapKind get _kind => mapKind(_m);
  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _changed() {
    ref.invalidate(mapDetailProvider(_m.id));
    ref.invalidate(galleryFolderTagsProvider);
    ref.invalidate(tagsInUseProvider('map'));
  }

  @override
  Widget build(BuildContext context) {
    final pdf = _kind == MapKind.pdf;
    return MediaPage(
      kind: mapsGallery,
      id: _m.id,
      title: _m.filename,
      filename: _m.filename,
      folder: _m.folderPath,
      mainId: _m.variantMainId,
      versions: versionOptions(
        id: _m.id,
        filename: _m.filename,
        mainId: _m.variantMainId,
        mainKind: _m.variantMainKind,
        mainLabel: _m.variantMainLabel,
        mainFilename: _m.variantMainFilename,
        variants: _m.variants,
      ),
      extraDownloads: [
        if (canExportUvtt(_m))
          (
            key: 'uvtt',
            label: 'Download as Universal VTT',
            hint: 'Image and grid as a .uvtt file',
            name: '${fileStem(_m.filename)}.uvtt',
            open: () => _client.streamMapUvtt(_m.id),
          ),
      ],
      // On a PDF the arrows turn its pages instead.
      arrowsBrowse: !pdf,
      shortcuts: {
        if (pdf && _page > 1)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => setState(() => _page--),
        if (pdf && _page < (_m.pageCount ?? 1))
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => setState(() => _page++),
      },
      pane: _pane(),
      details: _details(ref.watch(currentUserProvider).value),
    );
  }

  // ------------------------------------------------------------------ pane

  GrimoireImage get _thumb =>
      GrimoireImage('map/${_m.id}/thumb', () => _client.mapThumbnail(_m.id));

  Widget _message(IconData icon, String text, {Widget? action}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: GrimoireColors.textMuted),
          const SizedBox(height: 12),
          Text(
            text,
            key: const Key('map-message'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: GrimoireColors.textMuted),
          ),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );

  Widget _pane() {
    final missing = _m.isMissing
        ? const MaterialBanner(
            content: Text("This map's file is missing from the library."),
            leading: Icon(Icons.warning_amber, color: Color(0xFFC8860A)),
            actions: [SizedBox.shrink()],
          )
        : null;
    final body = switch (_kind) {
      MapKind.archive => _message(
        Icons.folder_zip_outlined,
        'This is an archive file and cannot be previewed. Download it to open its contents.',
        action: FilledButton.icon(
          key: const Key('map-archive-download'),
          onPressed: () => saveMediaDownload(
            context,
            ref,
            _m.filename,
            () => _client.streamMediaFile('map', _m.id),
          ),
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Download'),
        ),
      ),
      MapKind.video => _message(
        Icons.movie_outlined,
        'Animated maps play in your video app.',
        action: FilledButton.icon(
          key: const Key('map-play'),
          onPressed: () => openMediaInApp(context, ref, type: 'map', id: _m.id, name: _m.filename),
          icon: const Icon(Icons.play_arrow, size: 18),
          label: const Text('Play'),
        ),
      ),
      MapKind.vtt => ZoomImage(
        key: ValueKey('vtt-${_m.id}'),
        image: GrimoireImage('map/${_m.id}/vtt', () => _client.mapVttImage(_m.id)),
        error: 'This Universal VTT file could not be read.',
      ),
      MapKind.pdf => _pdf(),
      MapKind.image => ZoomImage(
        key: ValueKey('image-${_m.id}'),
        image: GrimoireImage(
          'map/${_m.id}/page/1/w3000',
          () => _client.mapPage(_m.id, 1, width: 3000),
        ),
        placeholder: _m.hasThumbnail == true ? _thumb : null,
        error: 'This map could not be loaded.',
      ),
    };
    if (missing == null) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        missing,
        Expanded(child: body),
      ],
    );
  }

  Widget _pdf() {
    final pages = _m.pageCount ?? 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ZoomImage(
            // One viewer for every page, so a page stays up until the next arrives.
            key: ValueKey('pdf-${_m.id}'),
            image: GrimoireImage(
              'map/${_m.id}/page/$_page/w2400',
              () => _client.mapPage(_m.id, _page, width: 2400),
            ),
            error: 'This page could not be loaded.',
          ),
        ),
        if (pages > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  key: const Key('pdf-prev'),
                  tooltip: 'Previous page',
                  onPressed: _page > 1 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.navigate_before),
                ),
                Text('Page $_page of $pages', key: const Key('pdf-page')),
                IconButton(
                  key: const Key('pdf-next'),
                  tooltip: 'Next page',
                  onPressed: _page < pages ? () => setState(() => _page++) : null,
                  icon: const Icon(Icons.navigate_next),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // --------------------------------------------------------------- sidebar

  // --------------------------------------------------------------- details

  List<Widget> _details(AuthMeResponse? me) {
    final curate = canCurate(me);
    final grid = _m.grid;
    final showGrid = grid != null || _kind == MapKind.image;
    return [
      const DetailHeading('Map details'),
      ...locationDetails(
        context,
        folder: _m.folderPath,
        sourceSystemId: _m.sourceSystemId,
        fileSize: _m.fileSize,
        width: _m.pixelWidth,
        height: _m.pixelHeight,
      ),
      if (_m.dpi != null) DetailRow('DPI', '${_m.dpi}'),
      if ((_m.mapType ?? '').isNotEmpty) DetailRow('Type', _m.mapType!),
      if (_kind == MapKind.pdf && _m.pageCount != null) DetailRow('Pages', '${_m.pageCount}'),
      if (showGrid) ...[
        const SizedBox(height: 14),
        DetailHeading(
          'Grid',
          action: curate && _kind == MapKind.image && !_editingGrid
              ? TextButton(
                  key: const Key('grid-edit'),
                  onPressed: () => setState(() => _editingGrid = true),
                  child: const Text('Edit'),
                )
              : null,
        ),
        if (_editingGrid)
          _GridEditor(
            map: _m,
            onDone: () {
              setState(() => _editingGrid = false);
              _changed();
            },
            onCancel: () => setState(() => _editingGrid = false),
          )
        else if (grid == null)
          const Text(
            'No grid detected',
            key: Key('grid-none'),
            style: TextStyle(color: GrimoireColors.textMuted),
          )
        else ...[
          DetailRow('Dimensions', '${plainNumber(grid.width)} × ${plainNumber(grid.height)} cells'),
          if (grid.cellPx != null) DetailRow('Cell size', '${plainNumber(grid.cellPx!)} px'),
          Text(
            gridSourceLabel(grid.source),
            key: const Key('grid-source'),
            style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ],
      ],
      if (_kind == MapKind.vtt) ...[const SizedBox(height: 14), _VttDetails(mapId: _m.id)],
      if (_m.folderPath.isNotEmpty) ...[
        const SizedBox(height: 14),
        TagSection(
          title: 'Folder tags',
          name: 'folder',
          tags: _m.folderTags,
          canEdit: curate,
          onSave: (tags) async {
            await _client.setMapFolderTags(_m.folderPath, tags);
            _changed();
          },
        ),
      ],
      const SizedBox(height: 14),
      TagSection(
        title: 'Map tags',
        name: 'map',
        tags: _m.tags,
        canEdit: curate,
        onSave: (tags) async {
          await _client.updateMap(_m.id, MapUpdate(tags: tags));
          _changed();
        },
      ),
    ];
  }
}

final _vttDataProvider = FutureProvider.autoDispose.family<VttDataResponse, String>(
  (ref, id) => ref.watch(activeClientProvider)!.mapVttData(id),
);

class _VttDetails extends ConsumerWidget {
  const _VttDetails({required this.mapId});

  final String mapId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_vttDataProvider(mapId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailHeading('Universal VTT'),
        if (data.hasError)
          const Text(
            'This Universal VTT file could not be read.',
            style: TextStyle(color: GrimoireColors.danger),
          )
        else if (data.value case final d?) ...[
          if (d.gridWidth != null && d.gridHeight != null)
            DetailRow(
              'Dimensions',
              '${plainNumber(d.gridWidth!)} × ${plainNumber(d.gridHeight!)} cells',
            ),
          if (d.pixelsPerGrid != null) DetailRow('Cell size', '${d.pixelsPerGrid} px'),
          DetailRow('Walls', '${d.wallCount + d.objectWallCount}'),
          DetailRow('Doors & portals', '${d.portalCount}'),
          DetailRow('Lights', '${d.lightCount}'),
        ],
      ],
    );
  }
}

/// Corrects a map's grid: its width and height in cells and a cell's size in
/// pixels. A grid making cells that aren't square is saved all the same, and
/// said so, since some maps do have one.
class _GridEditor extends ConsumerStatefulWidget {
  const _GridEditor({required this.map, required this.onDone, required this.onCancel});

  final MapDetailResponse map;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  ConsumerState<_GridEditor> createState() => _GridEditorState();
}

class _GridEditorState extends ConsumerState<_GridEditor> {
  late final _width = TextEditingController(
    text: _shown(widget.map.gridWidth ?? widget.map.grid?.width),
  );
  late final _height = TextEditingController(
    text: _shown(widget.map.gridHeight ?? widget.map.grid?.height),
  );
  late final _cell = TextEditingController(
    text: _shown(widget.map.gridPx ?? widget.map.grid?.cellPx),
  );
  bool _saving = false;
  String? _error;
  String? _warning;

  static String _shown(double? v) => v == null ? '' : plainNumber(v);

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    _cell.dispose();
    super.dispose();
  }

  Future<void> _send(MapUpdate update) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final warning = await ref.read(activeClientProvider)!.updateMap(widget.map.id, update);
      final text = gridWarningText(warning);
      if (text == null) {
        widget.onDone();
        return;
      }
      if (mounted) setState(() => _warning = text);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _save() {
    double? read(TextEditingController c) => c.text.trim().isEmpty ? 0 : double.tryParse(c.text);
    final w = read(_width), h = read(_height), px = read(_cell);
    if (w == null || h == null || px == null) {
      setState(() => _error = 'Enter numbers, or leave a box empty to detect it.');
      return;
    }
    _send(MapUpdate(gridWidth: w, gridHeight: h, gridPx: px));
  }

  Widget _field(String key, String label, TextEditingController c) => Expanded(
    child: TextField(
      key: Key(key),
      controller: c,
      enabled: !_saving,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (_) {
        if (_warning != null) setState(() => _warning = null);
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          _field('grid-width', 'Width (cells)', _width),
          const SizedBox(width: 8),
          _field('grid-height', 'Height (cells)', _height),
        ],
      ),
      const SizedBox(height: 8),
      Row(children: [_field('grid-cell', 'Cell size (px)', _cell), const Spacer()]),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _error!,
            key: const Key('grid-error'),
            style: const TextStyle(fontSize: 12, color: GrimoireColors.danger),
          ),
        ),
      if (_warning != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '$_warning It is saved; change it, or keep it.',
            key: const Key('grid-warning'),
            style: const TextStyle(fontSize: 12, color: Color(0xFFC8860A)),
          ),
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        children: [
          if (_warning != null)
            FilledButton(
              key: const Key('grid-keep'),
              onPressed: widget.onDone,
              child: const Text('Keep these'),
            ),
          FilledButton(
            key: const Key('grid-save'),
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
          TextButton(
            key: const Key('grid-reset'),
            onPressed: _saving
                ? null
                : () => _send(const MapUpdate(gridWidth: 0, gridHeight: 0, gridPx: 0)),
            child: const Text('Detect again'),
          ),
          TextButton(
            key: const Key('grid-cancel'),
            onPressed: _saving ? null : (_warning != null ? widget.onDone : widget.onCancel),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ],
  );
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import '../widgets/open_file.dart';
import '../widgets/save_file.dart';
import 'add_to_campaign.dart';
import 'gallery.dart';
import 'media_providers.dart';
import 'tag_editor.dart';
import 'zoom_image.dart';

final mapDetailProvider = FutureProvider.autoDispose.family<MapDetailResponse, String>(
  (ref, id) => ref.watch(activeClientProvider)!.map(id),
);

/// The maps in a folder, by name: the order Previous and Next walk. Empty
/// for a guest, who can't list the library.
final mapSiblingsProvider = FutureProvider.autoDispose.family<List<MapOut>, String>((
  ref,
  folder,
) async {
  try {
    final page = await ref
        .watch(activeClientProvider)!
        .maps(const MediaFilter(), folder: folder, limit: 100000);
    return page.maps;
  } on GrimoireException catch (e) {
    if (e.statusCode == 403) return const [];
    rethrow;
  }
});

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
  String? _editingTags;

  MapDetailResponse get _m => widget.map;
  MapKind get _kind => mapKind(_m);
  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _tell(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _back() => context.canPop() ? context.pop() : context.go('/maps');

  void _go(String id) => context.replace('/maps/${Uri.encodeComponent(id)}');

  void _changed() {
    ref.invalidate(mapDetailProvider(_m.id));
    ref.invalidate(galleryFolderTagsProvider);
    ref.invalidate(tagsInUseProvider('map'));
  }

  Future<void> _save(String name, Future<StreamedDownload> Function() open) async {
    try {
      final path = await ref.read(saveStreamProvider)(name, () {
        _tell('Downloading $name…');
        return open();
      });
      if (path != null && mounted) _tell('Saved to $path');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    } on FileSystemException catch (e) {
      if (mounted) _tell("Couldn't save the file: ${e.message}");
    }
  }

  String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  Future<void> _play() async {
    try {
      _tell('Opening ${_m.filename}…');
      final file = await _client.mediaFile('map', _m.id);
      final opened = await ref.read(openFileProvider)(file.filename ?? _m.filename, file.bytes);
      if (!opened && mounted) _tell('No app on this computer plays ${_m.filename}.');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final siblings = ref.watch(mapSiblingsProvider(_m.folderPath)).value ?? const <MapOut>[];
    final at = siblings.indexWhere((s) => s.id == (_m.variantMainId ?? _m.id));
    final prev = at > 0 ? siblings[at - 1] : null;
    final next = at >= 0 && at < siblings.length - 1 ? siblings[at + 1] : null;
    final pdf = _kind == MapKind.pdf;
    return CallbackShortcuts(
      bindings: {
        // On a PDF the arrows turn its pages instead.
        if (!pdf && prev != null)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(prev.id),
        if (!pdf && next != null)
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(next.id),
        if (pdf && _page > 1)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => setState(() => _page--),
        if (pdf && _page < (_m.pageCount ?? 1))
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => setState(() => _page++),
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(me, siblings.length, at, prev, next),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _pane()),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 320, child: _sidebar(me)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------- toolbar

  Widget _toolbar(AuthMeResponse? me, int count, int at, MapOut? prev, MapOut? next) {
    final versions = versionOptions(
      id: _m.id,
      filename: _m.filename,
      mainId: _m.variantMainId,
      mainKind: _m.variantMainKind,
      mainLabel: _m.variantMainLabel,
      mainFilename: _m.variantMainFilename,
      variants: _m.variants,
    );
    final settings = ref.watch(uiSettingsProvider).value;
    final guest = ref.watch(isGuestProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            key: const Key('map-back'),
            tooltip: 'Back',
            onPressed: _back,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _m.filename,
              key: const Key('map-title'),
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (at >= 0 && count > 1) ...[
            const SizedBox(width: 12),
            Text(
              '${at + 1} of $count',
              key: const Key('map-position'),
              style: const TextStyle(color: GrimoireColors.textMuted),
            ),
          ],
          const Spacer(),
          IconButton(
            key: const Key('map-prev'),
            tooltip: prev == null ? 'Previous map' : 'Previous map: ${prev.filename}',
            onPressed: prev == null ? null : () => _go(prev.id),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            key: const Key('map-next'),
            tooltip: next == null ? 'Next map' : 'Next map: ${next.filename}',
            onPressed: next == null ? null : () => _go(next.id),
            icon: const Icon(Icons.chevron_right),
          ),
          if (versions.isNotEmpty) ...[
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              key: const Key('map-versions'),
              tooltip: 'Switch version',
              onSelected: _go,
              itemBuilder: (_) => [
                for (final v in versions)
                  CheckedPopupMenuItem(
                    key: Key('version-${v.id}'),
                    value: v.id,
                    checked: v.id == _m.id,
                    child: _versionLabel(v),
                  ),
              ],
              child: _menuLabel(Icons.layers_outlined, '${versions.length} versions'),
            ),
          ],
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            key: const Key('map-download'),
            tooltip: 'Download',
            onSelected: (choice) {
              if (choice == 'uvtt') {
                _save('${_stem(_m.filename)}.uvtt', () => _client.streamMapUvtt(_m.id));
                return;
              }
              final v = versions.where((v) => v.id == choice).firstOrNull;
              final name = v?.filename ?? _m.filename;
              _save(name, () => _client.streamMediaFile('map', choice));
            },
            itemBuilder: (_) => [
              if (versions.isEmpty)
                PopupMenuItem(
                  key: const Key('download-file'),
                  value: _m.id,
                  child: Text('Download ${_m.filename}'),
                )
              else
                for (final v in versions)
                  PopupMenuItem(key: Key('download-${v.id}'), value: v.id, child: _versionLabel(v)),
              if (canExportUvtt(_m)) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  key: Key('download-uvtt'),
                  value: 'uvtt',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Download as Universal VTT'),
                    subtitle: Text('Image and grid as a .uvtt file'),
                  ),
                ),
              ],
            ],
            child: _menuLabel(Icons.download_outlined, 'Download'),
          ),
          if (!guest && settings?.hideCampaigns != true) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('map-add-campaign'),
              onPressed: () =>
                  addToCampaign(context, type: 'map', id: _m.id, name: _m.filename, userId: me?.id),
              icon: const Icon(Icons.playlist_add, size: 18),
              label: const Text('Add to campaign'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _menuLabel(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: GrimoireColors.accent),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: GrimoireColors.accent)),
        const Icon(Icons.arrow_drop_down, color: GrimoireColors.accent),
      ],
    ),
  );

  Widget _versionLabel(VersionOption v) {
    final file = versionFilename(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(versionName(v)),
        if (file.isNotEmpty)
          Text(file, style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted)),
      ],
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
          onPressed: () => _save(_m.filename, () => _client.streamMediaFile('map', _m.id)),
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Download'),
        ),
      ),
      MapKind.video => _message(
        Icons.movie_outlined,
        'Animated maps play in your video app.',
        action: FilledButton.icon(
          key: const Key('map-play'),
          onPressed: _play,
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

  Widget _sidebar(AuthMeResponse? me) {
    final curate = canCurate(me);
    final folder = _m.folderPath.split('/').join(' / ');
    final grid = _m.grid;
    final showGrid = grid != null || _kind == MapKind.image;
    return ListView(
      key: const Key('map-details'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        const _Heading('Map details'),
        if (folder.isNotEmpty) _Row('Location', folder),
        if (_m.sourceSystemId != null)
          _Row(
            'Book shelf',
            '',
            trailing: TextButton(
              key: const Key('map-shelf'),
              onPressed: () => context.go('/system/${Uri.encodeComponent(_m.sourceSystemId!)}'),
              child: const Text('Open the shelf'),
            ),
          ),
        if (_m.fileSize != null) _Row('File size', formatFileSize(_m.fileSize)),
        if (_m.pixelWidth != null && _m.pixelHeight != null)
          _Row('Resolution', '${_m.pixelWidth} × ${_m.pixelHeight} px'),
        if (_m.dpi != null) _Row('DPI', '${_m.dpi}'),
        if ((_m.mapType ?? '').isNotEmpty) _Row('Type', _m.mapType!),
        if (_kind == MapKind.pdf && _m.pageCount != null) _Row('Pages', '${_m.pageCount}'),
        if (showGrid) ...[
          const SizedBox(height: 14),
          _Heading(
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
            _Row('Dimensions', '${plainNumber(grid.width)} × ${plainNumber(grid.height)} cells'),
            if (grid.cellPx != null) _Row('Cell size', '${plainNumber(grid.cellPx!)} px'),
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
          _tagSection('Folder tags', 'folder', _m.folderTags, curate, (tags) async {
            await _client.setMapFolderTags(_m.folderPath, tags);
          }),
        ],
        const SizedBox(height: 14),
        _tagSection('Map tags', 'map', _m.tags, curate, (tags) async {
          await _client.updateMap(_m.id, MapUpdate(tags: tags));
        }),
      ],
    );
  }

  Widget _tagSection(
    String title,
    String name,
    List<String> tags,
    bool curate,
    Future<void> Function(List<String>) save,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Heading(
        title,
        action: curate && _editingTags != name
            ? TextButton(
                key: Key('$name-tags-edit'),
                onPressed: () => setState(() => _editingTags = name),
                child: const Text('Edit'),
              )
            : null,
      ),
      if (_editingTags == name)
        TagEditor(
          name: '$name-tags',
          tags: tags,
          onSave: (t) async {
            await save(t);
            if (!mounted) return;
            setState(() => _editingTags = null);
            _changed();
          },
          onCancel: () => setState(() => _editingTags = null),
        )
      else
        TagChips(tags, key: Key('$name-tags')),
    ],
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Semantics(
          header: true,
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w600, color: GrimoireColors.textDim),
          ),
        ),
        const Spacer(),
        ?action,
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: const TextStyle(fontSize: 13, color: GrimoireColors.textMuted)),
        ),
        if (trailing != null)
          Flexible(
            child: Align(alignment: Alignment.centerLeft, child: trailing),
          )
        else
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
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
        const _Heading('Universal VTT'),
        if (data.hasError)
          const Text(
            'This Universal VTT file could not be read.',
            style: TextStyle(color: GrimoireColors.danger),
          )
        else if (data.value case final d?) ...[
          if (d.gridWidth != null && d.gridHeight != null)
            _Row(
              'Dimensions',
              '${plainNumber(d.gridWidth!)} × ${plainNumber(d.gridHeight!)} cells',
            ),
          if (d.pixelsPerGrid != null) _Row('Cell size', '${d.pixelsPerGrid} px'),
          _Row('Walls', '${d.wallCount + d.objectWallCount}'),
          _Row('Doors & portals', '${d.portalCount}'),
          _Row('Lights', '${d.lightCount}'),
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

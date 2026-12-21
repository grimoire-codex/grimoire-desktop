import 'dart:convert';

import 'generated/models.g.dart';

// The library's media galleries: maps, tokens and audio.

/// How a gallery is filtered and ordered, as the server's list, groups and
/// archive endpoints take it.
class MediaFilter {
  const MediaFilter({
    this.query = '',
    this.tags = const {},
    this.addedSince,
    this.sort = 'name',
    this.order = 'asc',
  });

  /// Matched against the name, folder path and tags.
  final String query;

  /// Tags an item must all carry, its folders' tags included.
  final Set<String> tags;

  /// Only items added at or after this.
  final DateTime? addedSince;

  /// `name`, `size` or `added_at` (and `track`, `title`, `duration` for audio).
  final String sort;

  /// `asc` or `desc`.
  final String order;

  bool get isFiltered => query.trim().isNotEmpty || tags.isNotEmpty || addedSince != null;

  MediaFilter copyWith({
    String? query,
    Set<String>? tags,
    DateTime? Function()? addedSince,
    String? sort,
    String? order,
  }) => MediaFilter(
    query: query ?? this.query,
    tags: tags ?? this.tags,
    addedSince: addedSince == null ? this.addedSince : addedSince(),
    sort: sort ?? this.sort,
    order: order ?? this.order,
  );

  /// The query parameters; [sorted] false leaves out the order, which only
  /// lists take.
  Map<String, String?> toQuery({bool sorted = true}) => {
    if (query.trim().isNotEmpty) 'q': query.trim(),
    if (tags.isNotEmpty) 'tags': jsonEncode(tags.toList()),
    if (addedSince != null) 'added_since': addedSince!.toUtc().toIso8601String(),
    if (sorted) 'sort': sort,
    if (sorted) 'order': order,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaFilter &&
      other.query == query &&
      other.tags.length == tags.length &&
      other.tags.containsAll(tags) &&
      other.addedSince == addedSince &&
      other.sort == sort &&
      other.order == order;

  @override
  int get hashCode => Object.hash(query, Object.hashAllUnordered(tags), addedSince, sort, order);
}

/// How long an item counts as recently added.
const recentlyAddedDays = 7;

/// One folder shown at a level of the gallery: its name, its path from the
/// collection, how many matching items it holds at any depth, and the folders
/// inside it that hold items directly, by path relative to it (`''` for its
/// own items).
class GalleryFolder {
  const GalleryFolder({
    required this.name,
    required this.path,
    required this.count,
    required this.groups,
  });

  final String name;
  final String path;
  final int count;
  final List<({String path, String label, int count})> groups;
}

/// The gallery opened at [folder] (`''` for the whole collection): how many
/// matching items sit directly in it, and the folders inside it, by name.
({int own, List<GalleryFolder> folders}) galleryLevel(List<FolderGroup> groups, String folder) {
  final prefix = folder.isEmpty ? '' : '$folder/';
  var own = 0;
  final byChild = <String, List<FolderGroup>>{};
  for (final g in groups) {
    if (g.path == folder) {
      own += g.count;
      continue;
    }
    if (!g.path.startsWith(prefix) || g.path.isEmpty) continue;
    final rest = g.path.substring(prefix.length);
    final name = rest.split('/').first;
    (byChild[name] ??= []).add(g);
  }
  final names = byChild.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return (
    own: own,
    folders: [
      for (final name in names)
        () {
          final path = '$prefix$name';
          final inside = byChild[name]!
            ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
          return GalleryFolder(
            name: name,
            path: path,
            count: inside.fold(0, (n, g) => n + g.count),
            groups: [
              for (final g in inside)
                (
                  path: g.path,
                  label: g.path == path ? '' : g.path.substring(path.length + 1),
                  count: g.count,
                ),
            ],
          );
        }(),
    ],
  );
}

/// The folders from the collection down to [folder], each with its path.
List<({String name, String path})> folderTrail(String folder) {
  if (folder.isEmpty) return const [];
  final parts = folder.split('/');
  return [
    for (var i = 0; i < parts.length; i++) (name: parts[i], path: parts.take(i + 1).join('/')),
  ];
}

/// The tags folder [path] passes down: its own and every folder's above it,
/// from [folders]' tags by path.
List<String> inheritedFolderTags(String path, Map<String, List<String>> folders) {
  final out = <String>[];
  final seen = <String>{};
  for (final f in folderTrail(path).reversed) {
    for (final t in folders[f.path] ?? const <String>[]) {
      if (seen.add(t.toLowerCase())) out.add(t);
    }
  }
  return out;
}

/// A file size the way people read one: `512 B`, `3.4 KB`, `12 MB`, `1.2 GB`.
String formatFileSize(int? bytes) {
  if (bytes == null || bytes < 0) return '';
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final shown = value >= 10 ? value.round().toString() : value.toStringAsFixed(1);
  return '$shown ${units[unit]}';
}

/// A number without a pointless `.0`: `140`, `70.5`.
String plainNumber(num value) =>
    value == value.roundToDouble() ? value.round().toString() : '${(value * 100).round() / 100}';

// ------------------------------------------------------------------ maps

/// How a map is shown.
enum MapKind { image, pdf, video, vtt, archive }

MapKind mapKind(MapDetailResponse m) {
  if (m.isArchive || m.mediaKind == 'archive') return MapKind.archive;
  if (m.isPdf) return MapKind.pdf;
  return switch (m.mediaKind) {
    'video' => MapKind.video,
    'vtt' => MapKind.vtt,
    _ => MapKind.image,
  };
}

/// Where a map's grid came from, as the details say it.
String gridSourceLabel(String source) => switch (source) {
  'filename' => 'Parsed from filename',
  'dpi' => 'Derived from DPI',
  'computed' => 'Estimated from resolution',
  'manual' => 'Set manually',
  _ => source,
};

/// The server's warning that a saved grid makes cells that aren't square, in
/// words; null when [warning] isn't one.
String? gridWarningText(Map<String, Object?>? warning) {
  if (warning == null) return null;
  final x = warning['cell_x'], y = warning['cell_y'];
  if (x is! num || y is! num) return null;
  final w = warning['suggested_width'], h = warning['suggested_height'];
  final hint = w is num && h is num
      ? ' If that is not intended, the image suggests ${plainNumber(w)} × ${plainNumber(h)} cells.'
      : '';
  return 'These dimensions imply cells of ${plainNumber(x)} × ${plainNumber(y)} px, '
      'which are not square.$hint';
}

/// The names of the version kinds, mirroring the web's `variants.kind`.
const variantKindNames = {
  'printer-friendly': 'Printer friendly',
  'form-fillable': 'Form fillable',
  'spreads': 'Two-page spreads',
  'single-page': 'Single pages',
  'version': 'Version',
  'black-and-white': 'Black and white',
  'gridded': 'Gridded',
  'gridless': 'Gridless',
  'universal-vtt': 'Universal VTT',
  'video': 'Video',
  'image': 'Image',
  'color-variation': 'Color variation',
  'remix': 'Remix',
  'slowed': 'Slowed',
  'sped-up': 'Sped up',
  'presupported': 'Presupported',
  'unsupported': 'Unsupported',
  'split': 'Split',
  'merged': 'Merged',
  'other': 'Other',
};

/// One entry of an item's version menu.
typedef VersionOption = ({String id, bool isMain, String kind, String label, String filename});

/// Every version of the item [main] names, the main one first: built from a
/// detail response's `variant_main_*` fields and its `variants`.
List<VersionOption> versionOptions({
  required String id,
  required String filename,
  String? mainId,
  String mainKind = '',
  String mainLabel = '',
  String mainFilename = '',
  required List<VariantEntry> variants,
}) {
  if (variants.isEmpty) return const [];
  final mainAt = mainId ?? id;
  final out = <VersionOption>[
    (
      id: mainAt,
      isMain: true,
      kind: mainKind,
      label: mainLabel,
      filename: mainFilename.isNotEmpty ? mainFilename : filename,
    ),
  ];
  for (final v in variants) {
    if (v.id == mainAt) continue;
    out.add((id: v.id, isMain: false, kind: v.kind, label: v.label, filename: v.filename));
  }
  return out;
}

/// How a version is named: its kind and label, as the web names it. A kind
/// that says nothing (`version`, `other`) falls back to the label, then the
/// file name; an undescribed main version is "Main version".
String versionName(VersionOption v) {
  final label = v.label.trim() == v.filename.trim() ? '' : v.label.trim();
  final generic = v.kind.isEmpty || v.kind == 'version' || v.kind == 'other';
  if (v.isMain && generic && label.isEmpty) return 'Main version';
  if (generic && label.isEmpty) {
    return v.filename.isNotEmpty
        ? v.filename
        : variantKindNames[v.kind.isEmpty ? 'other' : v.kind]!;
  }
  if (generic) return label;
  final kind = variantKindNames[v.kind] ?? v.kind;
  return label.isEmpty ? kind : '$kind · $label';
}

/// The file name to show under a version's name, or `''` when the name
/// already says it.
String versionFilename(VersionOption v) {
  final filename = v.filename.trim();
  return filename.isEmpty || versionName(v).contains(filename) ? '' : filename;
}

/// Whether map [m] can be downloaded as a Universal VTT: a picture map with
/// no .uvtt version of its own, or a VTT file itself.
bool canExportUvtt(MapDetailResponse m) {
  final kind = mapKind(m);
  if (kind == MapKind.vtt) return true;
  if (kind != MapKind.image) return false;
  return !m.variants.any((v) => v.kind == 'universal-vtt');
}

import 'errors.dart';
import 'generated/models.g.dart';

// What the admin's Catalogue and Add-ons areas need beyond the models: the
// lookup lists' shapes, sidecar formats, and how add-ons and their sources
// are told apart. Mirrors the web's GenreManagerSection, DiceMaterialManager,
// SidecarExportSection and PluginSourcePill.

/// The flat lookup lists by their path, with what they are called.
const lookupLists = {
  'system-families': 'System families',
  'parent-systems': 'Parent systems',
  'licenses': 'Licenses',
};

/// The groups dice and materials are offered in.
const diceGroups = ['Dice', 'Cards', 'Other', 'Custom'];

/// [genres] in tree order, parents before their children, each by its sort
/// order then name, with how deep it sits.
List<({GenreOut genre, int depth})> genreTree(List<GenreOut> genres) {
  final byParent = <String, List<GenreOut>>{};
  for (final g in genres) {
    byParent.putIfAbsent(g.parentId ?? '', () => []).add(g);
  }
  for (final list in byParent.values) {
    list.sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order != 0 ? order : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }
  final out = <({GenreOut genre, int depth})>[];
  // Each genre has one parent, so no loop can be reached from the top.
  void walk(String parent, int depth) {
    for (final g in byParent[parent] ?? const <GenreOut>[]) {
      out.add((genre: g, depth: depth));
      walk(g.id, depth + 1);
    }
  }

  walk('', 0);
  return out;
}

/// When removing a lookup value was refused because something still uses
/// it: its name and how many use it. Null for any other refusal.
({String name, int count})? inUse(GrimoireException e) {
  final detail = e.detail;
  if (e.statusCode != 409 || detail == null) return null;
  final count = detail['usage_count'];
  return (name: '${detail['name'] ?? ''}', count: count is int ? count : 0);
}

/// The sidecar formats, in a fixed order, with what each is and who reads it.
const sidecarFormats = <String, ({String label, String hint})>{
  'opf': (
    label: 'OPF (.opf)',
    hint: 'Read by Calibre - and by Grimoire, so it comes back on rescan.',
  ),
  'nfo': (label: 'NFO (.nfo)', hint: 'Read by Jellyfin, Kodi and Emby.'),
  'json': (label: 'Grimoire JSON (.grimoire.json)', hint: 'Every field, nothing lost.'),
  'yaml': (
    label: 'Grimoire YAML (.grimoire.yaml)',
    hint: 'The same as the JSON, in a form easier to read and edit by hand.',
  ),
};

/// Whether two sets of formats hold the same ones, in any order.
bool sameFormats(List<String> a, List<String> b) => a.length == b.length && a.every(b.contains);

/// What a sidecar export did, in one line.
String exportSummary(SidecarExportResponse r) {
  String n(int count, String one, [String? many]) =>
      count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';
  return [
    'Wrote ${n(r.written, 'sidecar file')}.',
    if (r.covers > 0) '${n(r.covers, 'cover')}.',
    if (r.skippedForeign > 0) '${r.skippedForeign} skipped (not written by Grimoire).',
    if (r.skippedLinked > 0) '${r.skippedLinked} skipped (in a linked folder).',
    if (r.failed > 0) '${r.failed} failed.',
  ].join(' ');
}

// ------------------------------------------------------------ add-ons

/// Whether an add-on reads characters from other tools, rather than
/// filling in metadata.
bool isImporter(String kind) => kind == 'character-importer';

/// A source's address without spaces or trailing slashes, for comparing.
String normalizeUrl(String? url) => (url ?? '').trim().replaceAll(RegExp(r'/+$'), '');

/// Whether source [url] is one the server vouches for.
bool isTrustedSource(String? url, List<String>? trusted) {
  if (url == null || url.isEmpty || trusted == null || trusted.isEmpty) return false;
  final norm = normalizeUrl(url);
  return trusted.any((t) => normalizeUrl(t) == norm);
}

/// A source as people know it: `owner/repo` (with its branch when not
/// main) for one on GitHub, else its host.
String sourceName(String? url) {
  if (url == null || url.isEmpty) return '';
  final parsed = Uri.tryParse(url);
  if (parsed == null || parsed.host.isEmpty) return url;
  final host = parsed.host.toLowerCase();
  final userContent = host == 'githubusercontent.com' || host.endsWith('.githubusercontent.com');
  final gitHub = host == 'github.com' || host.endsWith('.github.com');
  final parts = parsed.pathSegments.where((p) => p.isNotEmpty).toList();
  if ((userContent || gitHub) && parts.length >= 2) {
    var branch = '';
    if (userContent) {
      if (parts.length >= 5 && parts[2] == 'refs' && parts[3] == 'heads') {
        branch = parts[4];
      } else if (parts.length >= 3) {
        branch = parts[2];
      }
    } else if (parts.length >= 4 && const {'raw', 'tree', 'blob'}.contains(parts[2])) {
      branch = parts[3];
    } else if (parts.length >= 3) {
      branch = parts[2];
    }
    final repo = '${parts[0]}/${parts[1]}';
    return branch.isNotEmpty && branch != 'main' ? '$repo ($branch)' : repo;
  }
  return parsed.host;
}

/// What source [url] offers: plugins, themes, templates, character sheets.
List<String> sourceContents(String url, AddonListResponse data) {
  if (data.sourceContents?[url] case final listed?) return listed;
  final norm = normalizeUrl(url);
  if (norm.endsWith('themes/index.json')) return const ['themes'];
  if (norm.endsWith('templates/index.json')) return const ['templates'];
  if (url == data.defaultIndexUrl || norm.contains('grimoire-codex/community-add-ons')) {
    return const ['plugins', 'themes', 'templates'];
  }
  return const ['plugins', 'themes'];
}

const sourceContentNames = {
  'plugins': 'Plugins',
  'themes': 'Themes',
  'templates': 'Templates',
  'character-sheets': 'Character sheets',
};

/// What an add-on's script may read from the server's environment.
String scriptEnvText(List<String>? env) {
  if (env == null) {
    return 'This source doesn\'t list the environment variables the script reads. They\'re '
        'shown on the add-on\'s card once it\'s installed.';
  }
  if (env.isEmpty) return 'It reads no environment variables.';
  return 'It can read these environment variables: ${env.join(', ')}';
}

/// The sources an add-on can be had from, by their index address.
List<String> addonSources(List<Map<String, Object?>>? availableIn) => [
  for (final s in availableIn ?? const <Map<String, Object?>>[])
    if (s['index_url'] case final String url when url.isNotEmpty) url,
];

/// What updating every add-on did, in one line. The server answers with
/// the add-ons updated and those that failed.
String updateAllSummary(UpdateAllResponse r) {
  final done = r.updated.length;
  final parts = [
    if (done == 0 && r.failed.isEmpty) 'Everything is already up to date.',
    if (done > 0) done == 1 ? 'Updated 1 add-on.' : 'Updated $done add-ons.',
    for (final f in r.failed) '${f.id}: ${f.error}',
  ];
  return parts.join(' ');
}

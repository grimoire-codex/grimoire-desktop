// The campaign notes wiki's rules, kept in step with the web app's
// (frontend/src/components/campaigns/wiki*.ts) and the server's
// (backend/text/wikilinks.py): how `[[links]]` and `||GM secrets||` read, how
// the page tree is laid out and reordered, and what saving a note sends.

import 'generated/models.g.dart';

// ------------------------------------------------------------------ links

/// A `[[target]]` or `[[target|label]]`. Neither part may hold `[[`, which
/// starts another link. Mirrors `LINK_RE` in backend/text/wikilinks.py.
final wikiLinkPattern = RegExp(r'\[\[((?:[^\]|[]|\[(?!\[))+?)(?:\|((?:[^\][]|\[(?!\[))+))?\]\]');

/// The kinds of Grimoire content a `[[kind:id]]` embeds.
const embedKinds = ['book', 'map', 'token', 'audio', 'model', 'file', 'image'];

/// Whether a link target embeds Grimoire content rather than naming a note.
bool isEmbed(String target) {
  final lower = target.trim().toLowerCase();
  return embedKinds.any((k) => lower.startsWith('$k:'));
}

/// A `[[link]]`'s target: a note's title, optionally pinned to its id, and a
/// heading on it.
typedef WikiTarget = ({String title, String? pageId, String? heading});

final _idSuffix = RegExp(r':id-([0-9A-Za-z_-]+)$');

/// Splits `Title`, `Title:id-ID`, `Title:#Heading` or `Title:id-ID:#Heading`.
/// A colon anywhere else is part of the title.
WikiTarget parseTarget(String target) {
  var raw = target.trim();
  String? heading;
  final hashAt = raw.indexOf(':#');
  if (hashAt != -1) {
    final h = raw.substring(hashAt + 2).trim();
    heading = h.isEmpty ? null : h;
    raw = raw.substring(0, hashAt);
  }
  String? pageId;
  final m = _idSuffix.firstMatch(raw);
  if (m != null) {
    pageId = m.group(1);
    raw = raw.substring(0, m.start);
  }
  return (title: raw.trim(), pageId: pageId, heading: heading);
}

/// [parseTarget] in reverse.
String buildTarget(String title, {String? pageId, String? heading}) {
  var out = title.trim();
  if (pageId != null && pageId.isNotEmpty) out += ':id-$pageId';
  if (heading != null && heading.isNotEmpty) out += ':#$heading';
  return out;
}

final _slugStrip = RegExp(r'[^\p{L}\p{N}_\s-]', unicode: true);
final _slugJoin = RegExp(r'[\s_-]+');

/// A title's slug, exactly as the server makes it.
String wikiSlug(String title) {
  final s = title.toLowerCase().replaceAll(_slugStrip, '').trim().replaceAll(_slugJoin, '-');
  return s.isEmpty ? 'untitled' : s;
}

/// A heading as a `:#Heading` matches it: case and spacing don't count.
String normalizeHeading(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// The note a link names. An id decides alone, so a link follows its note
/// through renames; a stale id names nothing rather than another note that
/// has the title now.
WikiPageListItem? resolveLink(WikiTarget link, List<WikiPageListItem> pages) {
  if (link.pageId != null) return pages.where((p) => p.id == link.pageId).firstOrNull;
  final slug = wikiSlug(link.title);
  return pages.where((p) => p.slug == slug || wikiSlug(p.title) == slug).firstOrNull;
}

/// The characters a note's title can't hold, as a `[[link]]` couldn't carry them.
final _unlinkable = RegExp(r'[|\[\]\r\n]');

bool isLinkableTitle(String title) => !_unlinkable.hasMatch(title);

// ------------------------------------------------------------------ fences

// A fenced code block, as the server's FENCE_RE reads one: links and secrets
// inside it are code, not markup. See frontend wikiFences.ts for the reasons
// behind each part.
final _fencePattern = RegExp(
  r'(?<![^\n])(?:[ \t]*(?:>|[-*+](?=[ \t])|\d{1,9}[.)](?=[ \t])))*[ \t]*((`|~)\2{2,})'
  r'(?:(?<=`)[^`\n]*|(?<=~)[^\n]*)(?:\n|(?![\s\S]))[\s\S]*?'
  r'(?:(?<![^\n])(?:[ \t]*(?:>|[-*+](?=[ \t])|\d{1,9}[.)](?=[ \t])))*[ \t]*\1\2*[ \t]*\r?(?![^\n])'
  r'|(?![\s\S]))',
);

const _open = '';
const _close = '';
final _token = RegExp('$_open(\\d+)$_close');

/// [body] with every fenced code block swapped for a placeholder, and a
/// function that puts them back into any part of it.
({String text, String Function(String) restore}) maskFences(String body) {
  final fences = <String>[];
  final text = body.replaceAllMapped(_fencePattern, (m) {
    fences.add(m[0]!);
    return '$_open${fences.length - 1}$_close';
  });
  return (
    text: text,
    restore: (s) =>
        fences.isEmpty ? s : s.replaceAllMapped(_token, (m) => fences[int.parse(m[1]!)]),
  );
}

// ---------------------------------------------------------------- secrets

/// Where an inline `||secret||` starts and ends once a body is split up.
const secretMark = '';

/// `||GM-only text||`. A pipe after a backslash is literal: a player's own
/// pipes are stored that way.
final _secretPattern = RegExp(r'(?<!\\)\|\|([\s\S]*?)(?<!\\)\|\|');

/// The scheme a `[[note link]]` is rewritten to, its target URI-encoded.
const wikiLinkScheme = 'grimoire-wiki:';

/// The scheme a `[[kind:id]]` embed is rewritten to.
const wikiEmbedScheme = 'grimoire-embed:';

/// One run of a note's text: ordinary text, or a secret standing as its own
/// block. Both are markdown, their links already rewritten.
typedef WikiSegment = ({bool secret, String markdown});

/// Splits [body] the way the web draws it: a secret spanning lines, or alone
/// on its line, becomes its own block; one inside running text stays put,
/// its pipes swapped for [secretMark]. Links become markdown links with the
/// [wikiLinkScheme] or [wikiEmbedScheme]. Code blocks are left as they are.
List<WikiSegment> wikiSegments(String body) {
  final masked = maskFences(body);
  final src = masked.text;
  final out = <WikiSegment>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isEmpty) return;
    out.add((secret: false, markdown: masked.restore(_rewriteLinks(buf.toString()))));
    buf.clear();
  }

  var last = 0;
  for (final m in _secretPattern.allMatches(src)) {
    buf.write(src.substring(last, m.start));
    final inner = m[1]!;
    if (inner.contains(RegExp(r'[\r\n]')) || _standsAlone(src, m.start, m.end)) {
      flush();
      out.add((secret: true, markdown: masked.restore(_rewriteLinks(inner))));
    } else {
      buf.write('$secretMark$inner$secretMark');
    }
    last = m.end;
  }
  buf.write(src.substring(last));
  flush();
  return out;
}

bool _standsAlone(String src, int start, int end) {
  final lineStart = start == 0 ? 0 : src.lastIndexOf('\n', start - 1) + 1;
  final next = src.indexOf('\n', end);
  final lineEnd = next == -1 ? src.length : next;
  return src.substring(lineStart, start).trim().isEmpty &&
      src.substring(end, lineEnd).trim().isEmpty;
}

String _escapeLinkText(String text) => text.replaceAll(r'\', r'\\').replaceAll(']', r'\]');

String _rewriteLinks(String text) => text.replaceAllMapped(wikiLinkPattern, (m) {
  final target = m[1]!.trim();
  if (isEmbed(target)) return '[embed]($wikiEmbedScheme${Uri.encodeComponent(target)})';
  final label = m[2];
  final title = parseTarget(target).title;
  final shown = (label != null && label.trim().isNotEmpty)
      ? label.trim()
      : (title.isNotEmpty ? title : target);
  return '[${_escapeLinkText(shown)}]($wikiLinkScheme${Uri.encodeComponent(target)})';
});

/// A `[[kind:id]]` or `[[book:id:page]]` embed. Null when it isn't one the
/// app can show: an id outside the server's alphabet, or a page that isn't a
/// number.
typedef WikiEmbed = ({String kind, String id, int? page});

final _embedId = RegExp(r'^[A-Za-z0-9_-]+$');

WikiEmbed? parseEmbed(String spec) {
  final parts = spec.split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final kind = parts[0].trim().toLowerCase();
  final id = parts[1].trim();
  if (!embedKinds.contains(kind) || !_embedId.hasMatch(id)) return null;
  int? page;
  if (parts.length == 3) {
    page = int.tryParse(parts[2].trim());
    if (page == null || kind != 'book') return null;
  }
  return (kind: kind, id: id, page: page);
}

/// The `[[…]]` text that embeds a campaign resource.
String embedToken(LinkedResourceOut r, {int? page}) {
  if (r.resourceType == 'file') {
    return r.isImage ? '[[image:${r.resourceId}]]' : '[[file:${r.resourceId}]]';
  }
  if (r.resourceType == 'book' && page != null) return '[[book:${r.resourceId}:$page]]';
  return '[[${r.resourceType}:${r.resourceId}]]';
}

/// Wraps [text] as the GM's secret.
String wrapSecret(String text) => '||$text||';

// ------------------------------------------------------- link suggestions

/// One suggestion for a `[[link]]` being typed: a note, or a heading on one.
typedef LinkSuggestion = ({String key, String label, String? detail, String target});

/// The open `[[` before [caret] that hasn't been closed: what has been typed
/// after it, and where it starts.
({String query, int start, int end})? activeLinkQuery(String text, int caret) {
  if (caret < 0 || caret > text.length) return null;
  final upto = text.substring(0, caret);
  final open = upto.lastIndexOf('[[');
  if (open == -1) return null;
  final inner = upto.substring(open + 2);
  if (inner.contains(']]') || inner.contains('\n')) return null;
  return (query: inner, start: open, end: caret);
}

final _wordBreak = RegExp(r'[\s\-_/(:,.]');

/// The `[[link]]` suggestions, matched on the start of any word: "gob" finds
/// "Boblin the Goblin". A title shared by two notes is told apart by its
/// parent and pinned to its note's id.
class LinkSuggestions {
  LinkSuggestions(List<WikiPageTitleOut> pages) {
    for (final p in pages) {
      final pinned = p.ambiguous ? p.id : null;
      final qualifier = p.ambiguous && p.parentTitle != null ? ' (${p.parentTitle})' : '';
      _add(p.title, (
        key: 'page:${p.id}',
        label: '${p.title}$qualifier',
        detail: null,
        target: buildTarget(p.title, pageId: pinned),
      ));
      for (final h in p.headings) {
        _add('${p.title} ${h.text}', (
          key: 'head:${p.id}:${h.level}:${h.text}',
          label: '${p.title}$qualifier › ${h.text}',
          detail: 'H${h.level}',
          target: buildTarget(p.title, pageId: pinned, heading: h.text),
        ));
      }
    }
  }

  final _entries = <({List<String> starts, LinkSuggestion entry})>[];

  void _add(String text, LinkSuggestion entry) {
    final key = text.toLowerCase().trim();
    if (key.isEmpty) return;
    final starts = [key];
    for (var i = 1; i < key.length; i++) {
      if (_wordBreak.hasMatch(key[i - 1])) starts.add(key.substring(i));
    }
    _entries.add((starts: starts, entry: entry));
  }

  /// Up to [limit] suggestions for [query], in the order the notes came.
  List<LinkSuggestion> search(String query, {int limit = 8}) {
    final q = query.toLowerCase().trim();
    final out = <LinkSuggestion>[];
    final seen = <String>{};
    for (final e in _entries) {
      if (q.isNotEmpty && !e.starts.any((s) => s.startsWith(q))) continue;
      if (!seen.add(e.entry.key)) continue;
      out.add(e.entry);
      if (out.length >= limit) break;
    }
    return out;
  }
}

// ------------------------------------------------------------------- tree

/// A note's parent as the tree places it: one the user can't see counts as
/// none, so the note sits at the top.
String? treeParent(WikiPageListItem p, Set<String> ids) =>
    p.parentId != null && ids.contains(p.parentId) ? p.parentId : null;

/// The notes under [parentId] (null for the top), in the tree's order.
List<WikiPageListItem> orderedSiblings(List<WikiPageListItem> pages, String? parentId) {
  final ids = {for (final p in pages) p.id};
  return [
    for (final p in pages)
      if (treeParent(p, ids) == parentId) p,
  ]..sort((a, b) {
    final bySort = (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0);
    return bySort != 0 ? bySort : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
}

/// [pageId] and every note under it.
Set<String> descendantIds(String pageId, List<WikiPageListItem> pages) {
  final out = {pageId};
  final stack = [pageId];
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    for (final p in pages) {
      if (p.parentId == id && out.add(p.id)) stack.add(p.id);
    }
  }
  return out;
}

/// The notes to start collapsed: on a long wiki with more than one top-level
/// note, every note with subpages, except those above the open one.
Set<String> defaultCollapsed(List<WikiPageListItem> pages, String? openId) {
  final ids = {for (final p in pages) p.id};
  final roots = pages.where((p) => treeParent(p, ids) == null).length;
  if (pages.length <= 25 || roots <= 1) return {};
  final collapsed = {
    for (final p in pages)
      if (p.parentId != null) p.parentId!,
  };
  final byId = {for (final p in pages) p.id: p};
  var parent = byId[openId]?.parentId;
  while (parent != null && collapsed.remove(parent)) {
    parent = byId[parent]?.parentId;
  }
  return collapsed;
}

/// Where a dragged note lands, relative to the note it is dropped on.
enum DropWhere { before, after, inside }

/// What moving note [id] to [where] [targetId] asks of the server: its new
/// parent when that changes (`''` for the top), and the order of every note
/// afterwards. Null when it can't go there, such as into its own subpages.
({String? parentId, List<String> order})? planMove(
  List<WikiPageListItem> pages,
  String id,
  String? targetId,
  DropWhere where,
) {
  final dragged = pages.where((p) => p.id == id).firstOrNull;
  if (dragged == null || id == targetId) return null;
  final ids = {for (final p in pages) p.id};
  final from = treeParent(dragged, ids);
  final target = targetId == null ? null : pages.where((p) => p.id == targetId).firstOrNull;
  if (targetId != null && target == null) return null;
  if (target != null && descendantIds(id, pages).contains(target.id)) return null;

  final String? to;
  if (target == null) {
    to = null;
  } else if (where == DropWhere.inside) {
    to = target.id;
  } else {
    to = treeParent(target, ids);
  }
  final order = <String>[];
  void walk(String? parent) {
    var sibs = [
      for (final p in orderedSiblings(pages, parent))
        if (p.id != id) p,
    ];
    if (parent == to) {
      if (target == null || where == DropWhere.inside) {
        sibs = [...sibs, dragged];
      } else {
        final at = sibs.indexWhere((p) => p.id == target.id) + (where == DropWhere.after ? 1 : 0);
        sibs = [...sibs.sublist(0, at), dragged, ...sibs.sublist(at)];
      }
    }
    for (final p in sibs) {
      order.add(p.id);
      walk(p.id);
    }
  }

  walk(null);
  return (parentId: from == to ? null : (to ?? ''), order: order);
}

// ------------------------------------------------------------- visibility

/// How a note's visibility reads. The author-only level is "GM only" on the
/// GM's notes and "Self only" on a player's: one rule, named for its author.
String visibilityLabel(String? level, {required bool authorIsGm}) => switch (level) {
  'group' => 'Public',
  'members' => 'Private',
  _ => authorIsGm ? 'GM only' : 'Self only',
};

/// What a selection of notes comes to: the ones this user wrote and may
/// delete, the ones they can only hide, and how many subpages hiding those
/// takes along. Nothing is hidden in a personal campaign.
({List<WikiPageListItem> delete, List<WikiPageListItem> hide, int hiddenChildren}) bulkPlan(
  List<WikiPageListItem> pages,
  Set<String> selected, {
  required bool shared,
}) {
  final chosen = [
    for (final p in pages)
      if (selected.contains(p.id)) p,
  ];
  final delete = [
    for (final p in chosen)
      if (p.canDelete && p.isMine) p,
  ];
  final hide = shared
      ? [
          for (final p in chosen)
            if (!(p.canDelete && p.isMine) && !p.isHidden) p,
        ]
      : <WikiPageListItem>[];
  final swept = <String>{for (final p in hide) ...descendantIds(p.id, pages)};
  return (
    delete: delete,
    hide: hide,
    hiddenChildren: swept.where((id) => !selected.contains(id)).length,
  );
}

// ---------------------------------------------------------------- maps

/// The image formats a map page can show. Mirrors `_IMAGE_MAP_EXTS` on the
/// server: PDF and video maps can't be pinned yet.
bool isImageMapName(String? name) =>
    RegExp(r'\.(png|jpe?g|gif|webp|bmp)$', caseSensitive: false).hasMatch(name ?? '');

/// The picture chosen for a new map page: a library map or one of the
/// campaign's own images. [name] is only shown, never sent.
class MapChoice {
  const MapChoice.library(this.id, this.name) : source = 'library';
  const MapChoice.file(this.id, this.name) : source = 'file';

  static MapChoice? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'] is String ? json['name'] as String : '';
    if (id is! String || id.isEmpty) return null;
    return switch (json['source']) {
      'library' => MapChoice.library(id, name),
      'file' => MapChoice.file(id, name),
      _ => null,
    };
  }

  /// `library` or `file`.
  final String source;
  final String id;
  final String name;

  String? get mapId => source == 'library' ? id : null;
  String? get mapFileId => source == 'file' ? id : null;

  /// As a page would serve it once saved.
  WikiMapOut get asMap => WikiMapOut(source: source, id: id, name: name);

  Map<String, Object?> toJson() => {'source': source, 'id': id, 'name': name};

  @override
  bool operator ==(Object other) => other is MapChoice && other.source == source && other.id == id;

  @override
  int get hashCode => Object.hash(source, id);
}

/// What a pin goes by: its own label, else the title of the note it opens.
String pinName(WikiMapPinOut pin) => pin.label.isNotEmpty ? pin.label : (pin.targetTitle ?? '');

/// A pin moved from the keyboard: 1% of the map per arrow press, 5% with
/// Shift, kept on the map.
({double x, double y}) nudgePin(({double x, double y}) at, int dx, int dy, {bool big = false}) {
  final step = big ? 0.05 : 0.01;
  return (x: (at.x + dx * step).clamp(0.0, 1.0), y: (at.y + dy * step).clamp(0.0, 1.0));
}

/// What the pin form sends for a pin linking to [target], typed as a title:
/// the note of that title (ignoring case) when one is listed, otherwise a new
/// one; nothing typed unlinks it. [gmOnly] is sent only by the GM.
WikiMapPinUpdate pinPayload({
  required String label,
  required String target,
  required String icon,
  required String iconColor,
  required List<WikiPageListItem> pages,
  required String mapPageId,
  bool? gmOnly,
}) {
  final typed = target.trim();
  final match = pinTargetMatch(typed, pages, mapPageId);
  return WikiMapPinUpdate(
    label: label.trim(),
    icon: icon,
    iconColor: iconColor,
    targetPageId: match?.id ?? (typed.isEmpty ? '' : null),
    targetTitle: match == null && typed.isNotEmpty ? typed : null,
    visibility: gmOnly == null ? null : (gmOnly ? 'gm' : 'page'),
  );
}

/// The listed note a pin's typed target names, if any. A map page can't pin
/// itself.
WikiPageListItem? pinTargetMatch(String typed, List<WikiPageListItem> pages, String mapPageId) {
  final want = typed.trim().toLowerCase();
  if (want.isEmpty) return null;
  return pages.where((p) => p.id != mapPageId && p.title.trim().toLowerCase() == want).firstOrNull;
}

// ---------------------------------------------------------------- editing

/// Everything the note editor edits.
class WikiPageFields {
  const WikiPageFields({
    this.title = '',
    this.body = '',
    this.icon = '',
    this.iconColor = '',
    this.visibility = 'gm',
    this.parentId = '',
    this.sharedIds = const {},
    this.writeIds = const {},
    this.map,
  });

  factory WikiPageFields.of(WikiPageDetailOut page) => WikiPageFields(
    title: page.title,
    body: page.body ?? '',
    icon: page.icon ?? '',
    iconColor: page.iconColor ?? '',
    visibility: page.visibility ?? 'gm',
    parentId: page.parentId ?? '',
    sharedIds: {...page.sharedUserIds},
    writeIds: {...page.sharedWriteUserIds},
  );

  factory WikiPageFields.fromJson(Map<String, Object?> json) => WikiPageFields(
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    icon: json['icon'] as String? ?? '',
    iconColor: json['icon_color'] as String? ?? '',
    visibility: json['visibility'] as String? ?? 'gm',
    parentId: json['parent_id'] as String? ?? '',
    sharedIds: {...(json['shared_ids'] as List? ?? const []).whereType<String>()},
    writeIds: {...(json['write_ids'] as List? ?? const []).whereType<String>()},
    map: MapChoice.fromJson(json['map']),
  );

  final String title;
  final String body;
  final String icon;
  final String iconColor;
  final String visibility;

  /// `''` at the top of the tree.
  final String parentId;

  /// Who may read, and who may also edit, a `members` note.
  final Set<String> sharedIds;
  final Set<String> writeIds;

  /// A new map page's picture. An existing page changes its map from the page
  /// itself, where its pins are, so this stays null for one.
  final MapChoice? map;

  WikiPageFields copyWith({
    String? title,
    String? body,
    String? icon,
    String? iconColor,
    String? visibility,
    String? parentId,
    Set<String>? sharedIds,
    Set<String>? writeIds,
    MapChoice? map,
  }) => WikiPageFields(
    title: title ?? this.title,
    body: body ?? this.body,
    icon: icon ?? this.icon,
    iconColor: iconColor ?? this.iconColor,
    visibility: visibility ?? this.visibility,
    parentId: parentId ?? this.parentId,
    sharedIds: sharedIds ?? this.sharedIds,
    writeIds: writeIds ?? this.writeIds,
    map: map ?? this.map,
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'body': body,
    'icon': icon,
    'icon_color': iconColor,
    'visibility': visibility,
    'parent_id': parentId,
    'shared_ids': [...sharedIds],
    'write_ids': [...writeIds],
    if (map != null) 'map': map!.toJson(),
  };

  ({Set<String> read, Set<String> write}) get _shares => visibility == 'members'
      ? (read: sharedIds, write: writeIds)
      : (read: const <String>{}, write: const <String>{});
}

bool _sameIds(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

/// Whether what the note says or looks like differs: what autosave writes.
bool contentChanged(WikiPageFields a, WikiPageFields b) =>
    a.title != b.title ||
    a.body != b.body ||
    a.icon != b.icon ||
    a.iconColor != b.iconColor ||
    a.map != b.map;

/// Whether who sees the note, or where it sits, differs: only Save writes that.
bool settingsChanged(WikiPageFields a, WikiPageFields b) =>
    a.visibility != b.visibility ||
    a.parentId != b.parentId ||
    !_sameIds(a._shares.read, b._shares.read) ||
    !_sameIds(a._shares.write, b._shares.write);

String _titleOrUntitled(String title) => title.trim().isEmpty ? 'Untitled' : title.trim();

/// What Save sends for a new note.
WikiPageCreate createPayload(WikiPageFields f, {String pageType = 'note', bool autosave = false}) {
  final shares = f._shares;
  return WikiPageCreate(
    title: _titleOrUntitled(f.title),
    body: f.body,
    icon: f.icon,
    iconColor: f.iconColor,
    pageType: pageType,
    mapId: f.map?.mapId,
    mapFileId: f.map?.mapFileId,
    parentId: f.parentId,
    // A note saved while it's typed is for its author until Save shares it.
    visibility: autosave ? 'gm' : f.visibility,
    sharedUserIds: autosave ? const [] : [...shares.read],
    sharedWriteUserIds: autosave ? const [] : [...shares.write],
    autosave: autosave,
  );
}

/// What Save sends for a note last saved as [stored]: its text, and whatever
/// else has changed.
WikiPageUpdate savePayload(WikiPageFields f, WikiPageFields stored) {
  final next = f._shares;
  final prev = stored._shares;
  return WikiPageUpdate(
    title: _titleOrUntitled(f.title),
    body: f.body,
    icon: f.icon,
    iconColor: f.iconColor,
    mapId: f.map != stored.map ? f.map?.mapId : null,
    mapFileId: f.map != stored.map ? f.map?.mapFileId : null,
    parentId: f.parentId != stored.parentId ? f.parentId : null,
    visibility: f.visibility != stored.visibility ? f.visibility : null,
    sharedUserIds: _sameIds(next.read, prev.read) ? null : [...next.read],
    sharedWriteUserIds: _sameIds(next.write, prev.write) ? null : [...next.write],
  );
}

/// What an autosave sends: the content that changed, and the text it started
/// from, so text saved somewhere else meanwhile isn't overwritten.
WikiPageUpdate autosavePayload(WikiPageFields f, WikiPageFields stored) => WikiPageUpdate(
  autosave: true,
  title: f.title != stored.title ? _titleOrUntitled(f.title) : null,
  icon: f.icon != stored.icon ? f.icon : null,
  iconColor: f.iconColor != stored.iconColor ? f.iconColor : null,
  mapId: f.map != stored.map ? f.map?.mapId : null,
  mapFileId: f.map != stored.map ? f.map?.mapFileId : null,
  body: f.body != stored.body ? f.body : null,
  baseBody: f.body != stored.body ? stored.body : null,
);

// ---------------------------------------------------------------- history

/// One line of a comparison: kept, added since, or gone since.
enum DiffKind { same, add, remove }

typedef DiffLine = ({DiffKind kind, String text});

/// The lines [before] and [after] share kept in order, the rest removed or
/// added; removals first, so a changed line reads old then new. Null when the
/// texts are too long to compare.
List<DiffLine>? diffLines(String before, String after) {
  final a = before.split('\n');
  final b = after.split('\n');
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final n = endA - start;
  final m = endB - start;
  if (n * m > 4000000) return null;
  final lcs = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      lcs[i][j] = a[start + i] == b[start + j]
          ? lcs[i + 1][j + 1] + 1
          : (lcs[i + 1][j] >= lcs[i][j + 1] ? lcs[i + 1][j] : lcs[i][j + 1]);
    }
  }
  final out = <DiffLine>[for (final t in a.sublist(0, start)) (kind: DiffKind.same, text: t)];
  var i = 0;
  var j = 0;
  while (i < n || j < m) {
    if (i < n && j < m && a[start + i] == b[start + j]) {
      out.add((kind: DiffKind.same, text: a[start + i]));
      i++;
      j++;
    } else if (i < n && (j == m || lcs[i + 1][j] >= lcs[i][j + 1])) {
      out.add((kind: DiffKind.remove, text: a[start + i]));
      i++;
    } else {
      out.add((kind: DiffKind.add, text: b[start + j]));
      j++;
    }
  }
  for (final t in a.sublist(endA)) {
    out.add((kind: DiffKind.same, text: t));
  }
  return out;
}

/// The ids of the `[[audio:ID]]` tracks a note embeds, in order.
List<String> audioEmbedIds(String body) => [
  for (final m in wikiLinkPattern.allMatches(maskFences(body).text))
    if (m[1]!.trim().toLowerCase().startsWith('audio:')) m[1]!.trim().substring(6).trim(),
];

// ------------------------------------------------- templates and import

/// The server's limits on one import, checked first so a folder that is too
/// big is refused before it is sent.
const wikiImportMaxFiles = 2000;
const wikiImportMaxBytes = 25 * 1024 * 1024;

/// Whether the file at [path] in a picked folder is imported: Markdown or
/// text, and not inside a dot folder such as a vault's `.obsidian/`.
bool isImportableNotePath(String path) {
  final segments = path.replaceAll(r'\', '/').split('/');
  if (segments.any((s) => s.startsWith('.'))) return false;
  return RegExp(r'\.(md|markdown|txt)$', caseSensitive: false).hasMatch(segments.last);
}

/// A new note's starting point from template [t]: its page defaults and text.
/// Outside a group campaign every note is the GM's own.
({WikiPageFields fields, String pageType}) templateStart(
  WikiTemplateDetailOut t, {
  String parentId = '',
  bool group = true,
}) {
  final d = t.defaults;
  return (
    fields: WikiPageFields(
      title: d.title.trim().isNotEmpty ? d.title : t.name,
      body: t.body,
      icon: d.icon,
      iconColor: d.iconColor,
      visibility: group && d.visibility.isNotEmpty ? d.visibility : 'gm',
      parentId: parentId,
    ),
    pageType: d.pageType.isEmpty ? 'note' : d.pageType,
  );
}

/// Templates by category in the server's order; one without a category is
/// filed under General.
Map<String, List<WikiTemplateSummaryOut>> templatesByCategory(
  List<WikiTemplateSummaryOut> templates,
) {
  final out = <String, List<WikiTemplateSummaryOut>>{};
  for (final t in templates) {
    final key = t.category.trim().isEmpty ? 'General' : t.category.trim();
    (out[key] ??= []).add(t);
  }
  return out;
}

/// What a template is labelled with: "Created by you" for one the GM wrote,
/// else the game system it was written for, if any.
String templateOrigin(WikiTemplateSummaryOut t, String authoredSystem) =>
    authoredSystem.isNotEmpty && t.system == authoredSystem ? 'Created by you' : t.system;

/// The catalogue folder to open first: the one holding a template for the
/// campaign's game system.
String? catalogueFolderFor(List<CatalogueFolderOut> folders, String system) {
  if (system.isEmpty) return null;
  return folders.where((f) => f.templates.any((t) => t.system == system)).firstOrNull?.path;
}

/// The catalogues template [t] can be downloaded from, by index URL.
List<String> catalogueSources(CatalogueTemplateOut t) => [
  for (final s in t.availableIn)
    if (s['index_url'] case final String url when url.isNotEmpty) url,
];

/// A catalogue URL as a short name: its host.
String catalogueName(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? url : host;
}

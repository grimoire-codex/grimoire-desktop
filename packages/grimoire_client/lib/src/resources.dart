/// Rules for a campaign's linked resources that the screens share: how the
/// panel groups and orders them, how a move becomes the order the server
/// stores, and how the picker files library items into folders. Mirrors the
/// web's `ResourcesPanel.tsx`, `CategoryManager.tsx`, `ResourcePicker.tsx` and
/// `resourcesShared.ts`. The server enforces who may do what.
library;

import 'generated/models.g.dart';

/// The built-in groups, in the order the panel shows them by default.
const resourceTypes = ['book', 'map', 'token', 'audio', 'model', 'file'];

/// The group keys the server keeps an order for. It has no `type:model` key,
/// so 3D models keep their default place.
const orderableTypes = ['book', 'map', 'token', 'audio', 'file'];

/// What the picker browses: library items, one type at a time. Uploaded files
/// are the campaign's own, and 3D models have no search.
const pickerTypes = ['book', 'map', 'token', 'audio'];

const resourceTypeLabels = {
  'book': 'Books',
  'map': 'Maps',
  'token': 'Tokens',
  'audio': 'Audio',
  'model': '3D models',
  'file': 'Files',
};

/// Who sees a linked resource in a group campaign.
const resourceVisibilities = ['public', 'private', 'gm'];

const resourceVisibilityLabels = {
  'public': 'Everyone',
  'private': 'Chosen players',
  'gm': 'GM only',
};

/// Past this many resources the groups start folded, as the web's do.
const autoCollapseThreshold = 25;

String resourceKey(String type, String id) => '$type:$id';

/// The group a resource sits in: its category when that still exists, else
/// its type's group.
String groupKeyOf(LinkedResourceOut r, Set<String> categoryIds) =>
    r.categoryId != null && categoryIds.contains(r.categoryId)
    ? 'cat:${r.categoryId}'
    : 'type:${r.resourceType}';

/// One section of the resources panel: a category of the GM's, or a type's
/// group for resources in none.
class ResourceGroup {
  const ResourceGroup({
    required this.key,
    required this.label,
    required this.items,
    this.category,
    this.type,
  });

  /// `cat:<id>` or `type:<type>`, the key the stored group order uses.
  final String key;
  final String label;
  final List<LinkedResourceOut> items;
  final CampaignCategoryOut? category;
  final String? type;

  bool get isCategory => category != null;
}

/// [resources] in the panel's groups, in the GM's saved [groupOrder]. Groups
/// the order leaves out follow it in their default order: categories first,
/// then the types. Every category shows, empty or not; a type's group shows
/// when it holds something or the GM has placed it. Items keep the server's
/// order.
List<ResourceGroup> resourceGroups(
  List<LinkedResourceOut> resources,
  List<CampaignCategoryOut> categories,
  List<String> groupOrder,
) {
  final cats = [...categories]..sort((a, b) => (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0));
  final catIds = {for (final c in cats) c.id};
  final groups = <ResourceGroup>[
    for (final c in cats)
      ResourceGroup(
        key: 'cat:${c.id}',
        label: c.name,
        category: c,
        items: [
          for (final r in resources)
            if (r.categoryId == c.id) r,
        ],
      ),
    for (final type in resourceTypes)
      ResourceGroup(
        key: 'type:$type',
        label: resourceTypeLabels[type]!,
        type: type,
        items: [
          for (final r in resources)
            if (r.resourceType == type && groupKeyOf(r, catIds) == 'type:$type') r,
        ],
      ),
  ];
  final defaults = [for (final g in groups) g.key];
  int rank(String key) {
    final i = groupOrder.indexOf(key);
    return i == -1 ? groupOrder.length + defaults.indexOf(key) : i;
  }

  final placed = groupOrder.toSet();
  return [
    for (final g in groups..sort((a, b) => rank(a.key).compareTo(rank(b.key))))
      if (g.isCategory || g.items.isNotEmpty || placed.contains(g.key)) g,
  ];
}

/// Whether the panel should start with its groups folded: a long list across
/// more than one group.
bool startCollapsed(List<LinkedResourceOut> resources, List<CampaignCategoryOut> categories) {
  final catIds = {for (final c in categories) c.id};
  final groups = {for (final r in resources) groupKeyOf(r, catIds)};
  return resources.length > autoCollapseThreshold && groups.length > 1;
}

int _visibilityRank(LinkedResourceOut r) => switch (r.visibility) {
  'public' => 0,
  'private' => 1,
  'gm' => 2,
  _ => 3,
};

/// The order to send after a group's items are rearranged into
/// [newGroupOrder]: every link of the campaign ([allIds], the server's order),
/// with the group's slots refilled in the new order.
///
/// The server lists resources by visibility before their own order, so a
/// rearrangement is first settled within each visibility: a GM-only item
/// dragged above a public one lands at the top of the GM-only ones, where it
/// will show.
List<String> reorderedIds(List<String> allIds, List<LinkedResourceOut> newGroupOrder) {
  final indexed = [for (var i = 0; i < newGroupOrder.length; i++) (i, newGroupOrder[i])]
    ..sort((a, b) {
      final byVis = _visibilityRank(a.$2).compareTo(_visibilityRank(b.$2));
      return byVis != 0 ? byVis : a.$1.compareTo(b.$1);
    });
  final settled = [for (final e in indexed) e.$2.id];
  final inGroup = settled.toSet();
  final next = settled.iterator;
  return [
    for (final id in allIds)
      if (inGroup.contains(id)) (next..moveNext()).current else id,
  ];
}

/// [items] with the one at [from] moved so it ends up at index [to].
List<T> moveItem<T>(List<T> items, int from, int to) {
  final out = [...items];
  out.insert(to, out.removeAt(from));
  return out;
}

/// Whether [items][index] can move one place up (-1) or down (1). It only
/// moves past items shared with the same people: the server lists the
/// visibilities apart.
bool canMove(List<LinkedResourceOut> items, int index, int direction) {
  final other = index + direction;
  if (other < 0 || other >= items.length) return false;
  return _visibilityRank(items[other]) == _visibilityRank(items[index]);
}

/// One row of the category manager: a category, or a type's built-in group,
/// which can be moved but not renamed or deleted.
class GroupOrderRow {
  const GroupOrderRow({required this.key, required this.label, this.category});

  final String key;
  final String label;
  final CampaignCategoryOut? category;

  bool get isCategory => category != null;
}

/// The categories and the orderable type groups as one list, in [groupOrder];
/// groups it leaves out follow, categories first.
List<GroupOrderRow> groupOrderRows(List<CampaignCategoryOut> categories, List<String> groupOrder) {
  final cats = [...categories]..sort((a, b) => (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0));
  final rows = [
    for (final c in cats) GroupOrderRow(key: 'cat:${c.id}', label: c.name, category: c),
    for (final t in orderableTypes) GroupOrderRow(key: 'type:$t', label: resourceTypeLabels[t]!),
  ];
  final defaults = [for (final r in rows) r.key];
  int rank(String key) {
    final i = groupOrder.indexOf(key);
    return i == -1 ? groupOrder.length + defaults.indexOf(key) : i;
  }

  return rows..sort((a, b) => rank(a.key).compareTo(rank(b.key)));
}

// ------------------------------------------------------------------ picker

/// A library item picked to link, with who it will be shared with.
class PickedResource {
  const PickedResource({
    required this.type,
    required this.id,
    required this.name,
    this.visibility = 'public',
  });

  PickedResource.of(ResourceSearchHit hit)
    : this(type: hit.resourceType, id: hit.resourceId, name: hit.name);

  final String type;
  final String id;
  final String name;
  final String visibility;

  String get key => resourceKey(type, id);

  PickedResource withVisibility(String value) =>
      PickedResource(type: type, id: id, name: name, visibility: value);

  CampaignResourceInput toInput() =>
      CampaignResourceInput(resourceType: type, resourceId: id, visibility: visibility);

  ResourceAdd toAdd() => ResourceAdd(resourceType: type, resourceId: id, visibility: visibility);
}

/// One folder of the picker's tree.
class FolderNode {
  FolderNode({required this.key, required this.name, required this.path});

  final String key;
  final String name;
  final String path;
  final folders = <FolderNode>[];
  final items = <ResourceSearchHit>[];

  /// Everything in this folder and the folders inside it.
  List<ResourceSearchHit> get allItems => [...items, for (final f in folders) ...f.allItems];
}

/// [hits] filed by their `subtitle`, a `/`-joined folder path: a book's
/// system, then its categories; a map's folders. Items with no path go in one
/// [ungrouped] folder. Folders come alphabetically, each with its items by
/// name; a top-level folder named [pin] (the campaign's own system) leads.
List<FolderNode> buildFolderTree(
  List<ResourceSearchHit> hits, {
  String ungrouped = 'Other',
  String pin = '',
}) {
  final root = FolderNode(key: '', name: '', path: '');
  final index = <String, FolderNode>{};
  for (final hit in hits) {
    final segments = [
      for (final s in hit.subtitle.split('/'))
        if (s.trim().isNotEmpty) s.trim(),
    ];
    if (segments.isEmpty) segments.add(ungrouped);
    var node = root;
    var path = '';
    for (final seg in segments) {
      path = path.isEmpty ? seg : '$path/$seg';
      node = index.putIfAbsent(path, () {
        final child = FolderNode(key: '${hit.resourceType}:::$path', name: seg, path: path);
        node.folders.add(child);
        return child;
      });
    }
    node.items.add(hit);
  }
  int byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  void sortNode(FolderNode node) {
    node.folders.sort((a, b) => byName(a.name, b.name));
    node.items.sort((a, b) => byName(a.name, b.name));
    node.folders.forEach(sortNode);
  }

  sortNode(root);
  final top = root.folders;
  final pinned = pin.trim();
  if (pinned.isNotEmpty) {
    final i = top.indexWhere((f) => f.name == pinned);
    if (i > 0) top.insert(0, top.removeAt(i));
  }
  return top;
}

/// Every folder key in [nodes], to open them all while searching.
List<String> folderKeys(List<FolderNode> nodes) => [
  for (final n in nodes) ...[n.key, ...folderKeys(n.folders)],
];

/// What a new campaign starts with picked: the books the server suggests for
/// its system, which are its core books (by category, whatever their folder
/// is called).
List<PickedResource> suggestedPicks(List<SuggestedResourceOut> books) => [
  for (final b in books)
    if (b.suggested) PickedResource(type: b.resourceType, id: b.resourceId, name: b.name),
];

/// [picked] with every one of [hits] added, or, with [select] false, taken
/// out. Ones already picked keep their place and visibility.
List<PickedResource> toggleAll(
  List<PickedResource> picked,
  List<ResourceSearchHit> hits, {
  required bool select,
}) {
  if (!select) {
    final drop = {for (final h in hits) resourceKey(h.resourceType, h.resourceId)};
    return [
      for (final p in picked)
        if (!drop.contains(p.key)) p,
    ];
  }
  final have = {for (final p in picked) p.key};
  return [
    ...picked,
    for (final h in hits)
      if (have.add(resourceKey(h.resourceType, h.resourceId))) PickedResource.of(h),
  ];
}

/// Items from a tag's list (the server's maps) added to [picked]: only the
/// [types] the picker offers, nothing already picked or in [exclude].
List<PickedResource> addTagged(
  List<PickedResource> picked,
  List<Map<String, Object?>> items, {
  required Iterable<String> types,
  Set<String> exclude = const {},
}) {
  final offered = types.toSet();
  final have = {for (final p in picked) p.key};
  final added = <PickedResource>[];
  for (final item in items) {
    final type = item['item_type'];
    final id = item['item_id'];
    if (type is! String || id is! String || !offered.contains(type)) continue;
    final key = resourceKey(type, id);
    if (exclude.contains(key) || !have.add(key)) continue;
    final name = [
      item['title'],
      item['filename'],
      id,
    ].whereType<String>().firstWhere((s) => s.trim().isNotEmpty);
    added.add(PickedResource(type: type, id: id, name: name));
  }
  return [...picked, ...added];
}

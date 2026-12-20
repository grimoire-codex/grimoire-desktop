import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

LinkedResourceOut res(
  String id, {
  String type = 'book',
  String vis = 'public',
  String? category,
  String? name,
}) => LinkedResourceOut(
  id: id,
  resourceType: type,
  resourceId: 'r-$id',
  name: name ?? id,
  visibility: vis,
  categoryId: category,
);

CampaignCategoryOut cat(String id, int order, [String? name]) =>
    CampaignCategoryOut(id: id, name: name ?? id, kind: 'resource', sortOrder: order);

ResourceSearchHit hit(String name, String subtitle, {String type = 'book', String? id}) =>
    ResourceSearchHit(resourceType: type, resourceId: id ?? name, name: name, subtitle: subtitle);

void main() {
  group('resourceGroups', () {
    test('categories first in their order, then types that hold something', () {
      final groups = resourceGroups(
        [res('a', type: 'map'), res('b', category: 'c2'), res('c', type: 'file'), res('d')],
        [cat('c2', 1, 'Handouts'), cat('c1', 0, 'Session 1')],
        const [],
      );
      expect(
        [for (final g in groups) g.key],
        ['cat:c1', 'cat:c2', 'type:book', 'type:map', 'type:file'],
      );
      expect(groups[0].items, isEmpty, reason: 'an empty category still shows');
      expect([for (final r in groups[1].items) r.id], ['b']);
      expect([for (final r in groups[2].items) r.id], ['d']);
      expect(groups[2].label, 'Books');
    });

    test('a resource whose category is gone sits in its type group', () {
      final groups = resourceGroups([res('a', category: 'gone')], const [], const []);
      expect([for (final g in groups) g.key], ['type:book']);
      expect(groups.single.items.single.id, 'a');
    });

    test('the saved order leads; an empty type group shows when placed', () {
      final groups = resourceGroups([res('a'), res('b', type: 'map')], [cat('c1', 0)], [
        'type:map',
        'type:token',
        'cat:c1',
      ]);
      expect([for (final g in groups) g.key], ['type:map', 'type:token', 'cat:c1', 'type:book']);
    });
  });

  test('startCollapsed: only a long list across more than one group', () {
    final many = [for (var i = 0; i < 26; i++) res('b$i')];
    expect(startCollapsed(many, const []), isFalse, reason: 'one group');
    expect(startCollapsed([...many, res('m', type: 'map')], const []), isTrue);
    expect(startCollapsed([res('a'), res('m', type: 'map')], const []), isFalse);
  });

  group('reordering', () {
    test('moveItem puts the item at the index it ends up at', () {
      expect(moveItem(['a', 'b', 'c'], 0, 1), ['b', 'a', 'c']);
      expect(moveItem(['a', 'b', 'c'], 0, 2), ['b', 'c', 'a']);
      expect(moveItem(['a', 'b', 'c'], 2, 0), ['c', 'a', 'b']);
    });

    test('a group refills its own slots and leaves the rest alone', () {
      final a = res('a'), c = res('c');
      // Order: a, x (another group), c.
      expect(reorderedIds(['a', 'x', 'c'], [c, a]), ['c', 'x', 'a']);
    });

    test('a move is settled within its visibility', () {
      final pub = res('p1'), pub2 = res('p2'), gm = res('g', vis: 'gm');
      // GM-only dragged to the top lands after the public ones, where it shows.
      expect(reorderedIds(['p1', 'p2', 'g'], [gm, pub, pub2]), ['p1', 'p2', 'g']);
      expect(reorderedIds(['p1', 'p2', 'g'], [pub2, gm, pub]), ['p2', 'p1', 'g']);
    });

    test('canMove only past items with the same visibility', () {
      final items = [res('p1'), res('p2'), res('g', vis: 'gm')];
      expect(canMove(items, 0, -1), isFalse);
      expect(canMove(items, 0, 1), isTrue);
      expect(canMove(items, 1, 1), isFalse);
      expect(canMove(items, 2, -1), isFalse);
      expect(canMove(items, 2, 1), isFalse);
    });
  });

  test('groupOrderRows: saved order first, then categories, then types; no models', () {
    final rows = groupOrderRows([cat('c2', 1), cat('c1', 0)], ['type:audio', 'cat:c2']);
    expect(
      [for (final r in rows) r.key],
      ['type:audio', 'cat:c2', 'cat:c1', 'type:book', 'type:map', 'type:token', 'type:file'],
    );
    expect(rows[1].isCategory, isTrue);
    expect(rows[0].label, 'Audio');
  });

  group('buildFolderTree', () {
    test('files by path, folders then items by name, loose ones in Other', () {
      final tree = buildFolderTree([
        hit('Zeta', 'Mothership/core'),
        hit('Alpha', 'Mothership/core'),
        hit('Module', 'Mothership/adventures/one-shots'),
        hit('Loose', ''),
        hit('Guide', 'Blades'),
      ]);
      expect([for (final f in tree) f.name], ['Blades', 'Mothership', 'Other']);
      final mothership = tree[1];
      expect([for (final f in mothership.folders) f.name], ['adventures', 'core']);
      expect([for (final h in mothership.folders[1].items) h.name], ['Alpha', 'Zeta']);
      expect(mothership.folders[0].folders.single.path, 'Mothership/adventures/one-shots');
      expect([for (final h in mothership.allItems) h.name], ['Module', 'Alpha', 'Zeta']);
      expect(tree[2].items.single.name, 'Loose');
    });

    test('the pinned system leads; keys name the type', () {
      final tree = buildFolderTree([
        hit('A', 'Alien/core'),
        hit('M', 'Mothership/core'),
      ], pin: 'Mothership');
      expect([for (final f in tree) f.name], ['Mothership', 'Alien']);
      expect(tree.first.key, 'book:::Mothership');
      expect(folderKeys(tree), [
        'book:::Mothership',
        'book:::Mothership/core',
        'book:::Alien',
        'book:::Alien/core',
      ]);
    });
  });

  test('suggestedPicks keeps the books the server suggests', () {
    final picks = suggestedPicks([
      const SuggestedResourceOut(
        resourceType: 'book',
        resourceId: 'core',
        name: 'Core Rules',
        suggested: true,
      ),
      const SuggestedResourceOut(resourceType: 'book', resourceId: 'adv', name: 'Module'),
    ]);
    expect(
      [for (final p in picks) '${p.key}=${p.name}:${p.visibility}'],
      ['book:core=Core Rules:public'],
    );
  });

  group('picking', () {
    test('toggleAll adds once, keeps earlier picks, and clears', () {
      final first = [const PickedResource(type: 'book', id: 'A', name: 'A', visibility: 'gm')];
      final hits = [hit('A', ''), hit('B', '')];
      final added = toggleAll(first, hits, select: true);
      expect([for (final p in added) '${p.id}:${p.visibility}'], ['A:gm', 'B:public']);
      expect(toggleAll(added, [hits[0]], select: false).single.id, 'B');
    });

    test('addTagged: offered types only, no repeats, names from title or filename', () {
      final picked = addTagged(
        [const PickedResource(type: 'book', id: 'b1', name: 'One')],
        [
          {'item_type': 'book', 'item_id': 'b1', 'title': 'One'},
          {'item_type': 'book', 'item_id': 'b2', 'title': 'Two'},
          {'item_type': 'map', 'item_id': 'm1', 'filename': 'cave.png'},
          {'item_type': 'system', 'item_id': 's1', 'title': 'A system'},
          {'item_type': 'token', 'item_id': 't1', 'filename': 'orc.png'},
          {'item_type': 'map', 'item_id': 'm2'},
        ],
        types: const ['book', 'map'],
        exclude: {'map:m1'},
      );
      expect(
        [for (final p in picked) '${p.key}=${p.name}'],
        ['book:b1=One', 'book:b2=Two', 'map:m2=m2'],
      );
    });

    test('a pick becomes the add request with its visibility', () {
      final p = const PickedResource(type: 'map', id: 'm', name: 'Cave').withVisibility('private');
      expect(p.toAdd().toJson(), containsPair('visibility', 'private'));
      expect(p.toInput().toJson(), containsPair('resource_type', 'map'));
    });
  });

  group('dispositionFilename', () {
    test('reads the plain and the extended forms', () {
      expect(dispositionFilename('attachment; filename="Theme.mp3"'), 'Theme.mp3');
      expect(dispositionFilename('inline; filename=map.png'), 'map.png');
      expect(
        dispositionFilename(
          "attachment; filename=\"Caf_.mp3\"; filename*=UTF-8''Caf%C3%A9%20Theme.mp3",
        ),
        'Café Theme.mp3',
      );
      expect(dispositionFilename('inline'), isNull);
      expect(dispositionFilename(null), isNull);
      expect(
        dispositionFilename("attachment; filename=\"ok.txt\"; filename*=UTF-8''bad%E0%A4"),
        'ok.txt',
      );
    });
  });
}

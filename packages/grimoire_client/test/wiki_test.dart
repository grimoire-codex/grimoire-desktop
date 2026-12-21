import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

WikiPageListItem page(
  String id, {
  String? title,
  String? parent,
  int sort = 0,
  bool mine = true,
  bool canDelete = true,
  bool hidden = false,
}) => WikiPageListItem(
  id: id,
  title: title ?? id,
  slug: wikiSlug(title ?? id),
  parentId: parent,
  sortOrder: sort,
  isMine: mine,
  canDelete: canDelete,
  isHidden: hidden,
);

void main() {
  group('link targets', () {
    test('parse a title, an id and a heading', () {
      expect(parseTarget('Waterdeep'), (title: 'Waterdeep', pageId: null, heading: null));
      expect(parseTarget(' Ruins:id-ab_1-C:#Lower Halls '), (
        title: 'Ruins',
        pageId: 'ab_1-C',
        heading: 'Lower Halls',
      ));
      // A colon that isn't a suffix belongs to the title; the heading is
      // everything after the first ":#".
      expect(parseTarget('Ancient Ruins: The Depths').title, 'Ancient Ruins: The Depths');
      expect(parseTarget('Prices:## of coin').heading, '# of coin');
      expect(parseTarget('Acts:#Act 1:#2'), (title: 'Acts', pageId: null, heading: 'Act 1:#2'));
      expect(parseTarget('Bestiary:#').heading, isNull);
    });

    test('build a target back', () {
      expect(buildTarget('Ruins', pageId: 'x1', heading: 'Gate'), 'Ruins:id-x1:#Gate');
      expect(buildTarget(' Ruins '), 'Ruins');
    });

    test('slugs match the server, letters beyond ASCII included', () {
      expect(wikiSlug('Ancient Ruins: The Depths!'), 'ancient-ruins-the-depths');
      expect(wikiSlug('Straße_der Zwerge'), 'straße-der-zwerge');
      expect(wikiSlug('!!!'), 'untitled');
    });

    test('a link resolves by id alone, else by title', () {
      final pages = [page('a', title: 'Ancient Ruins'), page('b', title: 'Goblin Camp')];
      expect(resolveLink(parseTarget('ancient ruins'), pages)?.id, 'a');
      expect(resolveLink(parseTarget('Goblin Camp:id-a'), pages)?.id, 'a');
      expect(resolveLink(parseTarget('Goblin Camp:id-gone'), pages), isNull);
      expect(resolveLink(parseTarget('Nowhere'), pages), isNull);
    });

    test('titles a link can hold', () {
      expect(isLinkableTitle('Ruins: The Depths'), isTrue);
      for (final bad in ['A|B', 'A[1]', 'two\nlines']) {
        expect(isLinkableTitle(bad), isFalse, reason: bad);
      }
    });

    test('embeds', () {
      expect(isEmbed(' Book:abc'), isTrue);
      expect(isEmbed('Bookshelf'), isFalse);
      expect(parseEmbed('book:abc:12'), (kind: 'book', id: 'abc', page: 12));
      expect(parseEmbed('map:m-1'), (kind: 'map', id: 'm-1', page: null));
      expect(parseEmbed('map:m-1:3'), isNull);
      expect(parseEmbed('book:../x'), isNull);
      expect(parseEmbed('book:abc:x'), isNull);
      expect(parseEmbed('note:abc'), isNull);
    });

    test('embed tokens for linked resources', () {
      expect(
        embedToken(const LinkedResourceOut(resourceType: 'file', resourceId: 'f', isImage: true)),
        '[[image:f]]',
      );
      expect(
        embedToken(const LinkedResourceOut(resourceType: 'file', resourceId: 'f')),
        '[[file:f]]',
      );
      expect(
        embedToken(const LinkedResourceOut(resourceType: 'book', resourceId: 'b'), page: 4),
        '[[book:b:4]]',
      );
      expect(
        embedToken(const LinkedResourceOut(resourceType: 'map', resourceId: 'm')),
        '[[map:m]]',
      );
    });
  });

  group('segments', () {
    test('links become private-scheme markdown links', () {
      final s = wikiSegments('See [[Ruins:#Gate|the gate]] and [[map:m1]].');
      expect(s, hasLength(1));
      expect(
        s.single.markdown,
        'See [the gate](grimoire-wiki:${Uri.encodeComponent('Ruins:#Gate')}) and '
        '[embed](grimoire-embed:${Uri.encodeComponent('map:m1')}).',
      );
    });

    test('a link shows its title, not its id or heading', () {
      expect(wikiSegments('[[Ruins:id-x:#Gate]]').single.markdown, startsWith('[Ruins]('));
      expect(wikiSegments(r'[[Back\slash]]').single.markdown, startsWith(r'[Back\\slash]('));
    });

    test('secrets alone on a line or across lines are blocks; inline ones are marked', () {
      final s = wikiSegments('Intro\n\n||The steward lies.||\n\nThe ||duke|| knows.\n||a\nb||');
      expect(s.map((e) => e.secret), [false, true, false, true]);
      expect(s[1].markdown, 'The steward lies.');
      expect(s[2].markdown, '\n\nThe ${secretMark}duke$secretMark knows.\n');
      expect(s[3].markdown, 'a\nb');
    });

    test('a pipe after a backslash is literal', () {
      final s = wikiSegments(r'Not \|\|secret\|\| at all');
      expect(s.single.secret, isFalse);
      expect(s.single.markdown, isNot(contains(secretMark)));
    });

    test('code blocks keep their links and pipes', () {
      const body = 'Before\n```mermaid\nA[[Node]] ||--o{ B\nC ||x|| D\n```\n[[Ruins]]';
      final s = wikiSegments(body);
      expect(s, hasLength(1));
      expect(s.single.markdown, contains('A[[Node]] ||--o{ B\nC ||x|| D'));
      expect(s.single.markdown, contains('grimoire-wiki:Ruins'));
    });

    test('an unclosed fence runs to the end', () {
      final masked = maskFences('a\n~~~\n[[x]]');
      expect(masked.text, 'a\n0');
      expect(masked.restore(masked.text), 'a\n~~~\n[[x]]');
    });

    test('audio embeds, outside code', () {
      expect(audioEmbedIds('[[audio:a1]] [[audio: a2 |x]]\n```\n[[audio:no]]\n```'), ['a1', 'a2']);
    });
  });

  group('suggestions', () {
    final s = LinkSuggestions([
      const WikiPageTitleOut(
        id: 'p1',
        title: 'Boblin the Goblin',
        slug: 'boblin',
        headings: [WikiHeadingOut(text: 'Lair', level: 2)],
      ),
      const WikiPageTitleOut(
        id: 'p2',
        title: 'Ancient Ruins',
        slug: 'ancient-ruins',
        ambiguous: true,
        parentTitle: 'Northlands',
      ),
      const WikiPageTitleOut(id: 'p3', title: 'Goblin Camp', slug: 'goblin-camp'),
    ]);

    test('match the start of any word', () {
      expect(s.search('gob').map((e) => e.key), ['page:p1', 'head:p1:2:Lair', 'page:p3']);
      expect(s.search('lair').single.target, 'Boblin the Goblin:#Lair');
      expect(s.search('oblin'), isEmpty);
    });

    test('a shared title names its parent and pins its id', () {
      final hit = s.search('ruins').single;
      expect(hit.label, 'Ancient Ruins (Northlands)');
      expect(hit.target, 'Ancient Ruins:id-p2');
    });

    test('an empty query lists everything, up to the limit', () {
      expect(s.search('', limit: 2), hasLength(2));
    });

    test('the open [[ before the caret', () {
      expect(activeLinkQuery('See [[Gob', 9), (query: 'Gob', start: 4, end: 9));
      expect(activeLinkQuery('See [[Gob]] x', 13), isNull);
      expect(activeLinkQuery('[[a\nb', 5), isNull);
      expect(activeLinkQuery('none', 4), isNull);
    });
  });

  group('tree', () {
    final pages = [
      page('b', sort: 1),
      page('a', sort: 1),
      page('c', sort: 0),
      page('a1', parent: 'a'),
      page('a2', parent: 'a', sort: -1),
      page('a2x', parent: 'a2'),
      page('orphan', parent: 'unseen'),
    ];

    test('siblings sort by order, then title; an unseen parent counts as none', () {
      expect(orderedSiblings(pages, null).map((p) => p.id), ['c', 'orphan', 'a', 'b']);
      expect(orderedSiblings(pages, 'a').map((p) => p.id), ['a2', 'a1']);
    });

    test('descendants', () {
      expect(descendantIds('a', pages), {'a', 'a1', 'a2', 'a2x'});
    });

    test('moving before a note reorders its siblings', () {
      final plan = planMove(pages, 'b', 'c', DropWhere.before)!;
      expect(plan.parentId, isNull);
      expect(plan.order, ['b', 'c', 'orphan', 'a', 'a2', 'a2x', 'a1']);
    });

    test('moving after a note under another parent re-nests it', () {
      final plan = planMove(pages, 'c', 'a2', DropWhere.after)!;
      expect(plan.parentId, 'a');
      expect(plan.order, ['orphan', 'a', 'a2', 'a2x', 'c', 'a1', 'b']);
    });

    test('dropping inside puts it last under that note; on the list, last at the top', () {
      expect(planMove(pages, 'c', 'a2', DropWhere.inside)!.parentId, 'a2');
      final top = planMove(pages, 'a1', null, DropWhere.inside)!;
      expect(top.parentId, '');
      expect(top.order.last, 'a1');
    });

    test('a note never moves into itself or its subpages', () {
      expect(planMove(pages, 'a', 'a2x', DropWhere.inside), isNull);
      expect(planMove(pages, 'a', 'a', DropWhere.before), isNull);
      expect(planMove(pages, 'nope', 'a', DropWhere.before), isNull);
    });

    test('a long wiki starts collapsed, except above the open note', () {
      expect(defaultCollapsed(pages, null), isEmpty);
      final many = [
        page('root1'),
        page('root2'),
        page('mid', parent: 'root1'),
        page('leaf', parent: 'mid'),
        for (var i = 0; i < 25; i++) page('x$i', parent: 'root2'),
      ];
      expect(defaultCollapsed(many, null), {'root1', 'mid', 'root2'});
      expect(defaultCollapsed(many, 'leaf'), {'root2'});
    });
  });

  test('visibility labels follow the author', () {
    expect(visibilityLabel('gm', authorIsGm: true), 'GM only');
    expect(visibilityLabel('gm', authorIsGm: false), 'Self only');
    expect(visibilityLabel('group', authorIsGm: false), 'Public');
    expect(visibilityLabel('members', authorIsGm: true), 'Private');
  });

  test('a bulk delete deletes your own notes and hides the rest', () {
    final pages = [
      page('mine'),
      page('theirs', mine: false, canDelete: false),
      page('stub', mine: false, canDelete: true),
      page('kid', parent: 'theirs', mine: false),
      page('gone', mine: false, hidden: true),
    ];
    final plan = bulkPlan(pages, {'mine', 'theirs', 'stub', 'gone'}, shared: true);
    expect(plan.delete.map((p) => p.id), ['mine']);
    expect(plan.hide.map((p) => p.id), ['theirs', 'stub']);
    expect(plan.hiddenChildren, 1);
    expect(bulkPlan(pages, {'theirs'}, shared: false).hide, isEmpty);
  });

  group('saving', () {
    const stored = WikiPageFields(title: 'Ruins', body: 'old', parentId: 'p');

    test('content and settings change separately', () {
      expect(contentChanged(stored.copyWith(icon: 'skull'), stored), isTrue);
      expect(settingsChanged(stored.copyWith(icon: 'skull'), stored), isFalse);
      expect(settingsChanged(stored.copyWith(parentId: ''), stored), isTrue);
      // A share list means nothing until the note is private.
      expect(settingsChanged(stored.copyWith(sharedIds: {'u'}), stored), isFalse);
      expect(
        settingsChanged(stored.copyWith(visibility: 'members', sharedIds: {'u'}), stored),
        isTrue,
      );
    });

    test('a new note: an autosave is for its author alone', () {
      final f = stored.copyWith(title: ' ', visibility: 'members', sharedIds: {'u'});
      final saved = createPayload(f, pageType: 'session');
      expect(saved.title, 'Untitled');
      expect(saved.visibility, 'members');
      expect(saved.sharedUserIds, ['u']);
      expect(saved.pageType, 'session');
      final auto = createPayload(f, autosave: true);
      expect(auto.visibility, 'gm');
      expect(auto.sharedUserIds, isEmpty);
      expect(auto.autosave, isTrue);
    });

    test('Save sends the text and only the settings that changed', () {
      final same = savePayload(stored.copyWith(body: 'new'), stored);
      expect(same.body, 'new');
      expect(same.parentId, isNull);
      expect(same.visibility, isNull);
      expect(same.sharedUserIds, isNull);
      final moved = savePayload(
        stored.copyWith(parentId: '', visibility: 'members', writeIds: {'w'}),
        stored,
      );
      expect(moved.parentId, '');
      expect(moved.visibility, 'members');
      expect(moved.sharedUserIds, isNull);
      expect(moved.sharedWriteUserIds, ['w']);
    });

    test('an autosave sends what changed and the text it started from', () {
      final p = autosavePayload(stored.copyWith(body: 'new'), stored);
      expect(p.autosave, isTrue);
      expect(p.body, 'new');
      expect(p.baseBody, 'old');
      expect(p.title, isNull);
      final t = autosavePayload(stored.copyWith(title: 'Tomb'), stored);
      expect(t.title, 'Tomb');
      expect(t.body, isNull);
      expect(t.baseBody, isNull);
    });

    test('fields survive a round trip through JSON', () {
      final f = stored.copyWith(visibility: 'members', sharedIds: {'a'}, writeIds: {'a'});
      final back = WikiPageFields.fromJson(f.toJson());
      expect(contentChanged(back, f) || settingsChanged(back, f), isFalse);
    });

    test('fields of a stored note', () {
      const detail = WikiPageDetailOut(
        id: 'p1',
        title: 'Ruins',
        body: 'x',
        visibility: 'members',
        sharedUserIds: ['a'],
        sharedWriteUserIds: ['a'],
      );
      final f = WikiPageFields.of(detail);
      expect(f.parentId, '');
      expect(f.sharedIds, {'a'});
      expect(f.icon, '');
    });
  });

  group('map pages', () {
    const stored = WikiPageFields(title: 'Coast');
    const lib = MapChoice.library('m1', 'coast.png');
    const file = MapChoice.file('f1', 'coast.png');

    test('a new map page sends its picture, by source', () {
      final made = createPayload(stored.copyWith(map: lib), pageType: 'map');
      expect(made.pageType, 'map');
      expect(made.mapId, 'm1');
      expect(made.mapFileId, isNull);
      final auto = createPayload(stored.copyWith(map: file), pageType: 'map', autosave: true);
      expect(auto.mapFileId, 'f1');
      expect(auto.mapId, isNull);
    });

    test('a picture is content, and travels only when it changed', () {
      final picked = stored.copyWith(map: lib);
      expect(contentChanged(picked, stored), isTrue);
      expect(settingsChanged(picked, stored), isFalse);
      // The name is only shown: the same map under another name is unchanged.
      expect(
        contentChanged(stored.copyWith(map: const MapChoice.library('m1', 'x')), picked),
        isFalse,
      );
      expect(
        contentChanged(stored.copyWith(map: const MapChoice.file('m1', 'coast.png')), picked),
        isTrue,
      );
      expect(savePayload(picked, picked).mapId, isNull);
      expect(autosavePayload(picked, picked).mapId, isNull);
      expect(savePayload(stored.copyWith(map: file), picked).mapFileId, 'f1');
      final auto = autosavePayload(stored.copyWith(map: lib), stored);
      expect(auto.mapId, 'm1');
      expect(auto.body, isNull);
    });

    test('a picked map survives a draft', () {
      final back = WikiPageFields.fromJson(stored.copyWith(map: file).toJson());
      expect(back.map, file);
      expect(back.map!.name, 'coast.png');
      expect(WikiPageFields.fromJson(stored.toJson()).map, isNull);
      expect(MapChoice.fromJson({'source': 'elsewhere', 'id': 'x'}), isNull);
      expect(lib.asMap.source, 'library');
    });

    test('image maps by name', () {
      expect(isImageMapName('Coast.JPEG'), isTrue);
      expect(isImageMapName('coast.webp'), isTrue);
      expect(isImageMapName('coast.pdf'), isFalse);
      expect(isImageMapName(null), isFalse);
    });

    test('a pin goes by its label, else its note', () {
      expect(pinName(const WikiMapPinOut(label: 'Gate', targetTitle: 'Keep')), 'Gate');
      expect(pinName(const WikiMapPinOut(targetTitle: 'Keep')), 'Keep');
      expect(pinName(const WikiMapPinOut()), '');
    });

    test('arrow keys nudge a pin, and keep it on the map', () {
      expect(nudgePin((x: 0.5, y: 0.5), 1, 0), (x: 0.51, y: 0.5));
      expect(nudgePin((x: 0.5, y: 0.5), 0, -1, big: true), (x: 0.5, y: 0.45));
      expect(nudgePin((x: 0.99, y: 0.02), 1, -1, big: true), (x: 1.0, y: 0.0));
    });

    test('a pin links a listed note by title, makes a new one, or none', () {
      final pages = [page('k', title: 'Keep'), page('map', title: 'Coast')];
      final linked = pinPayload(
        label: ' Gate ',
        target: 'keep',
        icon: '',
        iconColor: '',
        pages: pages,
        mapPageId: 'map',
      );
      expect(linked.label, 'Gate');
      expect(linked.targetPageId, 'k');
      expect(linked.targetTitle, isNull);
      expect(linked.visibility, isNull);
      // The map page itself is never a target: its title makes a new note.
      final self = pinPayload(
        label: '',
        target: 'Coast',
        icon: '',
        iconColor: '',
        pages: pages,
        mapPageId: 'map',
        gmOnly: true,
      );
      expect(self.targetPageId, isNull);
      expect(self.targetTitle, 'Coast');
      expect(self.visibility, 'gm');
      final none = pinPayload(
        label: '',
        target: '  ',
        icon: 'castle',
        iconColor: '',
        pages: pages,
        mapPageId: 'map',
        gmOnly: false,
      );
      expect(none.targetPageId, '');
      expect(none.targetTitle, isNull);
      expect(none.visibility, 'page');
      expect(none.icon, 'castle');
    });
  });

  test('line differences', () {
    expect(diffLines('a\nb\nc', 'a\nB\nc'), [
      (kind: DiffKind.same, text: 'a'),
      (kind: DiffKind.remove, text: 'b'),
      (kind: DiffKind.add, text: 'B'),
      (kind: DiffKind.same, text: 'c'),
    ]);
    expect(diffLines('x', 'x\ny')!.map((l) => l.kind), [DiffKind.same, DiffKind.add]);
    final big = List.generate(2001, (i) => '$i').join('\n');
    final other = List.generate(2001, (i) => 'x$i').join('\n');
    expect(diffLines(big, other), isNull);
  });
}

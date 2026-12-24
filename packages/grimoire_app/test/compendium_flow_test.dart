import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> sys(
  String id,
  String name, {
  int books = 2,
  String container = '',
  int children = 0,
  String? parent,
  List<String> genres = const [],
  int? year,
}) => {
  'id': id,
  'name': name,
  'book_count': books,
  'child_count': children,
  'collection_book_count': 0,
  'collection_page_count': 0,
  'container_kind': container,
  'game_type': 'ttrpg',
  'parent_id': parent,
  'genres': genres,
  'year': year,
};

Map<String, Object?> entry(String type, String id, String name, Map<String, Object?> data) => {
  'content_type': type,
  'entry_id': id,
  'name': name,
  'display': '${data['level'] ?? ''}',
  'origin': 'pack:srd',
  'data': data,
  'schema_id': 'dnd5e',
  'source': 'SRD 5.1',
  'ruleset': false,
  'ruleset_name': '',
  'owner_name': '',
};

const _spellType = {
  'name': 'spell',
  'label': 'Spell',
  'label_plural': 'Spells',
  'icon': 'wand',
  'identity_field': 'name',
  'compact_display': '',
  'filter_fields': ['school', 'level'],
  'filter_depends': <String, String>{},
  'fields': {
    'name': {'type': 'text', 'label': 'Name'},
    'school': {'type': 'select', 'label': 'School'},
    'level': {'type': 'number', 'label': 'Level'},
    'text': {'type': 'textarea', 'label': 'Description'},
  },
};

const _itemType = {
  'name': 'item',
  'label': 'Item',
  'label_plural': 'Items',
  'icon': 'box',
  'identity_field': 'name',
  'compact_display': '',
  'filter_fields': <String>[],
  'fields': {
    'name': {'type': 'text', 'label': 'Name'},
  },
};

Future<FakeGrimoire> open(
  WidgetTester tester, {
  required List<Map<String, Object?>> systems,
  String system = 'D&D 5e',
  String role = 'admin',
  void Function(FakeGrimoire)? setUp,
}) async {
  useDesktopWindow(tester);
  tester.view.physicalSize = const Size(1400, 1800);
  final s = FakeGrimoire(systems: systems);
  s.me = {...s.me, 'role': role};
  setUp?.call(s);
  await tester.pumpWidget(
    testApp(
      store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
      servers: {'home.example': s},
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(system).first);
  await tester.pumpAndSettle();
  return s;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> pick(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void compendium(FakeGrimoire s, {int spells = 3}) {
  s.compendium
    ..types['5e'] = [_spellType, _itemType]
    ..entries['5e'] = {
      'spell': [
        entry('spell', 'fireball', 'Fireball', {
          'school': 'Evocation',
          'level': 3,
          'text': 'A bright streak flashes.',
        }),
        entry('spell', 'shield', 'Shield', {'school': 'Abjuration', 'level': 1}),
        entry('spell', 'firebolt', 'Fire Bolt', {'school': 'Evocation', 'level': 0}),
        for (var i = 3; i < spells; i++)
          entry('spell', 'x$i', 'Extra Spell $i', {'school': 'Illusion', 'level': 2}),
      ],
      'item': [entry('item', 'rope', 'Rope', const {})],
    }
    ..packs['5e'] = ['srd'];
}

void main() {
  final fiveE = [sys('5e', 'D&D 5e')];

  testWidgets('no compendium, no tabs', (tester) async {
    await open(tester, systems: fiveE);
    expect(find.byKey(const Key('system-tabs')), findsNothing);
  });

  testWidgets('the compendium: its types, a type searched and filtered, an entry', (tester) async {
    final s = await open(tester, systems: fiveE, setUp: compendium);
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    expect(find.text('Spells'), findsOneWidget);
    expect(find.text('3 entries'), findsOneWidget);
    expect(find.text('1 entry'), findsOneWidget);
    expect(find.textContaining('Made by someone · CC BY 4.0'), findsOneWidget);
    expect(find.byKey(const Key('shelf-total')), findsNothing, reason: 'the shelf steps aside');

    await tapKey(tester, 'type-spell');
    expect(find.byKey(const Key('entry-fireball')), findsOneWidget);
    expect(find.byKey(const Key('entry-shield')), findsOneWidget);
    await pick(tester, 'facet-school', 'Evocation (2)');
    expect(find.byKey(const Key('entry-shield')), findsNothing);
    expect(s.compendium.browsed.last['filter[school]'], 'Evocation');
    await tester.enterText(find.byKey(const Key('compendium-type-search')), 'bolt');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entry-fireball')), findsNothing);
    expect(find.byKey(const Key('entry-firebolt')), findsOneWidget);

    await tapKey(tester, 'entry-firebolt');
    expect(find.byKey(const Key('entry-name')), findsOneWidget);
    expect(find.text('Fire Bolt'), findsOneWidget);
    expect(find.text('Evocation'), findsOneWidget);
    await tapKey(tester, 'compendium-back');
    expect(find.byKey(const Key('compendium-type-search')), findsOneWidget);
    await tapKey(tester, 'compendium-back');
    expect(find.byKey(const Key('type-spell')), findsOneWidget);

    // Back to the books.
    await tester.tap(find.byKey(const Key('tab-books')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shelf-total')), findsOneWidget);
  });

  testWidgets('a search across every type, and paging a long one', (tester) async {
    final s = await open(tester, systems: fiveE, setUp: (s) => compendium(s, spells: 60));
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('compendium-search')), 'ro');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('result-item-rope')), findsOneWidget);
    await tapKey(tester, 'result-item-rope');
    expect(find.byKey(const Key('entry-name')), findsOneWidget);
    await tapKey(tester, 'compendium-back');

    await tapKey(tester, 'compendium-back');
    await tapKey(tester, 'type-spell');
    expect(find.text('Page 1 of 2'), findsOneWidget);
    await tapKey(tester, 'compendium-next');
    expect(find.text('Page 2 of 2'), findsOneWidget);
    expect(s.compendium.browsed.last['page'], '2');
  });

  testWidgets('a GM links packs and sheets; a player cannot', (tester) async {
    final s = await open(
      tester,
      systems: fiveE,
      role: 'gm',
      setUp: (s) {
        compendium(s);
        s.catalogue.packs.addAll([
          {'pack_id': 'srd', 'name': 'SRD', 'entry_count': 300},
          {'pack_id': 'homebrew', 'name': 'Homebrew', 'entry_count': 12},
        ]);
        s.sheets['dnd5e'] = {'schema_id': 'dnd5e', 'name': 'D&D 5e Sheet', 'system': 'D&D 5e'};
      },
    );
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'compendium-links');
    expect(tester.widget<CheckboxListTile>(find.byKey(const Key('pack-link-srd'))).value, isTrue);
    await tapKey(tester, 'pack-link-homebrew');
    expect(s.compendium.packs['5e'], ['srd', 'homebrew']);
    expect(s.compendium.sheets['5e'], isNull, reason: 'only what changed is sent');
    await tapKey(tester, 'sheet-link-dnd5e');
    expect(s.compendium.sheets['5e'], ['dnd5e']);
    await tapKey(tester, 'compendium-links-done');

    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      systems: fiveE,
      role: 'player',
      setUp: (s) => compendium(s..compendium.canEdit = false),
    );
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('compendium-links')), findsNothing);
  });

  testWidgets('a compendium with only a pack linked still has its tab', (tester) async {
    await open(tester, systems: fiveE, setUp: (s) => s.compendium.packs['5e'] = ['srd']);
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing is in this compendium yet.'), findsOneWidget);
  });

  testWidgets('a filter that narrows within another waits for it, and clears with it', (
    tester,
  ) async {
    final s = await open(
      tester,
      systems: fiveE,
      setUp: (s) => s.compendium
        ..types['5e'] = [
          {
            ..._itemType,
            'name': 'subclass',
            'label_plural': 'Subclasses',
            'filter_fields': ['class', 'subclass_of'],
            'filter_depends': {'subclass_of': 'class'},
            'fields': {
              'class': {'type': 'select', 'label': 'Class'},
              'subclass_of': {'type': 'select', 'label': 'Path'},
            },
          },
        ]
        ..entries['5e'] = {
          'subclass': [
            entry('subclass', 'berserker', 'Berserker', {
              'class': 'Barbarian',
              'subclass_of': 'Rage',
            }),
            entry('subclass', 'totem', 'Totem', {'class': 'Barbarian', 'subclass_of': 'Spirit'}),
            entry('subclass', 'evoker', 'Evoker', {'class': 'Wizard', 'subclass_of': 'School'}),
          ],
        },
    );
    await tester.tap(find.byKey(const Key('tab-compendium')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'type-subclass');
    DropdownButtonFormField<String?> facet(String f) =>
        tester.widget<DropdownButtonFormField<String?>>(find.byKey(Key('facet-$f')));
    expect(facet('subclass_of').onChanged, isNull, reason: 'waits for a class');
    await pick(tester, 'facet-class', 'Barbarian (2)');
    expect(facet('subclass_of').onChanged, isNotNull);
    await pick(tester, 'facet-subclass_of', 'Rage (1)');
    expect(find.byKey(const Key('entry-totem')), findsNothing);
    expect(s.compendium.browsed.last['filter[subclass_of]'], 'Rage');
    // Another class: the path chosen within the old one goes.
    await pick(tester, 'facet-class', 'Any');
    expect(s.compendium.browsed.last.containsKey('filter[subclass_of]'), isFalse);
    expect(find.byKey(const Key('entry-evoker')), findsOneWidget);
  });

  testWidgets('a container: its games searched, sorted and filtered', (tester) async {
    await open(
      tester,
      system: 'Dungeons & Dragons',
      systems: [
        sys('dnd', 'Dungeons & Dragons', books: 0, container: 'parent', children: 3),
        sys('5e', 'D&D 5e', parent: 'dnd', year: 2014, genres: ['Fantasy']),
        sys('4e', 'D&D 4e', parent: 'dnd', year: 2008, genres: ['Fantasy']),
        sys('bx', 'B/X', parent: 'dnd', year: 1981, genres: ['Old school']),
      ],
      setUp: (s) => s.systems.first['children'] = [for (final c in s.systems.skip(1)) c],
    );
    expect(find.text('D&D 5e'), findsOneWidget);
    expect(find.byKey(const Key('children-count')), findsOneWidget);
    expect(find.text('Shared books'), findsNothing, reason: 'it has no books of its own');
    await pick(tester, 'sort', 'Sort: Year');
    final ys = [
      for (final n in ['B/X', 'D&D 4e', 'D&D 5e']) tester.getTopLeft(find.text(n)).dx,
    ];
    expect(ys, orderedEquals([...ys]..sort()));
    await tester.enterText(find.byKey(const Key('children-search')), '5e');
    await tester.pumpAndSettle();
    expect(find.text('D&D 4e'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('children-count'))).data, '1 of 3');
  });
}

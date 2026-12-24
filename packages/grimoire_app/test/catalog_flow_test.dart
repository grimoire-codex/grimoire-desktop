import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// A small sheet with one pick, one list of picks, and a value derived from them.
Map<String, Object?> kitSheet() => {
  'id': 'kit',
  'schema_id': 'kit',
  'name': 'Kit',
  'document': {
    'id': 'kit',
    'name': 'Kit',
    'fields': {
      'klass': {
        'type': 'content_ref',
        'label': 'Class',
        'content_type': 'class',
        'allow_freeform': true,
        'on_pick': [
          {'grant': 'features', 'from': 'features'},
          {'choose': 'skills', 'count': 'skill_choices', 'from': 'skill_options'},
        ],
      },
      'skills': {
        'type': 'multiselect',
        'label': 'Skills',
        'options': [
          {'value': 'arcana', 'label': 'Arcana'},
          {'value': 'history', 'label': 'History'},
          {'value': 'insight', 'label': 'Insight'},
          {'value': 'athletics', 'label': 'Athletics'},
        ],
      },
      'features': {'type': 'content_list', 'label': 'Features', 'content_type': 'feature'},
      'spells': {
        'type': 'content_list',
        'label': 'Spells',
        'content_type': 'spell',
        'allow_freeform': true,
        'display_columns': ['level'],
        'entry_note': "concat('Lv ', entry.level)",
        'per_entry_fields': {
          'prepared': {'type': 'checkbox', 'label': 'Prepared', 'default': false},
          'uses': {'type': 'number', 'label': 'Uses', 'default_from': 'row.level * 2'},
        },
      },
    },
    'computed': {
      'spell_levels': {'label': 'Spell levels', 'formula': "sum_refs(spells, 'level')"},
    },
    'content_types': {
      'class': {
        'label': 'Class',
        'label_plural': 'Classes',
        'fields': {
          'name': {'type': 'text', 'label': 'Name'},
          'hit_die': {'type': 'number', 'label': 'Hit die'},
        },
      },
      'spell': {
        'label': 'Spell',
        'label_plural': 'Spells',
        'fields': {
          'name': {'type': 'text', 'label': 'Name'},
          'level': {'type': 'number', 'label': 'Level'},
          'school': {'type': 'text', 'label': 'School'},
        },
      },
    },
  },
};

Map<String, Object?> spell(String id, String name, int level, String school) => {
  'entry_id': id,
  'source': 'srd',
  'name': name,
  'content_type': 'spell',
  'data': {'name': name, 'level': level, 'school': school},
  'display': 'Level $level $school',
};

FakeGrimoire server() {
  final s = FakeGrimoire();
  s.sheets['kit'] = kitSheet();
  s.characters['c1'] = {
    'id': 'c1',
    'name': 'Wren',
    'schema_ref': 'kit',
    'schema_name': 'Kit',
    'data': <String, Object?>{},
    'editable': true,
    'owned': true,
    'status': 'active',
  };
  s.catalog['spell'] = [
    spell('fireball', 'Fireball', 3, 'Evocation'),
    spell('shield', 'Shield', 1, 'Abjuration'),
    spell('sleep', 'Sleep', 1, 'Enchantment'),
  ];
  s.catalog['class'] = [
    {
      'entry_id': 'wizard',
      'source': 'srd',
      'name': 'Wizard',
      'content_type': 'class',
      'data': {
        'name': 'Wizard',
        'hit_die': 6,
        'features': ['arcane-recovery'],
        'skill_choices': 2,
        'skill_options': ['arcana', 'history', 'insight'],
      },
    },
    {
      'entry_id': 'fighter',
      'source': 'srd',
      'name': 'Fighter',
      'content_type': 'class',
      'data': {
        'name': 'Fighter',
        'hit_die': 10,
        'features': ['second-wind'],
        'skill_choices': 1,
        'skill_options': ['athletics', 'insight'],
      },
    },
  ];
  s.catalog['feature'] = [
    for (final (id, name) in [
      ('arcane-recovery', 'Arcane Recovery'),
      ('second-wind', 'Second Wind'),
    ])
      {
        'entry_id': id,
        'source': 'srd',
        'name': name,
        'content_type': 'feature',
        'data': {'name': name},
      },
  ];
  return s;
}

Future<void> openWren(WidgetTester tester, FakeGrimoire s) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Characters'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Wren'));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pick spells from the catalog: they start their notes and feed formulas', (
    tester,
  ) async {
    final s = server();
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('browse-spells')));
    await tester.pumpAndSettle();

    expect(find.text('Spells'), findsWidgets);
    expect(find.text('3 entries'), findsOneWidget);
    expect(find.text('Lv 3', findRichText: true), findsNothing);
    expect(find.textContaining('Lv 3', findRichText: true), findsOneWidget, reason: 'entry_note');
    expect(find.text('Level 3 Evocation'), findsOneWidget, reason: 'the compact display');

    // Two picks without closing: the browser stays open for a list.
    await tester.tap(find.byKey(const Key('add-fireball')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-shield')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-fireball')), findsNothing, reason: 'shown as added');
    expect(find.byTooltip('Already added'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await save(tester);

    final spells = (s.characterPuts.last['data']! as Map)['spells']! as List;
    expect(spells, [
      {
        '_ref': 'fireball',
        '_source': 'srd',
        '_per': {'prepared': false, 'uses': 6},
      },
      {
        '_ref': 'shield',
        '_source': 'srd',
        '_per': {'prepared': false, 'uses': 2},
      },
    ]);
    // The fake server sends no resolved entries back: the picks themselves
    // carry the names and levels the sheet shows.
    expect(find.text('Fireball', findRichText: true), findsOneWidget);
    expect(find.text('Shield', findRichText: true), findsOneWidget);
    expect(find.text('4'), findsOneWidget, reason: 'spell levels: 3 + 1');
  });

  testWidgets('search and filter narrow the catalog on the server', (tester) async {
    final s = server();
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('browse-spells')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('catalog-search')), 'sh');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Shield', findRichText: true), findsOneWidget);
    expect(find.textContaining('Fireball', findRichText: true), findsNothing);
    expect(s.requests.last.url.queryParameters['search'], 'sh');

    await tester.enterText(find.byKey(const Key('catalog-search')), '');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('facet-level')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 (2)').last);
    await tester.pumpAndSettle();
    expect(s.requests.last.url.queryParameters['filter[level]'], '1');
    expect(find.textContaining('Shield', findRichText: true), findsOneWidget);
    expect(find.textContaining('Sleep', findRichText: true), findsOneWidget);
    expect(find.textContaining('Fireball', findRichText: true), findsNothing);

    // An entry opens to show its own properties.
    await tester.tap(find.textContaining('Sleep', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Enchantment'), findsOneWidget);
  });

  testWidgets('a single pick closes the browser, and can be changed or cleared', (tester) async {
    final s = server();
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('browse-klass')));
    await tester.pumpAndSettle();
    expect(find.text('Classes'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-wizard')));
    await tester.pumpAndSettle();
    expect(find.text('Classes'), findsNothing, reason: 'closed on the pick');
    await tester.tap(find.text('Choose later')); // the wizard's skills
    await tester.pumpAndSettle();
    expect(find.text('Wizard', findRichText: true), findsOneWidget);
    await save(tester);
    expect((s.characterPuts.last['data']! as Map)['klass'], {'_ref': 'wizard', '_source': 'srd'});

    await tester.tap(find.byTooltip('Clear'));
    await save(tester);
    expect((s.characterPuts.last['data']! as Map)['klass'], isNull);
  });

  testWidgets('write your own: a freeform entry is named in place', (tester) async {
    final s = server();
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('freeform-spells')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Custom entry').first, 'Glimmer');
    await tester.pump();
    // The new entry opens on its details: the content type's own fields.
    expect(find.text('School'), findsOneWidget);
    await save(tester);
    final spells = (s.characterPuts.last['data']! as Map)['spells']! as List;
    expect(spells.single, {
      '_inline': true,
      'name': 'Glimmer',
      // A freeform spell has no level, which reads as 0.
      '_per': {'prepared': false, 'uses': 0},
    });
  });

  testWidgets('a reference nothing installed provides still shows what was picked', (tester) async {
    final s = server();
    (s.characters['c1']!['data']! as Map)['spells'] = [
      {'_ref': 'gone-spell', '_source': 'old'},
    ];
    await openWren(tester, s);
    expect(find.textContaining('gone-spell', findRichText: true), findsOneWidget);
    expect(find.textContaining('not installed', findRichText: true), findsOneWidget);
  });

  testWidgets('picking a class grants its features and asks for its skills', (tester) async {
    final s = server();
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('browse-klass')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-wizard')));
    await tester.pumpAndSettle();

    // The grant: a reference, since the catalog has the feature as a feature.
    expect(find.text('Arcane Recovery', findRichText: true), findsOneWidget);
    // The choice: two of the class's three skills, by the sheet's labels.
    expect(find.byKey(const Key('choice-dialog')), findsOneWidget);
    expect(find.text('Choose 2 options'), findsOneWidget);
    expect(find.text('From your Class'), findsOneWidget);
    await tester.tap(find.byKey(const Key('choice-arcana')));
    await tester.tap(find.byKey(const Key('choice-insight')));
    await tester.pump();
    final third = tester.widget<CheckboxListTile>(find.byKey(const Key('choice-history')));
    expect(third.onChanged, isNull, reason: 'two is the most it allows');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('choice-dialog')), findsNothing);
    await save(tester);

    var data = s.characters['c1']!['data']! as Map;
    expect(data['klass'], {'_ref': 'wizard', '_source': 'srd'});
    expect(data['features'], [
      {'_ref': 'arcane-recovery', '_source': 'srd'},
    ]);
    expect(data['skills'], ['arcana', 'insight']);
    expect(data['_granted'], {
      'klass': {
        'features': ['arcane-recovery'],
        'skills': ['arcana', 'insight'],
      },
    });

    // Changing class takes the wizard's grants and chosen skills back off.
    await tester.tap(find.byKey(const Key('browse-klass')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-fighter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('choice-insight')), findsOneWidget, reason: "the fighter's choice");
    await tester.tap(find.text('Choose later'));
    await tester.pumpAndSettle();
    await save(tester);
    data = s.characters['c1']!['data']! as Map;
    expect(data['features'], [
      {'_ref': 'second-wind', '_source': 'srd'},
    ]);
    expect(data['skills'], isEmpty);
    expect(find.text('Arcane Recovery', findRichText: true), findsNothing);

    // Clearing the pick takes everything back.
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await save(tester);
    data = s.characters['c1']!['data']! as Map;
    expect(data['features'], isEmpty);
    expect(data['_granted'], isEmpty);
  });

  testWidgets('a skill the character already has is shown as had, and left alone', (tester) async {
    final s = server();
    (s.characters['c1']!['data']! as Map)['skills'] = ['arcana'];
    await openWren(tester, s);
    await tester.tap(find.byKey(const Key('browse-klass')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-wizard')));
    await tester.pumpAndSettle();
    final had = tester.widget<CheckboxListTile>(find.byKey(const Key('choice-arcana')));
    expect((had.value, had.onChanged), (true, null));
    expect(find.textContaining('already have', findRichText: true), findsOneWidget);
  });
}

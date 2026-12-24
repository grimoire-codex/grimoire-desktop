import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> node(String tag, [Map<String, String> attrs = const {}]) => {
  'tag': tag,
  'attrs': attrs,
  'children': <Object?>[],
};

/// A sheet whose level-up is a paged prompt, whose class pick asks for skills
/// in a prompt, and whose new characters start with the level-up.
Map<String, Object?> heroSheet() => {
  'id': 'hero',
  'schema_id': 'hero',
  'name': 'Hero',
  'document': {
    'id': 'hero',
    'name': 'Hero',
    'fields': {
      'level': {'type': 'number', 'label': 'Level'},
      'hp_max': {'type': 'number', 'label': 'Max HP'},
      'strength': {'type': 'number', 'label': 'Strength', 'default': 10},
      'dexterity': {'type': 'number', 'label': 'Dexterity', 'default': 10},
      'skills': {
        'type': 'multiselect',
        'label': 'Skills',
        'options': [
          {'value': 'arcana', 'label': 'Arcana'},
          {'value': 'history', 'label': 'History'},
          {'value': 'stealth', 'label': 'Stealth'},
        ],
      },
      'klass': {
        'type': 'content_ref',
        'label': 'Class',
        'content_type': 'class',
        'on_pick': [
          {'prompt': 'class_skills'},
        ],
      },
      'feats': {'type': 'content_list', 'label': 'Feats', 'content_type': 'feat'},
    },
    'content_types': {
      'class': {
        'label': 'Class',
        'label_plural': 'Classes',
        'fields': {
          'name': {'type': 'text'},
        },
      },
      'feat': {
        'label': 'Feat',
        'label_plural': 'Feats',
        'fields': {
          'name': {'type': 'text'},
          'description': {'type': 'textarea', 'label': 'Description'},
        },
      },
    },
    'prompts': {
      'level_up': {
        'label': 'Level up',
        'paged': true,
        'steps': [
          {
            'key': 'hp',
            'type': 'number',
            'label': 'Hit points',
            'default': '5',
            'average': '4',
            'min': 1,
            'max': 10,
            'page': 'hp',
          },
          {
            'key': 'kind',
            'type': 'select',
            'label': 'Improvement',
            'options': [
              {'value': 'asi', 'label': 'Ability increase'},
              {'value': 'feat', 'label': 'Feat'},
            ],
            'page': 'improve',
          },
          {
            'key': 'asi',
            'type': 'distribute',
            'label': 'Increase',
            'options': ['strength', 'dexterity'],
            'patterns': ['2', '1,1'],
            'visible_if': "answer.kind == 'asi'",
            'page': 'improve',
          },
          {
            'key': 'feat',
            'type': 'entry',
            'label': 'Feat',
            'content_type': 'feat',
            'visible_if': "answer.kind == 'feat'",
            'page': 'improve',
          },
        ],
        'apply': [
          {'set': 'level', 'to': 'level + 1'},
          {'set': 'hp_max', 'to': 'hp_max + answer.hp'},
          {'set': 'strength', 'to': 'strength + answer.asi.strength'},
          {'set': 'dexterity', 'to': 'dexterity + answer.asi.dexterity'},
          {'pick': 'feats', 'entry': 'answer.feat'},
        ],
      },
      'origin': {
        'label': 'Origin',
        'steps': [
          {
            'key': 'home',
            'type': 'select',
            'label': 'Home',
            'options': ['Hills', 'Coast'],
          },
        ],
        'apply': [
          {'set': 'hp_max', 'to': 'hp_max + 1'},
          {'prompt': 'level_up'},
        ],
      },
      'class_skills': {
        'label': 'Class skills',
        'steps': [
          {
            'key': 'skills',
            'type': 'choose',
            'label': 'Skills',
            'target': 'skills',
            'count': 2,
            'options': 'row.skill_options',
          },
        ],
        'apply': [
          {'add': 'skills', 'values': 'answer.skills'},
        ],
      },
    },
    'start_prompt': {'prompt': 'level_up', 'when': 'level == 0'},
    'actions': [
      {
        'name': 'gain_level',
        'label': 'Gain a level',
        'steps': [
          {'prompt': 'level_up'},
        ],
      },
    ],
    'layout_ast': [
      for (final f in ['level', 'hp_max', 'strength', 'dexterity', 'skills', 'klass', 'feats'])
        node('g-field', {'name': f}),
      node('g-action', {'name': 'gain_level'}),
      node('g-action', {'prompt': 'class_skills', 'label': 'Choose skills again'}),
      node('g-action', {'prompt': 'origin', 'label': 'Origin'}),
    ],
  },
};

FakeGrimoire server(Map<String, Object?> data) {
  final s = FakeGrimoire()..sheets['hero'] = heroSheet();
  s.characters['c1'] = {
    'id': 'c1',
    'name': 'Ash',
    'schema_ref': 'hero',
    'schema_name': 'Hero',
    'data': data,
    'editable': true,
    'owned': true,
    'status': 'active',
  };
  s.catalog['feat'] = [
    for (final (id, name) in [('alert', 'Alert'), ('lucky', 'Lucky')])
      {
        'entry_id': id,
        'source': 'srd',
        'name': name,
        'content_type': 'feat',
        'data': {'name': name, 'description': '$name, as the rules say.'},
      },
  ];
  s.catalog['class'] = [
    {
      'entry_id': 'wizard',
      'source': 'srd',
      'name': 'Wizard',
      'content_type': 'class',
      'data': {
        'name': 'Wizard',
        'skill_options': ['arcana', 'history', 'stealth'],
      },
    },
  ];
  return s;
}

Future<void> openAsh(WidgetTester tester, FakeGrimoire s) async {
  useDesktopWindow(tester);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Characters'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ash'));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
}

Map<Object?, Object?> saved(FakeGrimoire s) => s.characters['c1']!['data']! as Map;

void main() {
  testWidgets('a new character starts with its level-up, page by page, a feat picked', (
    tester,
  ) async {
    final s = server({'level': 0, 'hp_max': 0});
    await openAsh(tester, s);
    expect(find.byKey(const Key('prompt-dialog')), findsOneWidget, reason: 'the start prompt');
    expect(find.text('Page 1 of 2'), findsOneWidget);
    // The number starts from its default; the average replaces it.
    expect(find.widgetWithText(TextField, '5'), findsOneWidget);
    await tester.tap(find.text('Use average (4)'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-next')));
    await tester.pumpAndSettle();

    expect(find.text('Page 2 of 2 · improve'), findsNothing);
    final done = tester.widget<FilledButton>(find.byKey(const Key('prompt-confirm')));
    expect(done.onPressed, isNull, reason: 'nothing chosen yet');
    await tester.tap(find.byKey(const Key('prompt-kind-feat')));
    await tester.pumpAndSettle();
    // The feat step shows only for a feat, its catalog read from the server.
    await tester.tap(find.byKey(const Key('prompt-feat-alert')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prompt-dialog')), findsNothing);
    await save(tester);

    final data = saved(s);
    expect(data['level'], 1);
    expect(data['hp_max'], 4);
    expect(data['feats'], [
      {'_ref': 'alert', '_source': 'srd'},
    ]);
  });

  testWidgets('an ability increase spreads points in an allowed pattern', (tester) async {
    final s = server({'level': 3, 'hp_max': 20});
    await openAsh(tester, s);
    expect(find.byKey(const Key('prompt-dialog')), findsNothing, reason: 'past level 0');
    await tester.tap(find.byKey(const Key('action-gain_level')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prompt-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prompt-kind-asi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prompt-asi-strength-more')));
    await tester.pump();
    final done = tester.widget<FilledButton>(find.byKey(const Key('prompt-confirm')));
    expect(done.onPressed, isNull, reason: '+1 alone is no pattern');
    await tester.tap(find.byKey(const Key('prompt-asi-strength-more')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-confirm')));
    await tester.pumpAndSettle();
    await save(tester);
    final data = saved(s);
    expect((data['level'], data['hp_max'], data['strength']), (4, 25, 12));
  });

  testWidgets('a pick opens its prompt with the entry as row; put off, it waits', (tester) async {
    final s = server({'level': 1});
    await openAsh(tester, s);
    await tester.tap(find.byKey(const Key('browse-klass')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-wizard')));
    await tester.pumpAndSettle();
    expect(find.text('Class skills'), findsOneWidget);
    expect(find.text('From your Class'), findsOneWidget);
    await tester.tap(find.text('Choose later'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved(s)['_pending_prompts'], [
      {'prompt': 'class_skills', 'source': 'klass', 'ref': 'wizard'},
    ]);
    expect(find.byKey(const Key('choices-to-make')), findsOneWidget);

    // Opened again, with the class read anew for its options.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Class skills'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('prompt-skills-arcana')),
      findsOneWidget,
      reason: 'options from the row',
    );
    await tester.tap(find.byKey(const Key('prompt-skills-arcana')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-skills-stealth')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-confirm')));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved(s)['skills'], ['arcana', 'stealth']);
    expect(saved(s)['_pending_prompts'], isEmpty);
    expect(find.byKey(const Key('choices-to-make')), findsNothing);
  });

  testWidgets('a put-off choice can be dismissed', (tester) async {
    final s = server({
      'level': 1,
      '_pending_prompts': [
        {'prompt': 'class_skills', 'source': 'klass', 'ref': 'wizard'},
      ],
    });
    await openAsh(tester, s);
    await tester.tap(find.byTooltip('Dismiss Class skills'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved(s)['_pending_prompts'], isEmpty);
  });

  testWidgets('Back from a paged prompt takes back the one before it', (tester) async {
    final s = server({'level': 1, 'hp_max': 10});
    await openAsh(tester, s);
    await tester.tap(find.byKey(const Key('action-origin')));
    await tester.pumpAndSettle();
    expect(find.text('Back'), findsNothing, reason: 'first in its chain');
    await tester.tap(find.byKey(const Key('prompt-home-Coast')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-confirm')));
    await tester.pumpAndSettle();
    // The origin's apply opened the level-up, in the same chain.
    expect(find.text('Level up'), findsOneWidget);
    expect(find.text('11'), findsOneWidget, reason: "the origin's write is made");
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    // The origin again, as it was answered, and its write taken back.
    expect(find.text('Origin'), findsWidgets);
    final coast = tester.widget<ListTile>(find.byKey(const Key('prompt-home-Coast')));
    expect((coast.leading! as Icon).icon, Icons.radio_button_checked);
    await tester.tap(find.text('Choose later'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved(s)['hp_max'], 10);
  });

  testWidgets('a button opens its prompt alone', (tester) async {
    final s = server({
      'level': 1,
      'skills': ['arcana'],
    });
    await openAsh(tester, s);
    await tester.tap(find.byKey(const Key('action-class_skills')));
    await tester.pumpAndSettle();
    expect(find.text('Class skills'), findsWidgets);
    // No class picked: nothing to choose from, so it confirms as it is.
    expect(find.text('All chosen'), findsOneWidget);
    await tester.tap(find.byKey(const Key('prompt-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prompt-dialog')), findsNothing);
  });
}

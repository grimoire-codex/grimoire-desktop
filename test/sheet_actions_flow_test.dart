import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, Object?> node(String tag, [Map<String, String> attrs = const {}]) => {
  'tag': tag,
  'attrs': attrs,
  'children': <Object?>[],
};

/// A sheet with `on_change` rules and `actions`, laid out by a template.
Map<String, Object?> campSheet() => {
  'id': 'camp',
  'schema_id': 'camp',
  'name': 'Camp',
  'document': {
    'id': 'camp',
    'name': 'Camp',
    'fields': {
      'level': {
        'type': 'number',
        'label': 'Level',
        'on_change': [
          {'set': 'hp_max', 'to': 'level * 8'},
        ],
      },
      'hp': {'type': 'number', 'label': 'HP'},
      'hp_max': {'type': 'number', 'label': 'Max HP'},
      'tired': {
        'type': 'checkbox',
        'label': 'Tired',
        'on_change': [
          {'set': 'note', 'to': "tired ? 'Rest soon' : ''"},
        ],
      },
      'note': {'type': 'text', 'label': 'Note'},
      'resources': {
        'type': 'list',
        'label': 'Resources',
        'columns': [
          {'key': 'name', 'type': 'text', 'label': 'Name'},
          {'key': 'used', 'type': 'number', 'label': 'Used'},
        ],
      },
    },
    'actions': [
      {
        'name': 'long_rest',
        'label': 'Long rest',
        'confirm': 'Take a long rest?',
        'steps': [
          {'set': 'hp', 'to': 'hp_max'},
          {
            'each': 'resources',
            'set': {'used': '0'},
          },
          // Written by the sheet itself: level's on_change must not follow.
          {'set': 'level', 'to': 'level'},
        ],
      },
      {
        'name': 'level_up',
        'label': 'Level up',
        'steps': [
          {'prompt': 'level_q'},
        ],
      },
    ],
    'layout_ast': [
      for (final f in ['level', 'hp', 'hp_max', 'tired', 'note', 'resources'])
        node('g-field', {'name': f}),
      node('g-action', {'name': 'long_rest'}),
      node('g-action', {'name': 'level_up'}),
    ],
  },
};

FakeGrimoire server(Map<String, Object?> data) {
  final s = FakeGrimoire()..sheets['camp'] = campSheet();
  s.characters['c1'] = {
    'id': 'c1',
    'name': 'Ash',
    'schema_ref': 'camp',
    'schema_name': 'Camp',
    'data': data,
    'editable': true,
    'owned': true,
    'status': 'active',
  };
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

Map<Object?, Object?> saved(FakeGrimoire s) => s.characters['c1']!['data']! as Map;

void main() {
  testWidgets('a typed on_change waits for the typing to stop, and saves with the edit', (
    tester,
  ) async {
    final s = server({});
    await openAsh(tester, s);
    final level = find.byType(TextField).first;
    await tester.enterText(level, '1');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(level, '12');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('96'), findsNothing, reason: 'still typing');
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('96'), findsOneWidget, reason: 'max HP follows the level');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(s.characterPuts, hasLength(1), reason: 'one save, the follow-up with the edit');
    expect(s.characterPuts.single['data'], {'level': 12, 'hp_max': 96});
  });

  testWidgets('a checkbox on_change follows straight away', (tester) async {
    final s = server({});
    await openAsh(tester, s);
    await tester.tap(find.text('Tired'));
    await tester.pump();
    expect(find.text('Rest soon'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(saved(s)['note'], 'Rest soon');
  });

  testWidgets('an action asks first, then writes every step at once', (tester) async {
    final s = server({
      'level': 3,
      'hp': 4,
      'hp_max': 50, // set by hand: level's on_change would make it 24
      'resources': [
        {'name': 'Rage', 'used': 2},
        {'name': 'Ki', 'used': 3},
      ],
    });
    await openAsh(tester, s);
    await tester.tap(find.byKey(const Key('action-long_rest')));
    await tester.pumpAndSettle();
    expect(find.text('Take a long rest?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    expect(s.characterPuts, isEmpty, reason: 'cancelled');

    await tester.tap(find.byKey(const Key('action-long_rest')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Long rest'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    final data = saved(s);
    expect(data['hp'], 50);
    expect(data['hp_max'], 50, reason: "the action's own write sets off no on_change");
    expect(data['resources'], [
      {'name': 'Rage', 'used': 0},
      {'name': 'Ki', 'used': 0},
    ]);
  });

  testWidgets('an action that asks a sheet question stays disabled', (tester) async {
    final s = server({});
    await openAsh(tester, s);
    final button = tester.widget<OutlinedButton>(find.byKey(const Key('action-level_up')));
    expect(button.onPressed, isNull);
    expect(
      find.byTooltip("This asks one of the sheet's questions, which the app can't show yet"),
      findsOneWidget,
    );
  });

  testWidgets("someone else's character can't press actions", (tester) async {
    final s = server({});
    s.characters['c1']!['editable'] = false;
    s.characters['c1']!['owned'] = false;
    await openAsh(tester, s);
    final button = tester.widget<OutlinedButton>(find.byKey(const Key('action-long_rest')));
    expect(button.onPressed, isNull);
  });
}

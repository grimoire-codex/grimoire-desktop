// The web app's sheetActions.test.ts, case for case.
import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

final Json document = {
  'fields': {
    'hp': {'type': 'number'},
    'hp_max': {'type': 'number'},
    'exhaustion': {'type': 'number'},
    'resources': {
      'type': 'list',
      'columns': [
        {'key': 'name', 'type': 'text'},
        {'key': 'used', 'type': 'number'},
        {'key': 'recovery', 'type': 'text'},
      ],
    },
    'items': {
      'type': 'content_list',
      'content_type': 'item',
      'per_entry_fields': {
        'charges_used': {'type': 'number'},
      },
    },
  },
};

final Json data = {
  'hp': 3,
  'hp_max': 20,
  'exhaustion': 3,
  'resources': [
    {'name': 'Rage', 'used': 2, 'recovery': 'long'},
    {'name': 'Ki', 'used': 4, 'recovery': 'short'},
  ],
  'items': [
    {
      '_ref': 'wand',
      '_per': {'charges_used': 5},
    },
    {
      '_ref': 'rope',
      '_per': {'charges_used': 1},
    },
    {
      '_inline': true,
      'name': 'Homebrew staff',
      'charges': 3,
      '_per': {'charges_used': 2},
    },
  ],
};

final Json entries = {
  'wand': {'name': 'Wand', 'charges': 7},
  'rope': {'name': 'Rope', 'charges': 0},
};

Json plan(List<Json> steps, [Json? values]) => planAction(
  {'name': 'a', 'label': 'A', 'steps': steps},
  document: document,
  data: values ?? data,
  context: {...(values ?? data)},
  entries: entries,
);

List<Object?> used(Json patch) => [
  for (final r in patch['resources']! as List) (r as Json)['used'],
];

void main() {
  group('planAction', () {
    test('sets a field from a formula read when the button is pressed', () {
      expect(
        plan([
          {'set': 'hp', 'to': 'hp_max'},
          {'set': 'exhaustion', 'to': 'max(0, exhaustion - 2)'},
        ]),
        {'hp': 20, 'exhaustion': 1},
      );
    });

    test('writes the columns of the rows `where` picks, reading each as `row`', () {
      final patch = plan([
        {
          'each': 'resources',
          'where': "row.recovery == 'short'",
          'set': {'used': '0'},
        },
      ]);
      expect(patch['resources'], [
        {'name': 'Rage', 'used': 2, 'recovery': 'long'},
        {'name': 'Ki', 'used': 0, 'recovery': 'short'},
      ]);
    });

    test('writes every row without `where`', () {
      final patch = plan([
        {
          'each': 'resources',
          'set': {'used': 'row.used - 1'},
        },
      ]);
      expect(used(patch), [1, 3]);
    });

    test('reads a content_list row as the entry with its per-entry values on top', () {
      final patch = plan([
        {
          'each': 'items',
          'where': 'row.charges > 0',
          'set': {'charges_used': '0'},
        },
      ]);
      expect(patch['items'], [
        {
          '_ref': 'wand',
          '_per': {'charges_used': 0},
        },
        {
          '_ref': 'rope',
          '_per': {'charges_used': 1},
        },
        {
          '_inline': true,
          'name': 'Homebrew staff',
          'charges': 3,
          '_per': {'charges_used': 0},
        },
      ]);
    });

    test('leaves a list out of the patch when no row changes', () {
      expect(
        plan([
          {
            'each': 'resources',
            'where': "row.recovery == 'never'",
            'set': {'used': '0'},
          },
        ]),
        isEmpty,
      );
    });

    test('appends a row to a list', () {
      final patch = plan([
        {
          'append': 'resources',
          'values': {'name': "'Luck'", 'used': 'hp_max - 20'},
        },
      ]);
      expect((patch['resources']! as List).last, {'name': 'Luck', 'used': 0});
    });

    test('applies steps on the same list in turn', () {
      final patch = plan([
        {
          'append': 'resources',
          'values': {'name': "'Luck'", 'used': '3', 'recovery': "'long'"},
        },
        {
          'each': 'resources',
          'where': "row.recovery == 'long'",
          'set': {'used': '0'},
        },
      ]);
      expect(used(patch), [0, 4, 0]);
    });

    test('skips a write whose formula cannot be worked out', () {
      expect(
        plan([
          {'set': 'hp', 'to': 'nowhere('},
        ]),
        isEmpty,
      );
    });

    test('does not append past the most rows a list may hold', () {
      final full = {
        ...data,
        'resources': [
          for (var i = 0; i < maxRows; i++) {'used': 1},
        ],
      };
      expect(
        plan([
          {
            'append': 'resources',
            'values': {'used': '0'},
          },
        ], full),
        isEmpty,
      );
    });

    test('ignores a step on a field the sheet does not have', () {
      expect(
        plan([
          {'set': 'missing', 'to': '1'},
          {
            'each': 'hp',
            'set': {'used': '0'},
          },
        ]),
        isEmpty,
      );
    });
  });

  test('findAction finds an action by name', () {
    final action = {'name': 'rest', 'label': 'Rest', 'steps': <Object?>[]};
    expect(
      findAction({
        'actions': [action],
      }, 'rest'),
      same(action),
    );
    expect(
      findAction({
        'actions': [action],
      }, 'other'),
      isNull,
    );
    expect(findAction({}, 'rest'), isNull);
  });

  test(
    'actionPrompts lists the prompts an action opens, in order, and writes nothing for them',
    () {
      final Json action = {
        'name': 'gain',
        'label': 'Gain',
        'steps': [
          {'prompt': 'level_up'},
          {'set': 'level', 'to': '2'},
          {'prompt': 'spells'},
        ],
      };
      expect(actionPrompts(action), ['level_up', 'spells']);
      expect(
        planAction(
          action,
          document: {
            'fields': {
              'level': {'type': 'number'},
            },
          },
          data: {},
          context: {},
        ),
        {'level': 2},
      );
      expect(actionPrompts(null), isEmpty);
    },
  );

  test('planAction over a content_list reads each row as the layout does', () {
    final Json doc = {
      'fields': {
        'bonus': {'type': 'number'},
        'items': {
          'type': 'content_list',
          'content_type': 'item',
          'per_entry_fields': {
            'charges_used': {'type': 'number'},
          },
          'row_computed': {'spent': 'row.charges_used >= row.charges + bonus'},
        },
      },
    };
    final values = {'bonus': 0, 'items': data['items']};
    final patch = planAction(
      {
        'name': 'a',
        'label': 'A',
        'steps': [
          {
            'each': 'items',
            'where': "row.spent || row._ref == 'rope'",
            'set': {'charges_used': '0'},
          },
        ],
      },
      document: doc,
      data: values,
      context: {...values},
      entries: entries,
    );
    expect(patch['items'], [
      {
        '_ref': 'wand',
        '_per': {'charges_used': 5},
      },
      {
        '_ref': 'rope',
        '_per': {'charges_used': 0},
      },
      {
        '_inline': true,
        'name': 'Homebrew staff',
        'charges': 3,
        '_per': {'charges_used': 2},
      },
    ]);
  });

  test('onChangeAction runs a field\'s on_change as an action', () {
    final Json doc = {
      'fields': {
        'level': {
          'type': 'number',
          'on_change': [
            {'set': 'hp_max', 'to': 'level * 8'},
          ],
        },
        'hp_max': {'type': 'number'},
      },
    };
    expect(onChangeAction(doc, 'hp_max'), isNull);
    final action = onChangeAction(doc, 'level')!;
    expect(planAction(action, document: doc, data: {'level': 3}, context: {'level': 3}), {
      'hp_max': 24,
    });
  });
}

import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

const cairn = <String, Object?>{
  'fields': {
    'strength': {'type': 'number', 'min': 0, 'max': 20, 'default': 10},
    'hp': {'type': 'number', 'default': 3},
    'hp_max': {'type': 'number', 'default_from': 'floor(strength / 4)'},
    'armor': {'type': 'number', 'default': 0},
    'notes': {'type': 'textarea', 'visible_if': 'hp > 0'},
    'inventory': {
      'type': 'list',
      'columns': [
        {'key': 'item', 'type': 'text'},
        {'key': 'slots', 'type': 'number', 'default': 1},
        {'key': 'weight', 'type': 'number', 'default_from': 'slots * 2'},
      ],
    },
    'kind': {
      'type': 'select',
      'options': [
        'a',
        'b',
        {'value': 3, 'label': 'Three'},
      ],
    },
    'tags': {
      'type': 'multiselect',
      'options': ['x', 'y', 'z'],
    },
  },
  'computed': {
    'slots_used': {'formula': "sum_where(inventory, 'slots')"},
    'overloaded': {'formula': 'slots_used > limit'},
    'limit': {'formula': '10 - armor'},
    'armor_note': {'formula': "armor >= 3 ? 'Maximum' : signed(armor)"},
  },
  'validators': [
    {'rule': "sum_where(inventory, 'slots') <= 10", 'message': 'Too heavy', 'severity': 'warning'},
    {'rule': 'hp <= hp_max', 'message': 'HP over max', 'severity': 'error', 'field': 'notes'},
    {'rule': 'broken(', 'message': 'never shown'},
  ],
};

void main() {
  test('defaults, default_from and stored values build the context', () {
    final s = SheetEvaluator(cairn, {'strength': 13});
    expect(s.context['strength'], 13);
    expect(s.context['hp'], 3);
    expect(s.context['hp_max'], 3, reason: 'floor(13 / 4)');
    expect(s.context['notes'], '');
    expect(s.context['inventory'], isEmpty);
  });

  test('a stored value wins over default_from', () {
    expect(SheetEvaluator(cairn, {'hp_max': 9}).context['hp_max'], 9);
  });

  test('computed values settle in any declaration order', () {
    final s = SheetEvaluator(cairn, {
      'armor': 2,
      'inventory': [
        {'item': 'Rope', 'slots': 5},
        {'item': 'Sword', 'slots': 4},
      ],
    });
    expect(s.computed['slots_used'], 9);
    expect(s.computed['limit'], 8);
    expect(s.computed['overloaded'], true, reason: 'needs limit from a later pass');
    expect(s.computed['armor_note'], '+2');
  });

  test('list columns with default_from are worked out per row, typed cells kept', () {
    final s = SheetEvaluator(cairn, {
      'inventory': [
        {'item': 'Rope', 'slots': 2, 'weight': null},
        {'item': 'Anvil', 'slots': 1, 'weight': 50},
      ],
    });
    final rows = s.context['inventory']! as List;
    expect((rows[0] as Map)['weight'], 4);
    expect((rows[1] as Map)['weight'], 50);
  });

  test('an override replaces a computed value and flows into the rest', () {
    final s = SheetEvaluator(cairn, {
      '_overrides': {'limit': 1, 'gone': 5},
      'inventory': [
        {'item': 'Rope', 'slots': 2},
      ],
    });
    expect(s.computed['limit'], 1);
    expect(s.computed['overloaded'], true);
    expect(s.overrides.keys, ['limit'], reason: 'unknown names are ignored');
  });

  test('validators: fired ones only, hidden fields and broken rules skipped', () {
    final heavy = SheetEvaluator(cairn, {
      'hp': 5,
      'inventory': [
        {'item': 'Anvil', 'slots': 11},
      ],
    }).validators();
    expect(heavy.map((v) => v.message), ['Too heavy', 'HP over max']);
    expect(heavy.last.isError, isTrue);

    final dead = SheetEvaluator(cairn, {'hp': 0, 'hp_max': -1}).validators();
    expect(dead.map((v) => v.message), isEmpty, reason: 'notes is hidden when hp is 0');
  });

  test('visibility and ad-hoc values', () {
    final s = SheetEvaluator(cairn, {'hp': 0});
    expect(s.fieldVisible('notes'), isFalse);
    expect(s.fieldVisible('hp'), isTrue);
    expect(s.holds('broken('), isTrue, reason: 'a broken condition shows the field');
    expect(
      s.value('row.n * 2', {
        'row': {'n': 4},
      }),
      8,
    );
  });

  group('coerceValue', () {
    final f = cairn['fields']! as Map<String, Object?>;
    Map<String, Object?> def(String n) => f[n]! as Map<String, Object?>;

    test('numbers clamp, parse and drop nonsense', () {
      expect(coerceValue(def('strength'), '25'), 20);
      expect(coerceValue(def('strength'), -3), 0);
      expect(coerceValue(def('strength'), '12.0'), 12);
      expect(coerceValue(def('hp'), 'abc'), isNull);
      expect(coerceValue(def('hp'), ''), isNull);
      expect(coerceValue(def('hp'), true), 1);
    });

    test('select keeps known options, multiselect keeps the authored order', () {
      expect(coerceValue(def('kind'), 'b'), 'b');
      expect(coerceValue(def('kind'), 3.0), 3.0);
      expect(coerceValue(def('kind'), 'c'), '');
      expect(coerceValue(def('tags'), ['z', 'x', 'nope', 'x']), ['x', 'z']);
    });

    test('list rows are rebuilt from the columns', () {
      expect(
        coerceValue(def('inventory'), [
          {'item': 'Rope', 'extra': 1},
          'junk',
        ]),
        [
          {'item': 'Rope', 'slots': 1, 'weight': null},
        ],
      );
    });

    test('references: ids, per-entry notes, freeform entries', () {
      const d = {
        'type': 'content_list',
        'content_type': 'spell',
        'per_entry_fields': {
          'prepared': {'type': 'checkbox'},
        },
      };
      const types = {
        'spell': {
          'fields': {
            'name': {'type': 'text'},
            'level': {'type': 'number'},
          },
        },
      };
      expect(
        coerceValue(d, [
          'fireball',
          {
            '_ref': ' shield ',
            '_per': {'prepared': 'yes', 'x': 1},
          },
          {'_inline': true, 'name': 'Zap', 'level': '2', 'junk': 1},
          {'_ref': ''},
        ], types),
        [
          {'_ref': 'fireball'},
          {
            '_ref': 'shield',
            '_per': {'prepared': true},
          },
          {'_inline': true, 'name': 'Zap', 'level': 2},
        ],
      );
    });

    test('text keeps Python spelling, images only server names', () {
      expect(coerceValue({'type': 'text'}, 5.0), '5.0');
      expect(coerceValue({'type': 'text'}, true), 'True');
      expect(coerceValue({'type': 'text'}, null), '');
      expect(
        coerceValue({'type': 'image'}, 'portrait-0123456789abcdef.png'),
        'portrait-0123456789abcdef.png',
      );
      expect(coerceValue({'type': 'image'}, '../etc/passwd'), '');
    });
  });
}

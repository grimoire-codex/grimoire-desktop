import 'package:grimoire_client/src/expressions/evaluator.dart';
import 'package:grimoire_client/src/expressions/parser.dart';
import 'package:grimoire_client/src/expressions/values.dart';
import 'package:test/test.dart';

Object? ev(String f, [Map<String, Object?> ctx = const {}]) => evaluate(f, ctx, fallback: 'X');

void main() {
  group('language', () {
    test('precedence and word operators', () {
      expect(ev('1 + 2 * 3'), 7);
      expect(ev('not 1 == 2 and 3 > 2'), true);
      expect(ev('a OR b', {'a': 0, 'b': '0'}), false);
      expect(ev('lvl >= 5 ? 3 : 2', {'lvl': '7'}), 3);
    });

    test('names: missing reads as 0, dotted paths index maps', () {
      expect(ev('missing + 1'), 1);
      expect(
        ev('a.b.c', {
          'a': {
            'b': {'c': 4},
          },
        }),
        4,
      );
      expect(ev('a.b.c', {'a': 3}), 0);
    });

    test('division is exact when it can be, and by zero is 0', () {
      expect(ev('6 / 2'), isA<int>());
      expect(ev('7 / 2'), 3.5);
      expect(ev('1 / 0'), 0);
    });

    test('unknown functions and bad syntax give the fallback', () {
      expect(ev('explode(1)'), 'X');
      expect(ev('1 +'), 'X');
      expect(ev("'unterminated"), 'X');
      expect(() => parse('nope(1)'), throwsA(isA<ExpressionError>()));
    });

    test('a function called wrongly reads as 0', () {
      expect(ev('floor()'), 0);
      expect(ev('if(1, 2)'), 0);
    });
  });

  group('bounds', () {
    test('results past 10^15 give the fallback, products included', () {
      expect(ev('999999999999999 + 1'), 1000000000000000);
      expect(ev('1000000000000000 + 1'), 'X');
      expect(ev('100000000 * 100000000'), 'X');
      expect(ev('x * x', {'x': 4000000000}), 'X', reason: 'would wrap a 64-bit int');
    });

    test('nesting and length are capped', () {
      expect(ev('${'(' * 70}1${')' * 70}'), 'X');
      expect(ev('${'(' * 60}1${')' * 60}'), 1);
      expect(ev('1${' + 1' * 7000}'), 'X');
    });

    test('a long number literal is refused', () {
      expect(ev('1' * 40), 'X');
    });
  });

  group('per-row forms', () {
    final gear = [
      {'name': 'Shield', 'ac': 2, 'equipped': true},
      {'name': 'Ring', 'ac': 1, 'equipped': false},
      {'name': 'Cloak', 'ac': 1, 'equipped': true},
    ];

    test('sum, count, max and min over rows', () {
      expect(ev('sum_each(gear, row.ac, row.equipped)', {'gear': gear}), 3);
      expect(ev('count_each(gear, row.equipped)', {'gear': gear}), 2);
      expect(ev('max_each(gear, row.ac + bonus)', {'gear': gear, 'bonus': 10}), 12);
      expect(ev('min_each(gear, row.ac, row.ac > 5, 99)', {'gear': gear}), 99);
    });

    test('the shared work budget stops runaway nesting', () {
      final rows = List.generate(100, (i) => {'n': i});
      final deep = 'sum_each(r, sum_each(r, sum_each(r, sum_each(r, 1))))';
      expect(ev(deep, {'r': rows}), 'X');
    });

    test('rows of catalog references resolve, with per-entry notes on top', () {
      final ctx = {
        'spells': [
          {
            '_ref': 'shield',
            '_per': {'prepared': true},
          },
          {'_ref': 'light'},
          {
            '_inline': true,
            'name': 'Homebrew',
            'level': 3,
            '_per': {'prepared': true},
          },
        ],
        '_entries': {
          'shield': {'name': 'Shield', 'level': 1},
          'light': {'name': 'Light', 'level': 0},
        },
      };
      expect(ev('count_each(spells, row.prepared)', ctx), 2);
      expect(ev('sum_each(spells, row.level)', ctx), 4);
      expect(ev("count_each(spells, row._ref == 'shield')", ctx), 1);
    });
  });

  group('catalog and list functions', () {
    final ctx = {
      'klass': {'_ref': 'fighter'},
      'feats': [
        {
          '_ref': 'tough',
          '_per': {'uses': 2},
        },
        {'_ref': 'alert'},
      ],
      'gear': [
        {'item': 'Rope', 'weight': 10, 'qty': 2},
        {'item': 'Torch', 'weight': 1, 'qty': ''},
      ],
      '_entries': {
        'fighter': {'hit_die': 10, 'name': 'Fighter'},
        'tough': {'hp': 2},
        'alert': {'hp': 0},
      },
    };

    test('ref, sum_refs, has_ref, count_refs, at', () {
      expect(ev("ref(klass, 'hit_die') + 1", ctx), 11);
      expect(ev("ref(klass, 'nope')", ctx), '');
      expect(ev("sum_refs(feats, 'hp')", ctx), 2);
      expect(ev("has_ref(feats, 'ALERT')", ctx), true);
      expect(ev('count_refs(feats)', ctx), 2);
      expect(ev("count_refs(feats, 'uses', 2)", ctx), 1);
      expect(ev("at(feats, -1, 'hp')", ctx), 0);
      expect(ev("at(gear, 5, 'item')", ctx), '');
    });

    test('sum_qty counts a blank quantity as one', () {
      expect(ev("sum_qty(gear, 'weight')", ctx), 21);
    });

    test('where-functions and column', () {
      expect(ev("sum_where(gear, 'weight', 'item', 'rope')", ctx), 10);
      expect(ev("max(column(gear, 'weight'))", ctx), 10);
      expect(ev("any_where(gear, 'item', 'Torch')", ctx), true);
    });

    test('concat and signed spell numbers like the browser', () {
      expect(ev("concat(level, 'd', ref(klass, 'hit_die'))", {...ctx, 'level': 5}), '5d10');
      expect(ev('signed(2.0)'), '+2');
      expect(ev('signed(-1)'), '-1');
      expect(ev("concat('a', 1.5, true, null)"), 'a1.5true');
    });
  });

  test('numberText spells doubles as JavaScript does', () {
    expect(numberText(3.0), '3');
    expect(numberText(-0.0), '0');
    expect(numberText(0.1 + 0.2), '0.30000000000000004');
    expect(numberText(1e21), '1e+21');
    expect(numberText(1e-7), '1e-7');
  });
}

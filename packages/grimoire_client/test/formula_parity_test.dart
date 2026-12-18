import 'dart:convert';
import 'dart:io';

import 'package:grimoire_client/src/expressions/evaluator.dart';
import 'package:test/test.dart';

/// The formula table Grimoire's two engines (server and browser) share, run
/// through this third one. test/fixtures/formula_parity.json is a copy of
/// grimoire's backend/tests/fixtures/formula_parity.json; the last test fails
/// when the two drift apart.
void main() {
  final table = jsonDecode(File('test/fixtures/formula_parity.json').readAsStringSync()) as Map;
  final cases = (table['cases'] as List).cast<Map<String, Object?>>();

  for (final (i, c) in cases.indexed) {
    final formula = c['formula']! as String;
    test('$i: $formula', () {
      final result = evaluate(
        formula,
        (c['context']! as Map).cast<String, Object?>(),
        fallback: null,
      );
      final expected = c['expected'];
      expect(result, expected);
      expect(result is bool, expected is bool, reason: 'true and 1 print differently');
      expect(result is String, expected is String);
    });
  }

  test('the vendored table matches the Grimoire checkout beside this repo', () {
    final upstream = File('../../../grimoire/backend/tests/fixtures/formula_parity.json');
    if (!upstream.existsSync()) {
      markTestSkipped('no grimoire checkout at ../../../grimoire');
      return;
    }
    expect(
      File('test/fixtures/formula_parity.json').readAsStringSync(),
      upstream.readAsStringSync(),
      reason: 'copy grimoire/backend/tests/fixtures/formula_parity.json over the vendored one',
    );
  });
}

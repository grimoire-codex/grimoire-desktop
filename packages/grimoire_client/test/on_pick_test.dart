// The web app's onPick.test.ts, case for case, so both apps follow one set of rules.
import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

const skills = ['Arcana', 'History', 'Insight', 'Religion', 'Stealth'];

final Json document = {
  'fields': {
    'klass': {
      'type': 'content_ref',
      'content_type': 'class',
      'on_pick': [
        {'choose': 'skills', 'count': 'skill_choices', 'from': 'skill_options'},
      ],
    },
    'background': {
      'type': 'content_ref',
      'content_type': 'background',
      'on_pick': [
        {'grant': 'skills', 'from': 'skill_proficiencies'},
        {'grant': 'feats', 'ref': 'feat_id', 'name': 'feat'},
      ],
    },
    'species': {'type': 'content_ref', 'content_type': 'species'},
    'skills': {'type': 'multiselect', 'options': skills},
    'feats': {'type': 'content_list', 'content_type': 'feat'},
  },
};

final Json acolyte = {
  'name': 'Acolyte',
  'skill_proficiencies': ['Insight', 'Religion'],
  'feat_id': 'magic-initiate',
  'feat': 'Magic Initiate (Cleric)',
};
final Json sage = {
  'name': 'Sage',
  'skill_proficiencies': ['Arcana', 'History'],
  'feat_id': 'magic-initiate',
  'feat': 'Magic Initiate (Wizard)',
};

// The catalog has the feat, as a feat.
Future<Map<String, ResolvedEntry>> lookupFound(List<String> ids) async => {
  for (final id in ids) id: ResolvedEntry(entryId: id, contentType: 'feat', source: 'srd'),
};
Future<Map<String, ResolvedEntry>> lookupMissing(List<String> ids) async => {
  for (final id in ids) id: ResolvedEntry(entryId: id, missing: true),
};

Json withKlassRules(List<Json> rules) => {
  'fields': {
    ...document['fields']! as Json,
    'klass': {...((document['fields']! as Json)['klass']! as Json), 'on_pick': rules},
  },
};

void main() {
  group('planPick - grants', () {
    test('grants a background its skills', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: lookupFound,
      );
      expect(plan.patch['skills'], ['Insight', 'Religion']);
    });

    test('grants the feat as a reference when the catalog has it', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: lookupFound,
      );
      expect(plan.patch['feats'], [
        {'_ref': 'magic-initiate', '_source': 'srd'},
      ]);
    });

    test('falls back to the name when the catalog does not have it', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: lookupMissing,
      );
      expect(plan.patch['feats'], [
        {'_inline': true, 'name': 'Magic Initiate (Cleric)'},
      ]);
    });

    test('falls back to the name when there is no catalog to ask', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
      );
      expect(plan.patch['feats'], [
        {'_inline': true, 'name': 'Magic Initiate (Cleric)'},
      ]);
    });

    test('falls back to the name when the lookup fails', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: (_) async => throw Exception('offline'),
      );
      expect(((plan.patch['feats']! as List).first as Json)['_inline'], isTrue);
    });

    test('does not grant a reference to an entry of another type', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: (_) async => {
          'magic-initiate': const ResolvedEntry(entryId: 'magic-initiate', contentType: 'spell'),
        },
      );
      expect(plan.patch['feats'], [
        {'_inline': true, 'name': 'Magic Initiate (Cleric)'},
      ]);
    });

    test('reads comma-separated text as a list', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: {...acolyte, 'skill_proficiencies': 'Insight, Religion'},
      );
      expect(plan.patch['skills'], ['Insight', 'Religion']);
    });

    test('skips a granted value the target does not offer', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: {
          ...acolyte,
          'skill_proficiencies': ['Insight', 'Basket Weaving'],
        },
      );
      expect(plan.patch['skills'], ['Insight']);
    });

    test('records what it added', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: acolyte,
        lookup: lookupFound,
      );
      expect(plan.patch[grantedKey], {
        'background': {
          'skills': ['Insight', 'Religion'],
          'feats': ['magic-initiate'],
        },
      });
    });

    test('leaves alone a value the player already had', () async {
      final plan = await planPick(
        document: document,
        data: {
          'skills': ['Insight'],
        },
        field: 'background',
        entry: acolyte,
      );
      expect(plan.patch['skills'], ['Insight', 'Religion']);
      expect((plan.patch[grantedKey]! as Json)['background'], containsPair('skills', ['Religion']));
    });

    test('does nothing for a field with no rules', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'species',
        entry: {'name': 'Elf'},
      );
      expect(plan.patch, isEmpty);
      expect(plan.choices, isEmpty);
    });

    test('reads a freeform entry the player typed', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'background',
        entry: {
          '_inline': true,
          'name': 'Hedge Knight',
          'skill_proficiencies': ['Stealth'],
        },
      );
      expect(plan.patch['skills'], ['Stealth']);
    });
  });

  group('planPick - changing your mind', () {
    final Json afterAcolyte = {
      'background': {'_ref': 'acolyte'},
      'skills': ['Stealth', 'Insight', 'Religion'],
      'feats': [
        {'_ref': 'magic-initiate'},
        {'_ref': 'tough'},
      ],
      grantedKey: {
        'background': {
          'skills': ['Insight', 'Religion'],
          'feats': ['magic-initiate'],
        },
      },
    };

    test('takes the old pick back off before granting the new one', () async {
      final plan = await planPick(
        document: document,
        data: afterAcolyte,
        field: 'background',
        entry: sage,
        lookup: lookupFound,
      );
      expect(plan.patch['skills'], ['Stealth', 'Arcana', 'History']);
      expect(plan.patch['feats'], [
        {'_ref': 'tough'},
        {'_ref': 'magic-initiate', '_source': 'srd'},
      ]);
    });

    test('takes everything back when the pick is cleared', () async {
      final plan = await planPick(
        document: document,
        data: afterAcolyte,
        field: 'background',
        entry: null,
      );
      expect(plan.patch['skills'], ['Stealth']);
      expect(plan.patch['feats'], [
        {'_ref': 'tough'},
      ]);
      expect(plan.patch[grantedKey], isEmpty);
    });

    test('removes a granted freeform entry by name', () async {
      final plan = await planPick(
        document: document,
        data: {
          'feats': [
            {'_inline': true, 'name': 'Magic Initiate (Cleric)'},
          ],
          grantedKey: {
            'background': {
              'feats': ['Magic Initiate (Cleric)'],
            },
          },
        },
        field: 'background',
        entry: null,
      );
      expect(plan.patch['feats'], isEmpty);
    });

    test('leaves a row added by hand that differs from the grant only in case', () async {
      final plan = await planPick(
        document: document,
        data: {
          'feats': [
            {'_inline': true, 'name': 'Lucky'},
            {'_ref': 'lucky'},
          ],
          grantedKey: {
            'background': {
              'feats': ['Lucky'],
            },
          },
        },
        field: 'background',
        entry: null,
      );
      expect(plan.patch['feats'], [
        {'_ref': 'lucky'},
      ]);
    });

    test('copes with a grant the player already removed by hand', () async {
      final plan = await planPick(
        document: document,
        data: {
          ...afterAcolyte,
          'skills': ['Stealth'],
        },
        field: 'background',
        entry: null,
      );
      expect(plan.patch['skills'], ['Stealth']);
    });

    test("keeps other picks' grants", () async {
      final plan = await planPick(
        document: document,
        data: {
          ...afterAcolyte,
          grantedKey: {
            ...afterAcolyte[grantedKey]! as Json,
            'klass': {
              'skills': ['Stealth'],
            },
          },
        },
        field: 'background',
        entry: null,
      );
      expect(plan.patch[grantedKey], {
        'klass': {
          'skills': ['Stealth'],
        },
      });
    });
  });

  group('planPick - prompts', () {
    test('names the prompts a pick opens, alongside its grants', () async {
      final plan = await planPick(
        document: withKlassRules([
          {'prompt': 'class_skills'},
        ]),
        data: {},
        field: 'klass',
        entry: {'name': 'Wizard'},
      );
      expect(plan.prompts, ['class_skills']);
      expect(plan.choices, isEmpty);
    });

    test('opens nothing when the pick is cleared', () async {
      final plan = await planPick(
        document: withKlassRules([
          {'prompt': 'class_skills'},
        ]),
        data: {},
        field: 'klass',
        entry: null,
      );
      expect(plan.prompts, isEmpty);
    });
  });

  group('planPick - choices', () {
    final Json wizard = {
      'name': 'Wizard',
      'skill_choices': 2,
      'skill_options': ['Arcana', 'History'],
    };

    test('asks for a choice rather than deciding', () async {
      final plan = await planPick(document: document, data: {}, field: 'klass', entry: wizard);
      final choice = plan.choices.single;
      expect(
        (choice.source, choice.target, choice.count, choice.label),
        ('klass', 'skills', 2, ''),
      );
      expect(choice.options, ['Arcana', 'History']);
      expect(plan.patch.containsKey('skills'), isFalse);
    });

    test('takes a fixed count as well as one read from the entry', () async {
      final plan = await planPick(
        document: withKlassRules([
          {'choose': 'skills', 'count': 1, 'from': 'skill_options', 'label': 'Pick one'},
        ]),
        data: {},
        field: 'klass',
        entry: wizard,
      );
      expect(plan.choices.single.count, 1);
      expect(plan.choices.single.label, 'Pick one');
    });

    test('asks nothing when there is nothing to choose from', () async {
      final plan = await planPick(
        document: document,
        data: {},
        field: 'klass',
        entry: {...wizard, 'skill_options': <Object?>[]},
      );
      expect(plan.choices, isEmpty);
    });

    test('records a choice under the pick that asked for it', () {
      final patch = applyChoice(
        {
          'skills': ['Stealth'],
        },
        const PickChoice(source: 'klass', target: 'skills', count: 2, options: []),
        ['Arcana', 'Stealth'],
      );
      expect(patch['skills'], ['Stealth', 'Arcana']);
      expect(patch[grantedKey], {
        'klass': {
          'skills': ['Arcana'],
        },
      });
    });

    test('so re-picking the class takes the chosen skills back off', () async {
      final chosen = applyChoice(
        {},
        const PickChoice(source: 'klass', target: 'skills', count: 1, options: []),
        ['Arcana'],
      );
      final plan = await planPick(
        document: document,
        data: {
          'klass': {'_ref': 'wizard'},
          ...chosen,
        },
        field: 'klass',
        entry: null,
      );
      expect(plan.patch['skills'], isEmpty);
    });
  });

  group('planPick - several entries at once', () {
    final Json doc = {
      'fields': {
        'species': {
          'type': 'content_ref',
          'content_type': 'species',
          'on_pick': [
            {
              'grant': 'traits',
              'from': 'trait_ids',
              'names': 'traits',
              'carry': {'species': 'name'},
            },
          ],
        },
        'traits': {'type': 'content_list', 'content_type': 'trait'},
      },
    };
    final Json dwarf = {
      'name': 'Dwarf',
      'trait_ids': 'dwarf-darkvision, dwarf-stonecunning',
      'traits': 'Darkvision, Stonecunning',
    };

    test('grants each as a reference when the catalog has it', () async {
      final plan = await planPick(
        document: doc,
        data: {},
        field: 'species',
        entry: dwarf,
        lookup: (ids) async => {
          for (final id in ids) id: ResolvedEntry(entryId: id, contentType: 'trait', source: 'srd'),
        },
      );
      expect(plan.patch['traits'], [
        {'_ref': 'dwarf-darkvision', '_source': 'srd'},
        {'_ref': 'dwarf-stonecunning', '_source': 'srd'},
      ]);
    });

    test('falls back to each name, carrying the source, without the catalog', () async {
      final plan = await planPick(document: doc, data: {}, field: 'species', entry: dwarf);
      expect(plan.patch['traits'], [
        {'_inline': true, 'species': 'Dwarf', 'name': 'Darkvision'},
        {'_inline': true, 'species': 'Dwarf', 'name': 'Stonecunning'},
      ]);
    });

    test('takes them all back when the species changes', () async {
      final first = await planPick(document: doc, data: {}, field: 'species', entry: dwarf);
      final plan = await planPick(document: doc, data: first.patch, field: 'species', entry: null);
      expect(plan.patch['traits'], isEmpty);
    });
  });

  group('asList', () {
    test('splits text on its commas, and takes a list item for item', () {
      expect(asList('a, b,,c'), ['a', 'b', 'c']);
      expect(asList(['Fighting Style, Defense', 'Second Wind']), [
        'Fighting Style, Defense',
        'Second Wind',
      ]);
    });

    test("reads a list's rows by their _ref, or by their name", () {
      final rows = [
        {'_ref': 'alert', 'name': 'Alert'},
        {'_inline': true, 'name': 'Lucky'},
        'tough',
      ];
      expect(asList(rows), ['alert', '', 'tough']);
      expect(asList(rows, key: 'name'), ['Alert', 'Lucky', 'tough']);
    });

    test('reads one object as a list of one, and nothing else as a list', () {
      expect(asList({'_ref': 'alert', 'name': 'Alert'}), ['alert']);
      expect(asList({'_ref': 'alert', 'name': 'Alert'}, key: 'name'), ['Alert']);
      expect(asList({'name': 'Alert'}), isEmpty);
      expect(asList(0), isEmpty);
      expect(asList(null), isEmpty);
    });

    test('keeps the empty slots of text paired by position', () {
      expect(asList('A,,C', key: 'name', slots: true), ['A', '', 'C']);
      expect(asList(' , ', key: 'name', slots: true), isEmpty);
    });
  });

  test('grantInto takes any value into a multiselect with no options, as add does', () {
    final added = <String>[];
    final list = grantInto(
      definition: {'type': 'multiselect'},
      list: ['Common'],
      pairs: [('Elvish', ''), ('Common', ''), ('', '')],
      record: added.add,
    );
    expect(list, ['Common', 'Elvish']);
    expect(added, ['Elvish']);
  });

  group('grantInto a content_list with per-entry defaults', () {
    final Json definition = {
      'type': 'content_list',
      'content_type': 'feature',
      'per_entry_fields': {
        'uses': {'type': 'number', 'default_from': 'row.uses + bonus'},
        'ready': {'type': 'checkbox', 'default': true},
      },
    };
    final resolved = {
      'surge': const ResolvedEntry(
        entryId: 'surge',
        contentType: 'feature',
        source: 'srd',
        data: {'uses': 1},
      ),
    };

    test('starts each row it adds against the sheet, the entry read as row', () {
      final list = grantInto(
        definition: definition,
        list: [],
        pairs: [('surge', 'Action Surge'), ('', 'Second Wind')],
        carried: {'uses': 2},
        resolved: resolved,
        record: (_) {},
        sheet: () => {'bonus': 1},
      );
      expect(list, [
        {
          '_ref': 'surge',
          '_source': 'srd',
          '_per': {'uses': 2, 'ready': true},
        },
        {
          '_inline': true,
          'uses': 2,
          'name': 'Second Wind',
          '_per': {'uses': 3, 'ready': true},
        },
      ]);
    });

    test('still starts each row without a sheet, reading the row alone', () {
      final list = grantInto(
        definition: definition,
        list: [],
        pairs: [('surge', 'Action Surge')],
        resolved: resolved,
        record: (_) {},
      );
      expect(list, [
        {
          '_ref': 'surge',
          '_source': 'srd',
          '_per': {'uses': 1, 'ready': true},
        },
      ]);
    });

    test("reaches a pick's grants through planPick", () async {
      final plan = await planPick(
        document: {
          'fields': {
            'klass': {
              'type': 'content_ref',
              'on_pick': [
                {'grant': 'features', 'from': 'features'},
              ],
            },
            'features': definition,
          },
        },
        data: {},
        field: 'klass',
        entry: {
          'features': ['surge'],
        },
        lookup: (_) async => resolved,
        sheet: () => {'bonus': 2},
      );
      expect(plan.patch['features'], [
        {
          '_ref': 'surge',
          '_source': 'srd',
          '_per': {'uses': 3, 'ready': true},
        },
      ]);
    });
  });
}

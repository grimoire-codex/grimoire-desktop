// The web app's sheetPrompts.test.ts, case for case.
import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

const abilities = ['str', 'dex', 'con', 'int', 'wis', 'cha'];

final Json levelUp = {
  'label': 'Level up',
  'steps': [
    {
      'key': 'hp',
      'type': 'number',
      'label': 'Hit points',
      'default': '0',
      'average': 'hit_die / 2 + 1',
      'min': 0,
    },
    {
      'key': 'kind',
      'type': 'select',
      'options': [
        {'value': 'asi', 'label': 'Ability Score Improvement'},
        {'value': 'feat', 'label': 'Feat'},
      ],
      'visible_if': 'level + 1 == 4',
    },
    {
      'key': 'asi',
      'type': 'distribute',
      'options': abilities,
      'patterns': ['2', '1,1'],
      'visible_if': "answer.kind == 'asi'",
    },
    {
      'key': 'feat',
      'type': 'entry',
      'content_type': 'feat',
      'filters': {'category': 'General'},
      'filter': 'entry.level <= level + 1',
      'visible_if': "answer.kind == 'feat'",
    },
  ],
  'apply': [
    {'set': 'level', 'to': 'level + 1'},
    {'set': 'hp_max', 'to': 'hp_max + answer.hp'},
    {'set': 'str', 'to': 'str + answer.asi.str'},
    {
      'append': 'advancements',
      'values': {'level': 'level + 1', 'hp': 'answer.hp'},
    },
    {
      'pick': 'feats',
      'entry': 'answer.feat',
      'values': {'from_level': 'level + 1'},
    },
    {'prompt': 'spells'},
  ],
};

final Json document = {
  'fields': {
    'level': {'type': 'number'},
    'hp_max': {'type': 'number'},
    'str': {'type': 'number'},
    'hit_die': {'type': 'number'},
    'skills': {
      'type': 'multiselect',
      'options': [
        'Arcana',
        'History',
        {'value': 'insight', 'label': 'Insight'},
      ],
    },
    'advancements': {
      'type': 'list',
      'columns': [
        {'key': 'level', 'type': 'number'},
        {'key': 'hp', 'type': 'number'},
      ],
    },
    'feats': {
      'type': 'content_list',
      'content_type': 'feat',
      'per_entry_fields': {'from_level': <String, Object?>{}},
    },
    'origin': {'type': 'content_ref', 'content_type': 'feat'},
  },
  'prompts': {'level_up': levelUp},
};

final Json sheet = {'level': 3, 'hp_max': 20, 'str': 15, 'hit_die': 8};

Json step(int i) => (levelUp['steps']! as List)[i] as Json;

List<String> keysOf(List<Json> steps) => [for (final s in steps) s['key']! as String];

List<Json> picksOf(PromptPlan plan) => [for (final p in plan.picks) p.toJson()];

void main() {
  group('findPrompt', () {
    test('finds a prompt by name', () {
      expect(findPrompt(document, 'level_up'), same(levelUp));
    });

    test('finds nothing for an unknown name or a prototype key', () {
      expect(findPrompt(document, 'nope'), isNull);
      expect(findPrompt(document, 'toString'), isNull);
      expect(findPrompt({}, 'level_up'), isNull);
    });
  });

  group('visibleSteps', () {
    test('shows a step only when its condition holds', () {
      expect(keysOf(visibleSteps(levelUp, {...sheet, 'level': 1}, {})), ['hp']);
      expect(keysOf(visibleSteps(levelUp, sheet, {})), ['hp', 'kind']);
    });

    test('follows a select into its branch', () {
      expect(keysOf(visibleSteps(levelUp, sheet, {'kind': 'feat'})), ['hp', 'kind', 'feat']);
    });

    test('drops the answers of a branch no longer taken', () {
      final answers = {
        'hp': 5,
        'kind': 'feat',
        'asi': {'str': 2},
      };
      expect(visibleAnswers(levelUp, sheet, answers), {'hp': 5, 'kind': 'feat'});
    });

    test('reads the picked entry as row', () {
      final Json prompt = {
        'label': 'Lineage',
        'steps': [
          {
            'key': 'pick',
            'type': 'select',
            'options': ['a'],
            'visible_if': 'row.has_lineage',
          },
        ],
        'apply': [
          {'prompt': 'x'},
        ],
      };
      expect(visibleSteps(prompt, {}, {}, {'has_lineage': true}), hasLength(1));
      expect(visibleSteps(prompt, {}, {}, null), hasLength(0));
    });
  });

  group('stepOptions', () {
    test('reads a list written out, with labels', () {
      expect(stepOptions(step(1), {}, document), const [
        PromptOption('asi', 'Ability Score Improvement'),
        PromptOption('feat', 'Feat'),
      ]);
    });

    test('works a formula out, keeping only what the target offers, with its labels', () {
      final Json s = {'key': 's', 'type': 'choose', 'target': 'skills', 'options': 'row.skills'};
      expect(
        stepOptions(s, {
          'row': {
            'skills': ['insight', 'Stealth', 'Arcana'],
          },
        }, document),
        const [PromptOption('insight', 'Insight'), PromptOption('Arcana', 'Arcana')],
      );
    });

    test("falls back to the target's own options", () {
      final Json s = {'key': 's', 'type': 'choose', 'target': 'skills'};
      expect(
        [for (final o in stepOptions(s, {}, document)) o.value],
        ['Arcana', 'History', 'insight'],
      );
    });
  });

  group('distribute patterns', () {
    final patterns = stepPatterns(step(2));

    test('reads patterns largest first', () {
      expect(
        stepPatterns({
          'key': 'x',
          'type': 'distribute',
          'patterns': ['1,2', '1,1,1'],
        }),
        [
          [2, 1],
          [1, 1, 1],
        ],
      );
    });

    test('accepts +2 to one or +1 to two, and nothing else', () {
      expect(matchesPattern({'str': 2}, patterns), isTrue);
      expect(matchesPattern({'str': 1, 'dex': 1}, patterns), isTrue);
      expect(matchesPattern({'str': 1}, patterns), isFalse);
      expect(matchesPattern({'str': 2, 'dex': 1}, patterns), isFalse);
      expect(matchesPattern({'str': 1, 'dex': 1, 'con': 0}, patterns), isTrue);
      expect(matchesPattern(null, patterns), isFalse);
    });
  });

  group('numbers', () {
    test('works out the default and the average', () {
      expect(numberDefault(step(0), sheet), 0);
      expect(numberAverage(step(0), sheet), 5);
    });

    test('keeps them within the bounds', () {
      expect(numberAverage({...step(0), 'average': '-3'}, sheet), 0);
    });
  });

  group('isComplete', () {
    test('needs every step showing answered', () {
      expect(isComplete(levelUp, {...sheet, 'level': 1}, {'hp': 6}, document, {}), isTrue);
      expect(isComplete(levelUp, sheet, {'hp': 6}, document, {}), isFalse);
      expect(isComplete(levelUp, sheet, {'hp': 6, 'kind': 'asi'}, document, {}), isFalse);
      expect(
        isComplete(
          levelUp,
          sheet,
          {
            'hp': 6,
            'kind': 'asi',
            'asi': {'str': 2},
          },
          document,
          {},
        ),
        isTrue,
      );
      expect(
        isComplete(
          levelUp,
          sheet,
          {
            'hp': 6,
            'kind': 'feat',
            'feat': {'_ref': 'alert'},
          },
          document,
          {},
        ),
        isTrue,
      );
    });

    test('asks a choose for no more than is left to take', () {
      final Json prompt = {
        'label': 'Skills',
        'steps': [
          {'key': 's', 'type': 'choose', 'target': 'skills', 'count': 2},
        ],
        'apply': [
          {'add': 'skills', 'values': 'answer.s'},
        ],
      };
      final data = {
        'skills': ['Arcana', 'History'],
      };
      expect(
        isComplete(
          prompt,
          {},
          {
            's': ['insight'],
          },
          document,
          data,
        ),
        isTrue,
      );
      expect(
        isComplete(
          prompt,
          {},
          {
            's': ['insight'],
          },
          document,
          {},
        ),
        isFalse,
      );
    });
  });

  group('entries answers', () {
    final Json s = {'key': 'spells', 'type': 'entries', 'content_type': 'spell', 'count': 'n'};
    Json spell(String id) => {'_ref': id, 'name': id};

    test('needs exactly its count, or as many as the catalog offers when fewer', () {
      final two = [spell('a'), spell('b')];
      expect(isAnswered(s, two, {'n': 2}, document, {}), isTrue);
      expect(isAnswered(s, two, {'n': 3}, document, {}), isFalse);
      expect(isAnswered(s, two, {'n': 3}, document, {}, 2), isTrue);
      expect(
        isAnswered(
          s,
          [
            spell('a'),
            {'name': 'loose'},
          ],
          {'n': 2},
          document,
          {},
        ),
        isFalse,
      );
    });

    test('needs no answer when its count works out to nothing', () {
      expect(isAnswered(s, null, {'n': 0}, document, {}), isTrue);
      expect(isAnswered(s, null, {'n': 1}, document, {}, 0), isTrue);
      expect(isAnswered(s, null, {'n': 1}, document, {}), isFalse);
    });
  });

  group('planPrompt', () {
    final Json data = {
      ...sheet,
      'advancements': [
        {'level': 3, 'hp': 7},
      ],
      'feats': [
        {'_ref': 'tough'},
      ],
    };

    test('writes the answers as an action would, then picks and opens what follows', () {
      final plan = planPrompt(
        levelUp,
        document: document,
        data: data,
        context: sheet,
        answers: {
          'hp': 6,
          'kind': 'feat',
          'feat': {'_ref': 'alert', '_source': 'xphb', 'name': 'Alert'},
          'asi': {'str': 2},
        },
      );
      expect(plan.patch, {
        'level': 4,
        'hp_max': 26,
        // The ASI branch was not taken: its answer reads as nothing.
        'str': 15,
        'advancements': [
          {'level': 3, 'hp': 7},
          {'level': 4, 'hp': 6},
        ],
      });
      expect(picksOf(plan), [
        {
          'field': 'feats',
          'add': {
            '_ref': 'alert',
            '_source': 'xphb',
            '_per': {'from_level': 4},
          },
          'entry': {'_ref': 'alert', '_source': 'xphb', 'name': 'Alert'},
        },
      ]);
      expect(plan.prompts, ['spells']);
    });

    test('skips a pick with no entry answered', () {
      final plan = planPrompt(
        levelUp,
        document: document,
        data: data,
        context: sheet,
        answers: {
          'hp': 6,
          'kind': 'asi',
          'asi': {'str': 2},
        },
      );
      expect(plan.patch['str'], 17);
      expect(plan.picks, isEmpty);
    });

    test('picks into a content_ref as its value', () {
      final Json prompt = {
        'label': 'Origin feat',
        'steps': [
          {'key': 'f', 'type': 'entry', 'content_type': 'feat'},
        ],
        'apply': [
          {'pick': 'origin', 'entry': 'answer.f'},
        ],
      };
      final plan = planPrompt(
        prompt,
        document: document,
        data: {},
        context: {},
        answers: {
          'f': {'_ref': 'alert', 'name': 'Alert'},
        },
      );
      expect(picksOf(plan), [
        {
          'field': 'origin',
          'value': {'_ref': 'alert'},
          'entry': {'_ref': 'alert', 'name': 'Alert'},
        },
      ]);
    });

    test('adds chosen values to a multiselect, recorded under the pick that opened it', () {
      final Json prompt = {
        'label': 'Skills',
        'steps': [
          {'key': 's', 'type': 'choose', 'target': 'skills', 'count': 2},
        ],
        'apply': [
          {'add': 'skills', 'values': 'answer.s'},
          {'pick': 'feats', 'entry': 'answer.f'},
        ],
      };
      final plan = planPrompt(
        prompt,
        document: document,
        data: {
          'skills': ['Arcana'],
          '_granted': {
            'klass': {
              'skills': ['History'],
            },
          },
        },
        context: {},
        answers: {
          's': ['Arcana', 'insight', 'Stealth'],
        },
        source: 'klass',
      );
      expect(plan.patch['skills'], ['Arcana', 'insight']);
      expect(plan.patch['_granted'], {
        'klass': {
          'skills': ['History', 'insight'],
        },
      });
    });

    test('takes a row out of a list and adds one, each made when its turn comes', () {
      final Json prompt = {
        'label': 'Replace a feat',
        'steps': [
          {'key': 'old', 'type': 'entry', 'content_type': 'feat'},
          {'key': 'new', 'type': 'entry', 'content_type': 'feat'},
        ],
        'apply': [
          {'unpick': 'feats', 'entry': 'answer.old'},
          {'pick': 'feats', 'entry': 'answer.new'},
        ],
      };
      final Json data = {
        'feats': [
          {'_ref': 'tough'},
          {
            '_ref': 'alert',
            '_per': {'from_level': 4},
          },
        ],
      };
      final plan = planPrompt(
        prompt,
        document: document,
        data: data,
        context: {},
        answers: {
          'old': {'_ref': 'Tough', 'name': 'Tough'},
          'new': {'_ref': 'lucky', 'name': 'Lucky'},
        },
      );
      expect(picksOf(plan), [
        {
          'field': 'feats',
          'remove': {'_ref': 'Tough', 'name': 'Tough'},
        },
        {
          'field': 'feats',
          'add': {'_ref': 'lucky'},
          'entry': {'_ref': 'lucky', 'name': 'Lucky'},
        },
      ]);
      // Made one after another, the pick sees the list without the row.
      Json now = data;
      for (final pick in plan.picks) {
        if (pick.isValue) continue;
        now = {...now, ...listPick(now, pick)};
      }
      expect(now['feats'], [
        {
          '_ref': 'alert',
          '_per': {'from_level': 4},
        },
        {'_ref': 'lucky'},
      ]);
    });

    test('asks to take out nothing when no entry was answered', () {
      final Json prompt = {
        'label': 'Replace a feat',
        'steps': [
          {'key': 'old', 'type': 'entry', 'content_type': 'feat'},
        ],
        'apply': [
          {'unpick': 'feats', 'entry': 'answer.old'},
        ],
      };
      PromptPlan plan(Json answers) => planPrompt(
        prompt,
        document: document,
        data: {
          'feats': [
            {'_ref': 'tough'},
          ],
        },
        context: {},
        answers: answers,
      );
      expect(plan({}).picks, isEmpty);
      expect(
        plan({
          'old': {'name': '  '},
        }).picks,
        isEmpty,
      );
    });

    test('records nothing without a source', () {
      final Json prompt = {
        'label': 'Skills',
        'steps': [
          {'key': 's', 'type': 'choose', 'target': 'skills'},
        ],
        'apply': [
          {'add': 'skills', 'values': 'answer.s'},
        ],
      };
      final plan = planPrompt(
        prompt,
        document: document,
        data: {},
        context: {},
        answers: {
          's': ['History'],
        },
      );
      expect(plan.patch, {
        'skills': ['History'],
      });
    });
  });

  group('planPrompt with an entries answer', () {
    final spells = <Json>[
      {'_ref': 'bolt', '_source': 'phb', 'name': 'Bolt', 'level': 1},
      {'_ref': 'ward', 'name': 'Ward', 'level': 2},
    ];
    Json prompt(List<Json> apply) => {
      'label': 'Spells',
      'steps': [
        {'key': 'spells', 'type': 'entries', 'content_type': 'feat', 'count': 2},
      ],
      'apply': apply,
    };

    test('picks each entry into a content_list, each value reading the entry picked', () {
      final plan = planPrompt(
        prompt([
          {
            'pick': 'feats',
            'entry': 'answer.spells',
            'values': {'from_level': 'level + entry.level'},
          },
        ]),
        document: document,
        data: sheet,
        context: sheet,
        answers: {'spells': spells},
        source: 'origin',
      );
      expect(picksOf(plan), [
        {
          'field': 'feats',
          'add': {
            '_ref': 'bolt',
            '_source': 'phb',
            '_per': {'from_level': 4},
          },
          'entry': spells[0],
        },
        {
          'field': 'feats',
          'add': {
            '_ref': 'ward',
            '_per': {'from_level': 5},
          },
          'entry': spells[1],
        },
      ]);
      expect(plan.patch['_granted'], {
        'origin': {
          'feats': ['bolt', 'ward'],
        },
      });
    });

    test('picks the first entry of a list into a content_ref', () {
      final plan = planPrompt(
        prompt([
          {'pick': 'origin', 'entry': 'answer.spells'},
        ]),
        document: document,
        data: sheet,
        context: sheet,
        answers: {'spells': spells},
      );
      expect(picksOf(plan), [
        {
          'field': 'origin',
          'value': {'_ref': 'bolt', '_source': 'phb'},
          'entry': spells[0],
        },
      ]);
    });

    test('takes each entry of a list out of a content_list', () {
      final plan = planPrompt(
        prompt([
          {'unpick': 'feats', 'entry': 'answer.spells'},
        ]),
        document: document,
        data: sheet,
        context: sheet,
        answers: {
          'spells': [...spells, 'not an entry'],
        },
      );
      expect(picksOf(plan), [
        {'field': 'feats', 'remove': spells[0]},
        {'field': 'feats', 'remove': spells[1]},
      ]);
    });

    test("reads a single entry step's answer as entry too", () {
      final plan = planPrompt(
        {
          'label': 'Feat',
          'steps': [
            {'key': 'feat', 'type': 'entry', 'content_type': 'feat'},
          ],
          'apply': [
            {
              'pick': 'feats',
              'entry': 'answer.feat',
              'values': {'from_level': 'entry.level'},
            },
          ],
        },
        document: document,
        data: sheet,
        context: sheet,
        answers: {'feat': spells[1]},
      );
      expect(picksOf(plan), [
        {
          'field': 'feats',
          'add': {
            '_ref': 'ward',
            '_per': {'from_level': 2},
          },
          'entry': spells[1],
        },
      ]);
    });
  });

  group('grant', () {
    final Json doc = {
      'fields': {
        'level': {'type': 'number'},
        'skills': {
          'type': 'multiselect',
          'options': ['Arcana', 'History'],
        },
        'features': {'type': 'content_list', 'content_type': 'feature'},
        'klass': {'type': 'content_ref', 'content_type': 'class', 'on_pick': <Object?>[]},
      },
    };
    final Json fighter = {
      'name': 'Fighter',
      'feature_ids_2': ['action-surge', 'tactical-mind'],
      'feature_names_2': 'Action Surge, Tactical Mind',
    };
    final Json prompt = {
      'label': 'Level up',
      'steps': [
        {'key': 'hp', 'type': 'number'},
      ],
      'apply': [
        {
          'grant': 'features',
          'from': "ref(klass, concat('feature_ids_', level + 1))",
          'names': "ref(klass, concat('feature_names_', level + 1))",
          'carry': {'class': "ref(klass, 'name')"},
          'source': 'klass',
        },
        {'grant': 'skills', 'from': "'History, Stealth'"},
        {'grant': 'features', 'from': 'row.feature_ids_9'},
      ],
    };

    test('works out its formulas into grants, recorded under their source or the prompt one', () {
      final plan = planPrompt(
        prompt,
        document: doc,
        data: {},
        context: {
          'level': 1,
          'klass': {'_ref': 'fighter'},
          '_entries': {'fighter': fighter},
        },
        answers: {'hp': 5},
        row: fighter,
        source: 'background',
      );
      expect(plan.patch, isEmpty);
      expect(
        [for (final g in plan.grants) g.toJson()],
        [
          {
            'target': 'features',
            'pairs': [
              ['action-surge', 'Action Surge'],
              ['tactical-mind', 'Tactical Mind'],
            ],
            'carried': {'class': 'Fighter'},
            'source': 'klass',
          },
          {
            'target': 'skills',
            'pairs': [
              ['History', ''],
              ['Stealth', ''],
            ],
            'carried': <String, Object?>{},
            'source': 'background',
          },
        ],
      );
    });

    test("grants an entry step's answer on its own, and pairs names by position", () {
      final plan = planPrompt(
        {
          'label': 'Gifts',
          'steps': [
            {'key': 'gift', 'type': 'entry', 'content_type': 'feature'},
          ],
          'apply': [
            {'grant': 'features', 'from': 'answer.gift'},
            // The empty slot in the names keeps 'C' on 'c'.
            {'grant': 'features', 'from': 'row.ids', 'names': "'A,,C'"},
          ],
        },
        document: doc,
        data: {},
        context: {},
        answers: {
          'gift': {'_ref': 'alert', 'name': 'Alert'},
        },
        row: {
          'ids': ['a', 'b', 'c'],
        },
      );
      expect(
        [for (final g in plan.grants) g.toJson()['pairs']],
        [
          [
            ['alert', ''],
          ],
          [
            ['a', 'A'],
            ['b', ''],
            ['c', 'C'],
          ],
        ],
      );
    });

    test('grants a reference the catalog has as the list type, a named entry otherwise', () async {
      final asked = <List<String>>[];
      final patch = await planGrants(
        const [
          PromptGrant(
            target: 'features',
            pairs: [
              ('action-surge', 'Action Surge'),
              ('tactical-mind', 'Tactical Mind'),
              ('second-wind', 'Second Wind'),
            ],
            carried: {'class': 'Fighter'},
            source: 'klass',
          ),
          PromptGrant(target: 'skills', pairs: [('History', ''), ('Stealth', '')]),
        ],
        document: doc,
        data: {
          'features': [
            {'_ref': 'second-wind'},
          ],
          'skills': ['Arcana'],
          '_granted': {
            'klass': {
              'features': ['second-wind'],
            },
          },
        },
        lookup: (ids) async {
          asked.add(ids);
          return {
            'action-surge': const ResolvedEntry(contentType: 'feature', source: 'xphb'),
            'tactical-mind': const ResolvedEntry(contentType: 'spell'),
            'second-wind': const ResolvedEntry(contentType: 'feature'),
          };
        },
      );
      expect(asked, [
        ['action-surge', 'tactical-mind', 'second-wind'],
      ]);
      expect(patch, {
        'features': [
          {'_ref': 'second-wind'},
          {'_ref': 'action-surge', '_source': 'xphb'},
          {'_inline': true, 'class': 'Fighter', 'name': 'Tactical Mind'},
        ],
        // Stealth is not one of the multiselect's options.
        'skills': ['Arcana', 'History'],
        '_granted': {
          'klass': {
            'features': ['second-wind', 'action-surge', 'Tactical Mind'],
          },
        },
      });
    });

    test('reads the sheet once the catalog has answered, when given a way to read it', () async {
      Json data = {'features': <Object?>[]};
      final patch = await planGrants(
        const [
          PromptGrant(target: 'features', pairs: [('action-surge', 'Action Surge')]),
        ],
        document: doc,
        readData: () => data,
        lookup: (_) async {
          data = {
            'features': [
              {'_inline': true, 'name': 'Hand'},
            ],
          };
          return {};
        },
      );
      expect(patch, {
        'features': [
          {'_inline': true, 'name': 'Hand'},
          {'_inline': true, 'name': 'Action Surge'},
        ],
      });
    });

    test('falls back to named entries when the catalog cannot be asked', () async {
      final patch = await planGrants(
        const [
          PromptGrant(target: 'features', pairs: [('action-surge', 'Action Surge')]),
        ],
        document: doc,
        data: {},
        lookup: (_) async => throw Exception('offline'),
      );
      expect(patch, {
        'features': [
          {'_inline': true, 'name': 'Action Surge'},
        ],
      });
    });
  });

  group('stepLabel', () {
    test('shows the label formula worked out, else the label', () {
      final Json s = {
        'key': 'swap',
        'type': 'select',
        'label': 'Replace an option?',
        'label_formula': "kind != '' ? concat('Replace one ', kind, '?') : ''",
      };
      expect(stepLabel(s, {'kind': 'Metamagic'}), 'Replace one Metamagic?');
      expect(stepLabel(s, {'kind': ''}), 'Replace an option?');
      expect(stepLabel({...s, 'label_formula': 'missing('}, {}), 'Replace an option?');
    });

    test('falls back to the label for anything but text that is not blank', () {
      final Json s = {'key': 'swap', 'type': 'select', 'label': 'Replace an option?'};
      for (final formula in ['false', '0', 'level', "'  '"]) {
        expect(stepLabel({...s, 'label_formula': formula}, {'level': 0}), 'Replace an option?');
      }
    });
  });

  group('startPrompt', () {
    final Json doc = {
      'prompts': {
        'level_up': {
          'label': 'Level up',
          'steps': [
            {'key': 'x', 'type': 'number'},
          ],
          'apply': <Object?>[],
        },
      },
      'start_prompt': {'prompt': 'level_up', 'when': 'level == 0'},
    };

    test('names the prompt while its condition holds', () {
      expect(startPrompt(doc, {'level': 0}), 'level_up');
      expect(startPrompt(doc, {'level': 1}), isNull);
      expect(
        startPrompt({
          ...doc,
          'start_prompt': {'prompt': 'level_up'},
        }, {}),
        'level_up',
      );
    });

    test('names nothing for a prompt the sheet lacks', () {
      expect(
        startPrompt(
          {
            ...doc,
            'start_prompt': {'prompt': 'gone'},
          },
          {'level': 0},
        ),
        isNull,
      );
    });
  });

  group('pending prompts', () {
    const request = PromptRequest(
      prompt: 'lineage',
      source: 'species',
      ref: 'elf',
      row: {'name': 'Elf'},
    );

    test('keeps a prompt put off once, without its row', () {
      final patch = withPending({}, request);
      expect(patch, {
        '_pending_prompts': [
          {'prompt': 'lineage', 'source': 'species', 'ref': 'elf'},
        ],
      });
      expect(withPending(patch, request), isEmpty);
      expect(pendingPrompts(patch), hasLength(1));
    });

    test('forgets it once answered, and every prompt of a field picked again', () {
      final Json data = {
        '_pending_prompts': [
          {'prompt': 'lineage', 'source': 'species', 'ref': 'elf'},
          {'prompt': 'level_up'},
        ],
      };
      expect(withoutPending(data, request), {
        '_pending_prompts': [
          {'prompt': 'level_up'},
        ],
      });
      expect(withoutPending(data, const PromptRequest(prompt: 'nope')), isEmpty);
      expect(withoutPendingFrom(data, 'species'), {
        '_pending_prompts': [
          {'prompt': 'level_up'},
        ],
      });
      expect(withoutPendingFrom(data, 'background'), isEmpty);
    });
  });

  group('listPick', () {
    test('takes out nothing when the entry has no row', () {
      expect(
        listPick({
          'feats': [
            {'_ref': 'tough'},
          ],
        }, const PromptPick.remove('feats', {'_ref': 'lucky'})),
        isEmpty,
      );
      expect(listPick({}, const PromptPick.remove('feats', {'_ref': 'lucky'})), isEmpty);
    });

    test("takes out the copy from the answer's source when the list holds the id twice", () {
      final Json data = {
        'feats': [
          {'_ref': 'alert', '_source': 'phb'},
          {'_ref': 'alert', '_source': 'xphb'},
        ],
      };
      expect(
        listPick(
          data,
          const PromptPick.remove('feats', {'_ref': 'alert', '_source': 'xphb'}),
        )['feats'],
        [
          {'_ref': 'alert', '_source': 'phb'},
        ],
      );
      // An answer from neither source takes the first.
      expect(
        listPick(
          data,
          const PromptPick.remove('feats', {'_ref': 'alert', '_source': 'tce'}),
        )['feats'],
        [
          {'_ref': 'alert', '_source': 'xphb'},
        ],
      );
    });

    test('finds a freeform row by its name, in any case, and a reference only by its id', () {
      final Json data = {
        'feats': [
          {'_inline': true, 'name': 'Lucky'},
          {'_ref': 'tough'},
        ],
      };
      expect(
        listPick(data, const PromptPick.remove('feats', {'_ref': 'x', 'name': 'lucky'}))['feats'],
        [
          {'_ref': 'tough'},
        ],
      );
      // A name is not a reference's id.
      expect(listPick(data, const PromptPick.remove('feats', {'name': 'Tough'})), isEmpty);
    });

    test('drops the row from its records, unless a row still on the list answers to it', () {
      final Json granted = {
        '_granted': {
          'origin_feat': {
            'feats': ['Tough'],
          },
          'klass': {
            'skills': ['x'],
          },
        },
      };
      // The hand-added reference goes; the granted freeform row stays, and so
      // does the record standing for it.
      final Json both = {
        'feats': [
          {'_ref': 'tough'},
          {'_inline': true, 'name': 'Tough'},
        ],
        ...granted,
      };
      expect(listPick(both, const PromptPick.remove('feats', {'_ref': 'tough', 'name': 'Tough'})), {
        'feats': [
          {'_inline': true, 'name': 'Tough'},
        ],
      });
      // The only row goes, and its record with it, in any case.
      final Json one = {
        'feats': [
          {'_inline': true, 'name': 'Tough'},
        ],
        ...granted,
      };
      expect(listPick(one, const PromptPick.remove('feats', {'name': 'TOUGH'})), {
        'feats': <Object?>[],
        '_granted': {
          'origin_feat': {'feats': <Object?>[]},
          'klass': {
            'skills': ['x'],
          },
        },
      });
    });
  });

  group('a prompt pick into a content_list', () {
    final Json doc = {
      'fields': {
        'level': {'type': 'number'},
        'feats': {
          'type': 'content_list',
          'content_type': 'feat',
          'per_entry_fields': {
            'from_level': {'type': 'number'},
            'uses': {'type': 'number', 'default_from': 'row.uses_per_level * level'},
            'ready': {'type': 'checkbox', 'default': true},
          },
        },
      },
    };

    test('starts the per-entry fields it does not set, as an entry added by hand', () {
      final Json entry = {'_ref': 'lucky', 'name': 'Lucky', 'uses_per_level': 2};
      final plan = planPrompt(
        {
          'label': 'Feat',
          'steps': [
            {'key': 'feat', 'type': 'entry', 'content_type': 'feat'},
          ],
          'apply': [
            {
              'pick': 'feats',
              'entry': 'answer.feat',
              'values': {'from_level': 'level'},
            },
          ],
        },
        document: doc,
        data: {},
        context: {'level': 3},
        answers: {'feat': entry},
      );
      expect(picksOf(plan), [
        {
          'field': 'feats',
          'add': {
            '_ref': 'lucky',
            '_per': {'from_level': 3, 'uses': 6, 'ready': true},
          },
          'entry': entry,
        },
      ]);
    });

    test('starts a granted entry too, from the entry the catalog sends', () async {
      final patch = await planGrants(
        const [
          PromptGrant(target: 'feats', pairs: [('lucky', 'Lucky')]),
        ],
        document: doc,
        data: {},
        lookup: (_) async => {
          'lucky': const ResolvedEntry(
            contentType: 'feat',
            source: 'srd',
            name: 'Lucky',
            data: {'uses_per_level': 1},
          ),
        },
        sheet: () => {'level': 4},
      );
      expect(patch['feats'], [
        {
          '_ref': 'lucky',
          '_source': 'srd',
          '_per': {'uses': 4, 'ready': true},
        },
      ]);
    });
  });
}

// The web app's promptPages.test.ts, case for case.
import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

Json feat(String id, [Json data = const {}]) =>
    entryAnswer(entryId: id, name: id, source: 'phb', data: data);

List<Object?> refs(List<Json>? entries) => [for (final e in entries!) e['_ref']];

void main() {
  group('promptPages', () {
    test('is one page holding every step when the prompt is not paged', () {
      final Json prompt = {
        'label': 'P',
        'steps': [
          {'key': 'a', 'type': 'number', 'page': 'one'},
          {'key': 'b', 'type': 'number'},
        ],
        'apply': <Object?>[],
      };
      expect(
        [for (final p in promptPages(prompt)) p.toJson()],
        [
          {
            'name': '',
            'keys': ['a', 'b'],
          },
        ],
      );
    });

    test('pages by name in the order first named, a step without one alone', () {
      final Json prompt = {
        'label': 'P',
        'paged': true,
        'pages': {
          'feat': {'label': 'Feat', 'later': 'feat_later'},
          // Not a page of the prototype's: an own key only.
          'constructor': {'label': 'Built'},
        },
        'steps': [
          {'key': 'hp', 'type': 'number'},
          {
            'key': 'kind',
            'type': 'select',
            'options': ['a'],
            'page': 'feat',
          },
          {'key': 'spells', 'type': 'number', 'page': 'spells'},
          {'key': 'which', 'type': 'entry', 'content_type': 'feat', 'page': 'feat'},
          {'key': 'x', 'type': 'number', 'page': 'constructor'},
        ],
        'apply': <Object?>[],
      };
      expect(
        [for (final p in promptPages(prompt)) p.toJson()],
        [
          {
            'name': '#hp',
            'keys': ['hp'],
          },
          {
            'name': 'feat',
            'label': 'Feat',
            'later': 'feat_later',
            'keys': ['kind', 'which'],
          },
          {
            'name': 'spells',
            'keys': ['spells'],
          },
          {
            'name': 'constructor',
            'label': 'Built',
            'keys': ['x'],
          },
        ],
      );
      expect(promptPages({...prompt, 'pages': null})[2].toJson(), {
        'name': 'spells',
        'keys': ['spells'],
      });
    });
  });

  group('promptState', () {
    final Json feats = {
      'key': 'feats',
      'type': 'entries',
      'content_type': 'feat',
      'count': 3,
      'filter': "entry.needs == '' or has_ref(answer.feats, entry.needs)",
    };
    final catalog = [
      feat('a', {'needs': ''}),
      feat('b', {'needs': 'a'}),
      feat('c', {'needs': 'b'}),
      feat('d', {'needs': 'z'}),
    ];
    final catalogs = {catalogKey(feats)!: CatalogRead.entries(catalog)};
    final Json prompt = {
      'label': 'P',
      'steps': [feats],
      'apply': <Object?>[],
    };
    PromptState state(
      Json prompt, {
      required Json answers,
      Map<String, CatalogRead>? reads,
      Set<String> skipped = const {},
    }) => promptState(
      prompt,
      context: {},
      document: {},
      data: {},
      catalogs: reads ?? catalogs,
      answers: answers,
      skipped: skipped,
    );

    test('offers an option once its prerequisite is picked in the same step', () {
      final none = state(prompt, answers: {});
      expect(refs(none.steps[0].options), ['a']);
      final withA = state(
        prompt,
        answers: {
          'feats': [catalog[0]],
        },
      );
      expect(refs(withA.steps[0].options), ['a', 'b']);
      expect(withA.dropped, isEmpty);
    });

    test('lets go of choices whose prerequisite went, and those resting on them', () {
      final s = state(
        prompt,
        answers: {
          'feats': [catalog[1], catalog[2]],
        },
      );
      expect(s.dropped, {'feats': null});
      expect(s.answers, isEmpty);
      expect(refs(s.steps[0].options), ['a']);
    });

    test('needs no more entries than the catalog offers', () {
      final answers = {
        'feats': [catalog[0], catalog[1], catalog[2]],
      };
      expect(state(prompt, answers: answers).steps[0].answered, isTrue);
      // Only a, b and c are ever offered: three of them complete a count of four.
      final Json four = {
        ...prompt,
        'steps': [
          {...feats, 'count': 4},
        ],
      };
      expect(state(four, answers: answers).steps[0].answered, isTrue);
      expect(
        state(
          four,
          answers: {
            'feats': [catalog[0]],
          },
        ).steps[0].answered,
        isFalse,
      );
    });

    test("follows an earlier step's answer, letting an entry step's choice go", () {
      final Json spells = {
        'label': 'P',
        'steps': [
          {
            'key': 'cls',
            'type': 'select',
            'options': ['Wizard', 'Cleric'],
          },
          {
            'key': 'spell',
            'type': 'entry',
            'content_type': 'spell',
            'filter': 'entry.cls == answer.cls',
          },
        ],
        'apply': <Object?>[],
      };
      final bolt = entryAnswer(entryId: 'bolt', name: 'Bolt', data: {'cls': 'Wizard'});
      final heal = entryAnswer(entryId: 'heal', name: 'Heal', data: {'cls': 'Cleric'});
      final reads = {
        catalogKey((spells['steps']! as List)[1] as Json)!: CatalogRead.entries([bolt, heal]),
      };
      final kept = state(spells, reads: reads, answers: {'cls': 'Wizard', 'spell': bolt});
      expect(kept.dropped, isEmpty);
      expect(kept.answers['spell'], same(bolt));
      final changed = state(spells, reads: reads, answers: {'cls': 'Cleric', 'spell': bolt});
      expect(changed.dropped, {'spell': null});
      expect(refs(changed.steps[1].options), ['heal']);
      expect(changed.steps[1].answered, isFalse);
    });

    test('leaves an answer alone while its catalog is read, and says why a read failed', () {
      final loading = state(
        prompt,
        reads: {},
        answers: {
          'feats': [catalog[2]],
        },
      );
      expect(loading.dropped, isEmpty);
      expect(loading.steps[0].options, isNull);
      expect(loading.steps[0].answered, isFalse);
      final failed = state(
        prompt,
        reads: {catalogKey(feats)!: const CatalogRead.failed('Offline')},
        answers: {},
      );
      expect(failed.steps[0].options, isEmpty);
      expect(failed.steps[0].failed, 'Offline');
    });

    test("keeps a skipped page's steps showing but answered by nobody, blocking nothing", () {
      final Json paged = {
        'label': 'P',
        'paged': true,
        'steps': [
          {'key': 'hp', 'type': 'number'},
          {
            'key': 'kind',
            'type': 'select',
            'options': ['a'],
            'page': 'feat',
          },
        ],
        'apply': <Object?>[],
      };
      final s = state(paged, answers: {'hp': 3, 'kind': 'a'}, skipped: {'feat'});
      expect(
        [
          for (final st in s.steps) [st.step['key'], st.skipped, st.answered],
        ],
        [
          ['hp', false, true],
          ['kind', true, true],
        ],
      );
      expect(s.answers, {'hp': 3});
    });

    test('passes over a step its visible_if hides, reading only the answers shown before it', () {
      final Json branch = {
        'label': 'P',
        'steps': [
          {
            'key': 'kind',
            'type': 'select',
            'options': ['asi', 'feat'],
          },
          {'key': 'asi', 'type': 'number', 'visible_if': "answer.kind == 'asi'"},
        ],
        'apply': <Object?>[],
      };
      final s = state(branch, answers: {'kind': 'feat', 'asi': 2});
      expect([for (final st in s.steps) st.step['key']], ['kind']);
      expect(s.answers, {'kind': 'feat'});
    });

    test('waits for its whole count when the catalog could not be read', () {
      final failed = state(
        prompt,
        reads: {catalogKey(feats)!: const CatalogRead.failed('Offline')},
        answers: {},
      );
      expect(failed.steps[0].answered, isFalse);
    });

    test('keeps nothing ticked once its count works out to nothing', () {
      final Json counted = {
        'label': 'P',
        'steps': [
          {
            'key': 'cls',
            'type': 'select',
            'options': ['Wizard', 'Fighter'],
          },
          {...feats, 'filter': null, 'count': "answer.cls == 'Wizard' ? 1 : 0"},
        ],
        'apply': <Object?>[],
      };
      final wizard = state(
        counted,
        answers: {
          'cls': 'Wizard',
          'feats': [catalog[0]],
        },
      );
      expect(wizard.dropped, isEmpty);
      final fighter = state(
        counted,
        answers: {
          'cls': 'Fighter',
          'feats': [catalog[0]],
        },
      );
      expect(fighter.dropped, {'feats': null});
      expect(fighter.answers, {'cls': 'Fighter'});
      expect(fighter.steps[1].answered, isTrue);
    });
  });
}

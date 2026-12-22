import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

MetadataDiffField d(String field, String status, Object? incoming) =>
    MetadataDiffField.fromJson({'field': field, 'status': status, 'incoming': incoming});

CodexCompareResponse compare(Map<String, Object?> extra) => CodexCompareResponse.fromJson({
  'linked': false,
  'fields': [
    {'field': 'description', 'local': 'a', 'remote': 'b', 'status': 'differs'},
    {
      'field': 'tags',
      'local': ['x'],
      'remote': ['x'],
      'status': 'same',
    },
    {'field': 'isbn', 'local': '9', 'remote': null, 'status': 'only_local'},
    {'field': 'year', 'local': null, 'remote': 1, 'status': 'only_remote'},
  ],
  'cover': {'local': true, 'status': 'only_local'},
  'attribution_sources': [],
  'attributions': [],
  ...extra,
});

void main() {
  test('values read as text', () {
    expect(formatValue(null), '');
    expect(formatValue(['a', 'b']), 'a, b');
    expect(
      formatValue([
        {'name': 'Press'},
        {'label': 'Site', 'url': 'https://x'},
        {'url': 'https://y'},
      ]),
      'Press, Site: https://x, https://y',
    );
    expect(formatValue(2018), '2018');
    expect(fieldLabel('product_code'), 'Product code');
    expect(fieldLabel('dice_materials'), 'Dice and materials');
    expect(fieldLabel('edition'), 'Edition');
    expect(diffStatusLabel('only_incoming'), 'New');
  });

  test('fetched fields: only new ones ticked; applying sends what is ticked', () {
    final fields = [
      d('isbn', 'only_incoming', '978'),
      d('title', 'differs', 'T'),
      d('year', 'same', 1),
    ];
    expect(defaultFetchSelection(fields), {'isbn'});
    expect(fetchPayload(fields, {'isbn', 'title'}), {'isbn': '978', 'title': 'T'});
    expect(fetchPayload(fields, {}), isEmpty);
  });

  test('a send to Grimoire Codex DB: fields, credit, system and revision', () {
    final c = compare({
      'linked': true,
      'revision': 7,
      'system': {'id': 's', 'name': 'Mothership', 'codex_id': 'linked'},
    });
    expect(codexDefaultFields(c), {'description', 'isbn'});
    expect(codexSourceUrlOk(''), isTrue);
    expect(codexSourceUrlOk('ftp://x'), isFalse);
    expect(codexSourceUrlOk('https://x.example/p'), isTrue);
    final body = codexSubmitBody(
      c,
      fields: {'isbn'},
      cover: false,
      note: 'n',
      sourceUrl: ' https://src ',
      sourceName: 'Store',
    );
    // Tags are credited too: Grimoire Codex DB holds them unchanged.
    expect(body, {
      'fields': ['isbn'],
      'note': 'n',
      'cover': false,
      'sources': ['https://src'],
      'attribution': {
        'source': 'Store',
        'url': 'https://src',
        'fields': ['tags'],
      },
      'base_revision': 7,
    });
    expect(
      codexSubmitBody(
        c,
        fields: {},
        cover: true,
        note: '',
        credit: false,
        sourceName: 'Store',
        sourceUrl: 'https://src',
      ),
      isNot(contains('attribution')),
    );
    expect(
      codexCanSend(c, fields: {}, cover: true, crediting: false, sourceUrl: '', system: ''),
      isTrue,
      reason: 'a linked record takes a cover alone',
    );
    expect(
      codexCanSend(c, fields: {}, cover: false, crediting: false, sourceUrl: '', system: ''),
      isFalse,
    );
    // A new record needs fields: a cover alone is not one.
    expect(
      codexCanSend(
        compare({}),
        fields: {},
        cover: true,
        crediting: true,
        sourceUrl: '',
        system: '',
      ),
      isFalse,
    );
    expect(
      codexCanSend(
        c,
        fields: {'isbn'},
        cover: false,
        crediting: false,
        sourceUrl: 'nope',
        system: '',
      ),
      isFalse,
    );
  });

  test("a new book's system: an exact match, a new one, or the reader's choice", () {
    Map<String, Object?> sys(List<String> names) => {
      'system': {
        'id': 's',
        'name': 'Mothership',
        'codex_id': null,
        'candidates': [
          for (final n in names) {'codex_id': 'c-$n', 'name': n, 'label': n, 'url': ''},
        ],
      },
    };
    expect(codexInitialSystem(compare(sys(['mothership ', 'Other']))), 'c-mothership ');
    expect(codexInitialSystem(compare(sys([]))), codexCreateSystem);
    expect(codexInitialSystem(compare(sys(['Close Enough']))), '');
    expect(codexInitialSystem(compare({})), '');
    final c = compare(sys(['Close Enough']));
    expect(
      codexCanSend(c, fields: {'isbn'}, cover: false, crediting: false, sourceUrl: '', system: ''),
      isFalse,
    );
    expect(codexSubmitBody(c, fields: {'isbn'}, cover: false, note: '', system: 'c-x')['system'], {
      'codex_id': 'c-x',
    });
    expect(
      codexSubmitBody(
        c,
        fields: {'isbn'},
        cover: false,
        note: '',
        system: codexCreateSystem,
      )['system'],
      {'create': true},
    );
    expect(
      codexResultText(CodexSubmitResponse.fromJson({'status': 'applied'})),
      'Sent and live on Grimoire Codex DB.',
    );
    expect(
      codexResultText(CodexSubmitResponse.fromJson({'status': 'waiting_for_system'})),
      contains('waits for review'),
    );
  });
}

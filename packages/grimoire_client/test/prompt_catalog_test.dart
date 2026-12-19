// The web app's promptCatalog.test.ts, case for case.
import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

final Json featStep = {
  'key': 'feat',
  'type': 'entry',
  'content_type': 'feat',
  'filters': {'category': 'General'},
  'filter': 'entry.level <= level',
};

void main() {
  group('catalogKey', () {
    test('is shared by steps reading the same content type with the same filters', () {
      final Json one = {
        ...featStep,
        'filters': {'a': 1, 'b': 'x'},
      };
      final Json two = {
        'key': 'more',
        'type': 'entries',
        'content_type': 'feat',
        'filters': {'b': 'x', 'a': '1'},
      };
      expect(catalogKey(one), catalogKey(two));
      expect(
        catalogKey({
          ...one,
          'filters': {'a': 2, 'b': 'x'},
        }),
        isNot(catalogKey(one)),
      );
      expect(catalogKey({...one, 'content_type': 'spell'}), isNot(catalogKey(one)));
    });

    test('is undefined for a step that reads no catalog', () {
      expect(catalogKey({'key': 'n', 'type': 'number'}), isNull);
      expect(catalogKey({'key': 'e', 'type': 'entry'}), isNull);
    });
  });

  group('loadCatalog', () {
    test('reads every page, with the fixed filters, and keeps every entry', () async {
      final pages = <int, List<Json>>{
        1: [
          for (var i = 0; i < 200; i++)
            {
              'entry_id': 'f$i',
              'name': 'F$i',
              'data': {'level': i.isOdd ? 1 : 8},
            },
        ],
        2: [
          {
            'entry_id': 'alert',
            'name': 'Alert',
            'data': {'level': 1},
          },
        ],
      };
      final asked = <List<Object?>>[];
      final found = await loadCatalog(featStep, (type, filters, page, size) async {
        asked.add([type, filters, page, size]);
        return CatalogResponse.fromJson({'entries': pages[page] ?? const <Json>[], 'total': 201});
      });
      expect(asked, [
        [
          'feat',
          {'category': 'General'},
          1,
          200,
        ],
        [
          'feat',
          {'category': 'General'},
          2,
          200,
        ],
      ]);
      // The filter formula is not the read's business.
      expect(found, hasLength(201));
      expect(found.last, allOf(containsPair('_ref', 'alert'), containsPair('name', 'Alert')));
      expect(found.last, containsPair('level', 1));
    });

    test('stops at the last short page', () async {
      var calls = 0;
      await loadCatalog(featStep, (type, filters, page, size) async {
        calls += 1;
        return CatalogResponse.fromJson({
          'entries': [
            {'entry_id': 'a', 'name': 'A'},
          ],
        });
      });
      expect(calls, 1);
    });
  });

  group('passesFilter', () {
    final alert = entryAnswer(entryId: 'alert', name: 'Alert', data: {'level': 1});
    final boon = entryAnswer(entryId: 'boon', name: 'Boon', data: {'level': 19});

    test('reads the candidate as entry beside the sheet', () {
      expect(passesFilter(featStep, alert, {'level': 4}), isTrue);
      expect(passesFilter(featStep, boon, {'level': 4}), isFalse);
      expect(filterCatalog(featStep, [alert, boon], {'level': 20}), [alert, boon]);
    });

    test(
      'lets everything through without a filter, and nothing through one that does not parse',
      () {
        expect(passesFilter({...featStep, 'filter': null}, boon, {}), isTrue);
        expect(
          passesFilter({...featStep, 'filter': 'entry.level <='}, alert, {'level': 4}),
          isFalse,
        );
        // Remembered as broken, not parsed into something else the second time.
        expect(
          passesFilter({...featStep, 'filter': 'entry.level <='}, alert, {'level': 4}),
          isFalse,
        );
      },
    );
  });

  test('entryKey tells the same id from two sources apart', () {
    expect(
      entryKey({'_ref': 'alert', '_source': 'phb'}),
      isNot(entryKey({'_ref': 'alert', '_source': 'xphb'})),
    );
    expect(entryKey({'_ref': 'alert'}), ':alert');
  });
}

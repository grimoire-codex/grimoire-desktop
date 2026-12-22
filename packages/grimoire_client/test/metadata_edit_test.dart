import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

void main() {
  test('text helpers: slugs, lists, links, tags, dates', () {
    expect(slugify('  GM Tools & Tables!  '), 'gm-tools-tables');
    expect(slugify('Core_Rules  2e'), 'core-rules-2e');
    expect(slugify('---'), '');
    expect(splitCsv(' a, b ,, c '), ['a', 'b', 'c']);
    expect(cleanLinks([(label: ' Site ', url: ' https://x '), (label: '', url: ' ')]), [
      {'label': 'Site', 'url': 'https://x'},
    ]);
    expect(tagProblem('a/b'), isNotNull);
    expect(tagProblem(r'a\b'), isNotNull);
    expect(tagProblem(' '), isNotNull);
    expect(tagProblem('fine'), isNull);
    expect(dateProblem('2018', '7', '31'), isNull);
    expect(dateProblem('', '', ''), isNull);
    expect(dateProblem('2018', '13', ''), 'The month should be 1 to 12.');
    expect(dateProblem('2018', '2', '32'), 'The day should be 1 to 31.');
    expect(dateProblem('2018', '', '3'), 'A day needs a month.');
    expect(dateProblem('', '3', ''), 'A month needs a year.');
    expect(dateProblem('0', '', ''), isNotNull);
    expect(parseDate('2018', ' 7', ''), (year: 2018, month: 7, day: null));
  });

  test('only what changed is sent; who sees it only by an admin', () {
    final book = BookDetail.fromJson({
      'id': 'b',
      'title': 'T',
      'filename': 'T.pdf',
      'tags': ['x'],
      'urls': [
        {'label': 'a', 'url': 'u'},
      ],
      'description': null,
      'access_level': null,
    });
    final original = bookEditFields(book);
    expect(original['description'], '');
    expect(original['category'], 'core');
    expect(fieldChanges(original, {...original}, admin: true, book: true), isEmpty);
    // Blank and none are the same.
    expect(fieldChanges(original, {...original, 'publisher': null}, admin: true), isEmpty);
    expect(
      fieldChanges(original, {
        ...original,
        'tags': ['x', 'y'],
        'title': 'T2',
      }, admin: false),
      {
        'tags': ['x', 'y'],
        'title': 'T2',
      },
    );
    expect(
      fieldChanges(original, {
        ...original,
        'urls': [
          {'label': 'a', 'url': 'u2'},
        ],
      }, admin: false),
      {
        'urls': [
          {'label': 'a', 'url': 'u2'},
        ],
      },
    );
    expect(fieldChanges(original, {...original, 'access_level': 'gm'}, admin: false), isEmpty);
    expect(fieldChanges(original, {...original, 'access_level': 'gm'}, admin: true), {
      'access_level': 'gm',
    });
    final restricted = {...original, 'access_level': 'gm'};
    expect(
      fieldChanges(restricted, {...restricted, 'access_level': null}, admin: true, book: true),
      {'access_level': 'inherit'},
    );
    final system = systemEditFields(
      SystemDetail.fromJson({
        'id': 's',
        'name': 'S',
        'access_level': '',
        'publishers': [
          {'name': 'P', 'url': ''},
        ],
      }),
    );
    expect(system['publishers'], [
      {'name': 'P', 'url': ''},
    ]);
    expect(fieldChanges(system, {...system, 'access_level': ''}, admin: true), isEmpty);
    expect(accessLevelNames.keys, ['', 'gm', 'admin']);
  });
}

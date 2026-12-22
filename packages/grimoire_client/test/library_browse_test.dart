import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

SystemSummary sys(
  String name, {
  String id = '',
  int books = 1,
  int pages = 0,
  int? year,
  List<String> genres = const [],
  List<String> tags = const [],
  String family = '',
  List<String> dice = const [],
  bool explicit = false,
  String container = '',
  int children = 0,
  String? parent,
  bool parentOnePage = false,
  bool agnostic = false,
  bool onePage = false,
  int collectionBooks = 0,
}) => SystemSummary.fromJson({
  'id': id.isEmpty ? name : id,
  'name': name,
  'book_count': books,
  'total_page_count': pages,
  'year': year,
  'genres': genres,
  'tags': tags,
  'system_family': family,
  'dice_materials': dice,
  'is_explicit': explicit,
  'container_kind': container,
  'child_count': children,
  'parent_id': parent,
  'parent_is_one_page': parentOnePage,
  'is_system_agnostic': agnostic,
  'is_one_page': onePage,
  'collection_book_count': collectionBooks,
});

List<String> names(List<SystemSummary> l) => [for (final s in l) s.name];

void main() {
  test('select filters: a value, none and any, without case', () {
    expect(matchesSelect(['Horror', 'Sci-fi'], 'horror'), isTrue);
    expect(matchesSelect('PbtA', 'pbta'), isTrue);
    expect(matchesSelect('', filterNone), isTrue);
    expect(matchesSelect(const <String>[], filterAny), isFalse);
    expect(matchesSelect('x', null), isTrue);
    expect(firstValue(['d6', 'd20']), 'd6');
  });

  test('a tag expression: groups ANDed, tags ORed, exclusions, old flat lists', () {
    final q = [
      {
        'mode': 'include',
        'tags': ['Building'],
      },
      {
        'mode': 'include',
        'tags': ['store', 'shop'],
      },
      {
        'mode': 'exclude',
        'tags': ['ruined'],
      },
    ];
    expect(matchesTagQuery(q, ['building', 'Shop']), isTrue);
    expect(matchesTagQuery(q, ['building']), isFalse);
    expect(matchesTagQuery(q, ['building', 'store', 'ruined']), isFalse);
    expect(describeTagQuery(q), 'Building AND (store OR shop) AND NOT (ruined)');
    // A flat list from an old preset meant "all of these".
    expect(matchesTagQuery(['a', 'b'], ['a']), isFalse);
    expect(matchesTagQuery(['a', 'b'], ['b', 'a']), isTrue);
    // The special values stand for having no tags, or any.
    expect(
      matchesTagQuery([
        {
          'mode': 'include',
          'tags': [filterNone],
        },
      ], const []),
      isTrue,
    );
    expect(
      matchesTagQuery([
        {
          'mode': 'include',
          'tags': [filterAny],
        },
      ], const []),
      isFalse,
    );
    expect(
      queryTags([
        {
          'tags': ['a', filterAny],
        },
        {
          'tags': ['a', 'b'],
        },
      ]),
      ['a', 'b'],
    );
    expect(
      tagGroups([
        null,
        {'tags': <String>[]},
      ]),
      isEmpty,
    );
    expect(
      toggleQueryTag([
        {
          'tags': ['a', 'b'],
        },
      ], 'A'),
      [
        const TagGroup(['b']),
      ],
    );
    expect(toggleQueryTag(null, 'x'), [
      const TagGroup(['x']),
    ]);
  });

  test('state: read as the web saves it, counted, and set filter by filter', () {
    final s = SortFilterState.fromJson({
      'sort': 'year',
      'order': 'desc',
      'filters': {'search': 'mo', 'genre': 'Horror', 'favorites': true, 'tags': []},
    });
    expect(s.descending, isTrue);
    expect(s.search, 'mo');
    expect(s.activeCount, 2, reason: 'search and an empty tag list do not count');
    expect(s.withFilter('favorites', false).filters.containsKey('favorites'), isFalse);
    expect(s.withFilter('genre', '').filters.containsKey('genre'), isFalse);
    expect(s.withFilter('explicit', false).filters['explicit'], isFalse);
    expect(SortFilterState.fromJson(s.toJson()), s);
    expect(SortFilterState.fromJson(null), const SortFilterState());
  });

  test('systems filtered and sorted as the web does', () {
    final all = [
      sys('Mothership', pages: 50, year: 2018, genres: ['Horror'], tags: ['sci-fi']),
      sys('Alien', books: 4, pages: 900, year: 2019, genres: ['horror'], explicit: true),
      sys('Élan', books: 2, pages: 100, family: 'PbtA', dice: ['d6']),
      sys('Dune', books: 3, year: 2021, family: 'pbta'),
    ];
    expect(names(applySystemSortFilter(all, const SortFilterState())), [
      'Alien',
      'Dune',
      'Élan',
      'Mothership',
    ]);
    SortFilterState st(String sort, {String order = 'asc', Map<String, Object?> f = const {}}) =>
        SortFilterState(sort: sort, order: order, filters: f);
    expect(names(applySystemSortFilter(all, st('book_count', order: 'desc'))).first, 'Alien');
    expect(names(applySystemSortFilter(all, st('page_count'))), [
      'Dune',
      'Mothership',
      'Élan',
      'Alien',
    ]);
    // No year goes last, either way round.
    expect(names(applySystemSortFilter(all, st('year'))).last, 'Élan');
    expect(names(applySystemSortFilter(all, st('year', order: 'desc'))), [
      'Dune',
      'Alien',
      'Mothership',
      'Élan',
    ]);
    expect(names(applySystemSortFilter(all, st('name', f: {'genre': 'HORROR'}))), [
      'Alien',
      'Mothership',
    ]);
    expect(names(applySystemSortFilter(all, st('name', f: {'family': filterNone}))), [
      'Alien',
      'Mothership',
    ]);
    expect(
      names(
        applySystemSortFilter(
          all,
          st(
            'name',
            f: {
              'dice': ['d6'],
            },
          ),
        ),
      ),
      ['Élan'],
    );
    expect(names(applySystemSortFilter(all, st('name', f: {'explicit': false}))), [
      'Dune',
      'Élan',
      'Mothership',
    ]);
    expect(names(applySystemSortFilter(all, st('name', f: {'search': 'ÉL'}))), ['Élan']);
    expect(
      names(
        applySystemSortFilter(
          all,
          st('name', f: {'favorites': true}),
          isFavorite: (id) => id == 'Dune',
        ),
      ),
      ['Dune'],
    );
    expect(
      names(
        applySystemSortFilter(
          all,
          st(
            'name',
            f: {
              'tags': [
                {
                  'mode': 'include',
                  'tags': ['sci-fi'],
                },
              ],
            },
          ),
        ),
      ),
      ['Mothership'],
    );
    expect(filterOptions(all, (s) => s.genres), ['Horror', 'horror']);
  });

  test('ties keep the order they came in, however long the list', () {
    final many = [for (var i = 0; i < 60; i++) sys('S${i.toString().padLeft(2, '0')}', books: 3)];
    final sorted = applySystemSortFilter(many, const SortFilterState(sort: 'book_count'));
    expect(names(sorted), names(many));
    final down = applySystemSortFilter(
      many,
      const SortFilterState(sort: 'book_count', order: 'desc'),
    );
    expect(names(down), names(many));
  });

  test('a container ranks by what it holds, unless its games sit beside it', () {
    final all = [
      sys('D&D', books: 0, container: 'parent', children: 3, collectionBooks: 40),
      sys('Mothership', books: 5),
    ];
    final byBooks = const SortFilterState(sort: 'book_count', order: 'desc');
    expect(names(applySystemSortFilter(all, byBooks)).first, 'D&D');
    expect(names(applySystemSortFilter(all, byBooks, collectionTotals: false)).first, 'Mothership');
  });

  test('which systems the grid holds, grouped and flat', () {
    final dnd = sys('D&D', books: 0, container: 'parent', children: 2);
    final dnd5 = sys('D&D 5e', parent: 'D&D');
    final shared = sys('Shared', books: 2, container: 'family', children: 1);
    final empty = sys('Empty', books: 0);
    final agnostic = sys('Agnostic', agnostic: true);
    final onePage = sys('One Page', books: 0, container: 'one_page', children: 2, onePage: true);
    final tiny = sys('Tiny', parent: 'One Page', parentOnePage: true);
    final all = [dnd, dnd5, shared, empty, agnostic, onePage, tiny];
    expect(
      names([
        for (final s in all)
          if (inSystemGrid(s, grouped: true)) s,
      ]),
      ['D&D', 'Shared'],
    );
    expect(
      names([
        for (final s in all)
          if (inSystemGrid(s, grouped: false)) s,
      ]),
      ['D&D 5e', 'Shared'],
    );
    expect(
      names([
        for (final s in all)
          if (systemVisible(s) && isSpecialCollection(s)) s,
      ]),
      ['Agnostic', 'One Page'],
    );
    expect(hasContainers(all), isTrue);
    expect(hasContainers([dnd5, onePage]), isFalse);
    expect(containerLabel('parent'), 'System collection');
    expect(containerLabel('generic'), 'Collection');
    expect(containerLabel(''), '');
  });

  test('the letter rail: letters folded, runs, merged tabs, typing a letter', () {
    expect(indexLetter('Élan'), 'E');
    expect(indexLetter('æther'), 'A');
    expect(indexLetter('Łódź'), 'L');
    expect(indexLetter('13th Age'), '#');
    expect(indexLetter('…In Space!'), '#');
    expect(indexLetter('"Quoted"'), '#');
    expect(indexLetter('кольцо'), 'К');
    expect(indexLetter('ダンジョン'), 'ダ');
    expect(indexLetter(''), '#');
    expect(decadeKey(1994), '1990s');
    expect(decadeKey(null), '#');

    final items = ['Alien', 'Apoc', 'Blades', 'Cthulhu', 'Dune', 'Mothership', 'Zweihander'];
    final runs = buildRuns(items, indexLetter, (s) => s);
    expect(
      [for (final r in runs) '${r.label}${r.count}@${r.start}'],
      ['A2@0', 'B1@2', 'C1@3', 'D1@4', 'M1@5', 'Z1@6'],
    );
    expect(runs.first.preview, ['Alien', 'Apoc']);
    // A key that comes back after another runs again, with its own key.
    final again = buildRuns(['a', 'b', 'a2'], (s) => s[0], (s) => s);
    expect([for (final r in again) r.key], ['a', 'b', 'a~1']);

    final tabs = mergeTabs(runs, 4);
    expect([for (final t in tabs) t.label], ['A', 'B–C', 'D–M', 'Z']);
    expect(tabs[2].start, 4);
    expect(tabs[2].keys, ['D', 'M']);
    expect(tabMatches(tabs[2], 'g'), isTrue);
    expect(tabMatches(tabs[2], 'z'), isFalse);
    expect(tabMatches(tabs[0], 'á'), isTrue);
    expect(mergeTabs(runs, 0), hasLength(1));
    expect(railWorthwhile(30, 3), isTrue);
    expect(railWorthwhile(29, 9), isFalse);
    expect(railWorthwhile(80, 2), isFalse);
    expect(compareNames('élan', 'Elan') > 0, isTrue, reason: 'ties break on the raw text');
    expect(sortKey('Mörk Borg'), 'mork borg');
  });

  test('saved filters, pins and favorites: what is sent', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add('${r.method} ${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''} ${r.body}');
        Object body = {};
        if (r.url.path == '/api/saved-filters' && r.method == 'GET') {
          body = {
            'filters': [
              {
                'id': 'f1',
                'scope': 'systems',
                'name': 'Horror',
                'state': {'sort': 'name'},
                'is_default': true,
              },
            ],
          };
        } else if (r.url.path.startsWith('/api/saved-filters')) {
          body = {'id': 'f2', 'scope': 'systems', 'name': 'X', 'state': {}, 'is_default': false};
        } else if (r.url.path == '/api/pins' && r.method == 'GET') {
          body = {
            'pins': [
              {'id': 'p1', 'collection': 'systems', 'target': 's1'},
            ],
          };
        } else if (r.url.path == '/api/pins') {
          body = {'id': 'p2', 'collection': 'systems', 'target': 's2'};
        } else if (r.url.path == '/api/favorites' && r.method == 'GET') {
          body = {
            'favorites': [
              {'item_type': 'system', 'item_id': 's1'},
            ],
            'items': [],
          };
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    expect((await client.savedFilters('systems')).single.isDefault, isTrue);
    await client.saveFilter('systems', 'X', {'sort': 'year'}, asDefault: true);
    await client.setDefaultFilter('f1', false);
    await client.deleteFilter('f1');
    expect((await client.pins('systems')).single.target, 's1');
    await client.addPin('systems', 's2');
    await client.removePin('p1');
    expect((await client.favorites()).single.itemId, 's1');
    await client.addFavorite('system', 's2');
    await client.removeFavorite('system', 's 2');
    await client.systems(gameType: 'ttrpg', includeChildren: true, descriptionChars: 400);
    expect(sent, [
      'GET /api/saved-filters?scope=systems ',
      'POST /api/saved-filters {"scope":"systems","name":"X","state":{"sort":"year"},"is_default":true}',
      'PATCH /api/saved-filters/f1 {"is_default":false}',
      'DELETE /api/saved-filters/f1 ',
      'GET /api/pins?collection=systems ',
      'POST /api/pins {"collection":"systems","target":"s2"}',
      'DELETE /api/pins/p1 ',
      'GET /api/favorites ',
      'POST /api/favorites {"item_type":"system","item_id":"s2"}',
      'DELETE /api/favorites/system/s%202 ',
      'GET /api/systems?sort=name&order=asc&game_type=ttrpg&include_children=true&description_chars=400 ',
    ]);
  });
}

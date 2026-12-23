import 'fakes.dart';
import 'settings_helpers.dart' as settings;

/// A server with something on every page, named the way real libraries are:
/// long titles, long folder names, several badges at once.
FakeGrimoire world({String role = 'admin'}) {
  final s = settings.server(role: role);
  s.systems = [
    for (final (id, name, n) in [
      ('mo', 'Mothership', 6),
      ('dnd', 'Dungeons & Dragons 5th Edition (2014)', 184),
      ('cy', 'Cy_Borg', 12),
      ('wfrp', 'Warhammer Fantasy Roleplay 4th Edition', 48),
    ])
      {
        'id': id,
        'name': name,
        'book_count': n,
        'child_count': 0,
        'collection_book_count': 0,
        'collection_page_count': 0,
        'container_kind': '',
        'game_type': 'ttrpg',
        'category_depth': 2,
        'scope_path': 'books/$name',
        'urls': [
          {'label': 'Publisher', 'url': 'https://tuesdayknight.games'},
        ],
        'character_builder_urls': [
          {'label': '', 'url': 'https://builder.example'},
        ],
        'genres': ['Horror', 'Science fiction'],
        'tags': ['sci-fi', 'one-shot friendly'],
        'system_family': name,
        'year': 2018,
      },
  ];
  s.books = [
    for (final (id, title, category, folder) in [
      ('pg', 'Player Survival Guide', 'core', null),
      ('wd', 'Warden Operations Manual - Revised and Expanded Edition', 'core', null),
      (
        'dp',
        'Dead Planet: A Violent Incursion into the Land of the Living',
        'adventure',
        'Modules',
      ),
      ('gr', 'Gradient Descent', 'adventure', null),
    ])
      {
        'id': id,
        'title': title,
        'category': category,
        'folder': folder,
        'page_count': 40,
        'year': 2018,
        'genres': ['Horror'],
        'tags': ['space'],
        'product_code': 'TKG001',
        'added_at': '2099-01-01T00:00:00',
        'is_explicit': id == 'dp',
        'is_missing': false,
        'indexed': true,
        'game_system_id': 'mo',
      },
  ];
  s.campaigns
    ..add(
      FakeGrimoire.campaign(
        'c1',
        name: 'Fridays at the Yawning Portal: Dragon Heist',
        description: 'A **city** campaign.\n\n- Heists\n- Intrigue',
        players: [
          FakeGrimoire.player('p1', character: 'Vex the Uncommonly Long-Named'),
          FakeGrimoire.player('p2', guest: true),
        ],
      ),
    )
    ..add(FakeGrimoire.campaign('c2', name: 'Solo', group: false))
    ..add(FakeGrimoire.campaign('c3', name: 'Theirs', owner: 'p9', invitation: 'pending'));
  s.wiki
    ..add('c1', 'Places', id: 'places', sortOrder: 0)
    ..add(
      'c1',
      'Waterdeep',
      id: 'wd',
      parentId: 'places',
      body:
          '# Waterdeep\n\nCity of Splendors. See [[Goblin Camp]].\n\n## Docks\n\n||The steward lies.||'
          '\n\n| Ward | Feel | Who runs it |\n|---|---|---|\n| Docks | Rough | The Guild |',
    )
    ..add('c1', 'Goblin Camp', id: 'camp', sortOrder: 1, visibility: 'gm');
  s.resources['c1'] = [
    {
      'id': 'r1',
      'resource_type': 'map',
      'resource_id': 'cave',
      'name': 'Sword Coast - poster map, player version.png',
      'visibility': 'public',
    },
  ];
  for (final id in ['cave', 'deep', 'keep', 'glade']) {
    s.mapLibrary.add(
      'Tom Cartos/The Sunken Caverns of the Deep/$id 40x60 gridless.png',
      id: id,
      tags: ['Dungeon'],
      size: 2000,
    );
  }
  s.mapLibrary.folderTags['Tom Cartos'] = ['Painted'];
  s.tokenLibrary
    ..add('Monsters/goblin.png', id: 'goblin', tags: ['Small'], width: 280, height: 280)
    ..add('Monsters/orc.png', id: 'orc', explicit: true)
    ..add('Heroes/knight.png', id: 'knight');
  for (final (id, title) in [
    ('a1', 'Hearth and Home at the Prancing Pony'),
    ('a2', 'Brawl'),
    ('a3', 'Closing'),
  ]) {
    s.audioLibrary.add(
      'Inns/$id.mp3',
      id: id,
      extra: {
        'title': title,
        'artist': 'The Wandering Bards of Neverwinter',
        'album': 'Inns',
        'duration': 187,
        'track_number': 1,
        'disc_number': null,
        'has_artwork': false,
        'has_cover': false,
      },
    );
  }
  final d = s.duplicates
    ..copy('a', title: 'Guide', size: 500, pages: 10, refs: {'bookmarks': 2})
    ..copy('b', title: 'Guide (1)', size: 900, pages: 10, publisher: 'Tuesday Knight')
    ..group('g1', ['a', 'b'], reasons: ['title', 'text'], reason: 'Similar titles and text');
  d.status = {'running': false, 'finished_at': '2026-12-01T00:00:00'};
  return s;
}

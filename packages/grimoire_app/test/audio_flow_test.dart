import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/fake_player.dart';
import 'support/fakes.dart';

Map<String, Object?> tags({
  String title = '',
  String artist = '',
  String album = '',
  num duration = 180,
  int? track,
  bool art = false,
}) => {
  'title': title,
  'artist': artist,
  'album': album,
  'duration': duration,
  'track_number': track,
  'disc_number': null,
  'has_artwork': art,
  'has_cover': false,
};

/// An audio library: an album, some ambience, a missing file and an archive.
FakeGrimoire library() {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign('c1', name: 'Fridays', players: [FakeGrimoire.player('p1')]),
    );
  s.audioLibrary
    ..add(
      'Inns/01 Hearth.mp3',
      id: 'a1',
      extra: tags(title: 'Hearth', artist: 'Bard', album: 'Inns', duration: 187, track: 1),
    )
    ..add(
      'Inns/02 Brawl.mp3',
      id: 'a2',
      extra: tags(title: 'Brawl', track: 2),
    )
    ..add(
      'Inns/03 Closing.mp3',
      id: 'a3',
      extra: tags(title: 'Closing', track: 3),
    )
    ..add('Ambience/rain.ogg', id: 'rain', extra: tags())
    ..add('Ambience/thunder.ogg', id: 'thunder', extra: tags())
    ..add('Ambience/wind.ogg', id: 'gone', missing: true, extra: tags())
    ..add('Packs/sfx.zip', id: 'sfx', extra: tags())
    ..chapters['a1'] = [
      {'start': 0, 'title': 'Intro'},
      {'start': 60, 'title': ''},
      {'start': 120, 'title': 'Outro'},
    ];
  return s;
}

class Rig {
  Rig(this.players, this.boards);
  final FakePlayers players;
  final MemorySoundboardStore boards;
  final picked = <Upload>[];
  FakeTrackPlayer get main => players.made.first;
}

Future<Rig> open(WidgetTester tester, FakeGrimoire s, {Upload? cover}) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rig = Rig(FakePlayers(), MemorySoundboardStore());
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      players: rig.players,
      soundboards: rig.boards,
      pickImage: () async => cover,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Audio'));
  await tester.pumpAndSettle();
  return rig;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> menu(WidgetTester tester, String id, String item) async {
  await tapKey(tester, 'track-menu-$id');
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

/// Waits for a message to go, as someone would before clicking under it.
Future<void> messageGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('tracks list by album order, named the web\'s way; a folder plays', (tester) async {
    final s = library();
    final rig = await open(tester, s);
    expect(find.byKey(const Key('player-bar')), findsNothing);
    await tapKey(tester, 'folder-Inns');
    expect(find.text('01 · Hearth'), findsOneWidget);
    expect(find.text('Bard · Inns · 3:07'), findsOneWidget);
    expect(find.byType(Card), findsNothing, reason: 'a list, as audio opens');
    expect(s.audioLibrary.requests.last, contains('sort=track'));

    await tapKey(tester, 'folder-play-Inns');
    expect(text(tester, 'player-title'), 'Hearth');
    expect(rig.main.calls, ['open a1', 'play']);
    expect(find.byKey(const Key('track-now-a1')), findsOneWidget);

    // A folder with a missing file and an archive plays only what it can.
    await tapKey(tester, 'folder-play-Ambience');
    await tapKey(tester, 'player-queue');
    expect(find.text('Queue (2)'), findsOneWidget);
    await tapKey(tester, 'player-queue');
    await tapKey(tester, 'folder-play-Packs');
    expect(find.text('Nothing in Packs can be played.'), findsOneWidget);
  });

  testWidgets('a big folder plays whole, a page at a time', (tester) async {
    final s = library();
    for (var i = 0; i < 520; i++) {
      s.audioLibrary.add('Big/t${'$i'.padLeft(3, '0')}.mp3', id: 'big$i', extra: tags());
    }
    await open(tester, s);
    await tapKey(tester, 'folder-play-Big');
    await tapKey(tester, 'player-queue');
    expect(find.text('Queue (520)'), findsOneWidget);
    expect(
      [
        for (final r in s.audioLibrary.requests)
          if (r.contains('folder=Big')) Uri.splitQueryString(r.substring(6))['offset'],
      ],
      ['0', '500'],
    );
  });

  testWidgets('the player: next, previous, repeat, chapters and the end', (tester) async {
    final s = library();
    final rig = await open(tester, s);
    await tapKey(tester, 'folder-Inns');
    await tapKey(tester, 'folder-play-Inns');
    final p = rig.main;
    expect(text(tester, 'player-subtitle'), 'Intro', reason: 'the chapter playing');

    // Chapters: listed, named when unnamed, and played from.
    await tapKey(tester, 'player-chapters');
    expect(find.text('Chapters (3)'), findsOneWidget);
    expect(find.text('Chapter 2'), findsOneWidget);
    await tapKey(tester, 'chapter-2');
    expect(p.calls.last, 'seek 2:00');
    p.reach(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(text(tester, 'player-subtitle'), 'Chapter 2');

    await tapKey(tester, 'player-next');
    expect(text(tester, 'player-title'), 'Brawl');
    expect(p.calls.sublist(p.calls.length - 2), ['open a2', 'play']);
    expect(find.byKey(const Key('player-chapters')), findsNothing, reason: 'no chapters here');
    // Later on in a track, Previous goes to its start; near its start, back a track.
    p.reach(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    await tapKey(tester, 'player-prev');
    expect([text(tester, 'player-title'), p.calls.last], ['Brawl', 'seek 0:00']);
    await tapKey(tester, 'player-prev');
    expect(text(tester, 'player-title'), 'Hearth');

    // A track's end moves on; repeat plays it again; the last one stops.
    p.finish();
    await tester.pumpAndSettle();
    expect(text(tester, 'player-title'), 'Brawl');
    await tapKey(tester, 'player-repeat');
    p.finish();
    await tester.pumpAndSettle();
    expect(
      [text(tester, 'player-title'), ...p.calls.sublist(p.calls.length - 2)],
      ['Brawl', 'seek 0:00', 'play'],
    );
    await tapKey(tester, 'player-repeat');
    await tapKey(tester, 'player-next');
    p.finish();
    await tester.pumpAndSettle();
    expect(text(tester, 'player-title'), 'Closing');
    expect(p.calls.last, 'pause');

    await tapKey(tester, 'player-toggle');
    expect(p.calls.last, 'play');
    await tapKey(tester, 'player-toggle');
    expect(p.calls.last, 'pause');
    await tapKey(tester, 'player-close');
    expect(find.byKey(const Key('player-bar')), findsNothing);
  });

  testWidgets('the queue: play next, add, jump, move, remove, save', (tester) async {
    final s = library();
    final rig = await open(tester, s);
    await tapKey(tester, 'folder-Inns');
    await tapKey(tester, 'folder-Ambience');
    // With nothing queued, Play next plays at once.
    await menu(tester, 'a2', 'Play next');
    expect(text(tester, 'player-title'), 'Brawl');
    expect(rig.main.calls, ['open a2', 'play']);
    await tapKey(tester, 'player-close');
    await tapKey(tester, 'track-play-a1');
    await menu(tester, 'rain', 'Add to queue');
    await menu(tester, 'thunder', 'Play next');
    await tapKey(tester, 'player-queue');
    List<String> rows() => [
      for (var i = 0; i < 9; i++)
        if (find.byKey(Key('queue-row-$i')).evaluate().isNotEmpty)
          (tester.widget<ListTile>(find.byKey(Key('queue-row-$i'))).title! as Text).data!,
    ];
    expect(rows(), ['Hearth', 'thunder', 'rain']);

    // Alt and an arrow move a track; the current one stays current.
    await tester.tap(find.byKey(const Key('queue-row-1')));
    await tester.pumpAndSettle();
    expect(text(tester, 'player-title'), 'thunder');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(rows(), ['Hearth', 'rain', 'thunder']);
    expect(tester.widget<ListTile>(find.byKey(const Key('queue-row-2'))).selected, isTrue);

    // Taking out the current track plays what comes after it.
    await tapKey(tester, 'queue-remove-2');
    expect(rows(), ['Hearth', 'rain']);
    expect(text(tester, 'player-title'), 'rain');
    expect(rig.main.calls.sublist(rig.main.calls.length - 2), ['open rain', 'play']);

    await tapKey(tester, 'queue-save');
    await tester.enterText(find.byKey(const Key('save-set-name')), 'Evening');
    await tapKey(tester, 'save-set-confirm');
    expect(find.text('Saved "Evening".'), findsOneWidget);
    await messageGone(tester);
    final set = s.audioSets.values.single;
    expect([set['kind'], set['name']], ['playlist', 'Evening']);
    expect([for (final e in set['entries']! as List) (e as Map)['audio_id']], ['a1', 'rain']);
    // Saving again under the name warns it replaces.
    await tapKey(tester, 'queue-save');
    await tester.enterText(find.byKey(const Key('save-set-name')), 'evening');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-set-clash')), findsOneWidget);
  });

  testWidgets('a track\'s page: play, queue, soundboard, cover and tags', (tester) async {
    final s = library();
    final rig = await open(
      tester,
      s,
      cover: const Upload([1], filename: 'c.png', contentType: 'image/png'),
    );
    await tapKey(tester, 'folder-Inns');
    await tapKey(tester, 'gallery-item-a1');
    expect(text(tester, 'audio-title'), 'Hearth');
    expect(find.text('Bard · Inns'), findsOneWidget);
    expect(find.text('3:07'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);

    await tapKey(tester, 'track-play');
    expect(text(tester, 'player-title'), 'Hearth');
    await tapKey(tester, 'track-play');
    expect(rig.main.calls.last, 'pause');
    await tapKey(tester, 'audio-next');
    await tapKey(tester, 'track-play-next');
    await tapKey(tester, 'player-queue');
    expect(find.text('Queue (2)'), findsOneWidget);
    await tapKey(tester, 'track-board');
    expect(find.text('On the soundboard'), findsOneWidget);
    expect(find.byKey(const Key('pad-a2')), findsOneWidget);

    await tapKey(tester, 'track-cover');
    expect(s.audioLibrary.maps['a2']!['has_cover'], isTrue);
    expect(find.text('Change cover'), findsOneWidget);
    await tapKey(tester, 'track-cover-remove');
    expect(s.audioLibrary.maps['a2']!['has_cover'], isFalse);

    await tapKey(tester, 'track-tags-edit');
    await tester.enterText(find.byKey(const Key('track-tags-input')), 'Rowdy');
    await tapKey(tester, 'track-tags-save');
    expect(s.audioLibrary.maps['a2']!['tags'], ['Rowdy']);
  });

  testWidgets('the soundboard: pads play over each other, loop, stop, arrange and save', (
    tester,
  ) async {
    final s = library();
    final rig = await open(tester, s);
    await tapKey(tester, 'folder-Ambience');
    await menu(tester, 'rain', 'Add to soundboard');
    expect(find.byKey(const Key('soundboard')), findsOneWidget, reason: 'it opens');
    await menu(tester, 'thunder', 'Add to soundboard');

    await tapKey(tester, 'pad-rain');
    final rain = rig.players.playing('rain')!;
    expect(rain.calls, ['open rain', 'loop off', 'play']);
    // Tapped again, a one-shot starts over.
    await tapKey(tester, 'pad-rain');
    expect(rain.calls.sublist(3), ['seek 0:00', 'loop off', 'play']);
    rain.finish();
    await tester.pumpAndSettle();

    // A looping pad plays until tapped again, on its own player.
    await tapKey(tester, 'pad-loop-thunder');
    await tapKey(tester, 'pad-thunder');
    final thunder = rig.players.playing('thunder')!;
    expect(thunder, isNot(same(rain)));
    expect(thunder.calls, ['open thunder', 'loop on', 'play']);
    await tapKey(tester, 'pad-thunder');
    expect(thunder.calls.last, 'pause');
    await tapKey(tester, 'pad-thunder');
    await tapKey(tester, 'board-stop');
    expect(thunder.calls.last, 'pause');

    // It is kept, by library and user, with the loops.
    final kept = rig.boards.boards.values.single;
    expect([for (final p in kept.pads) '${p.id}:${p.loop}'], ['rain:false', 'thunder:true']);

    await tapKey(tester, 'board-configure');
    await tapKey(tester, 'board-cols');
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    expect(rig.boards.boards.values.single.layout.cols, 2);
    await tapKey(tester, 'pad-right-rain');
    expect([for (final p in rig.boards.boards.values.single.pads) p.id], ['thunder', 'rain']);

    await tapKey(tester, 'board-save');
    await tester.enterText(find.byKey(const Key('save-set-name')), 'Storm');
    await tapKey(tester, 'save-set-confirm');
    await messageGone(tester);
    final set = s.audioSets.values.single;
    expect(set['kind'], 'soundboard');
    expect(set['layout'], {'cols': 2, 'rows': 4});
    expect(set['entries'], [
      {'audio_id': 'thunder', 'loop': true},
      {'audio_id': 'rain', 'loop': false},
    ]);

    await tapKey(tester, 'pad-remove-rain');
    expect(find.byKey(const Key('pad-rain')), findsNothing);
    expect(rain.disposed, isTrue);
    await tapKey(tester, 'board-clear');
    expect(find.byKey(const Key('board-empty')), findsOneWidget);
    // Dragged by its title, it stays inside the window.
    final before = tester.getTopLeft(find.byKey(const Key('soundboard')));
    await tester.drag(find.byKey(const Key('board-drag')), const Offset(200, -150));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('soundboard'))),
      before + const Offset(200, -150),
    );
    await tester.drag(find.byKey(const Key('board-drag')), const Offset(-5000, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('soundboard'))).dx, greaterThanOrEqualTo(249));
    await tapKey(tester, 'board-close');
    expect(find.byKey(const Key('soundboard')), findsNothing);
  });

  testWidgets('the board is kept between runs, behind a button to open it', (tester) async {
    final s = library();
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final boards = MemorySoundboardStore()
      ..boards['grimoire_soundboard:a:u1'] = (
        pads: const [Pad(id: 'rain', title: 'rain', loop: true)],
        layout: const BoardLayout(cols: 2, rows: 3),
      );
    final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
    await tester.pumpWidget(
      testApp(store: store, servers: {'grimoire.example': s}, soundboards: boards),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('soundboard')), findsNothing);
    await tapKey(tester, 'soundboard-launcher');
    expect(find.byKey(const Key('pad-rain')), findsOneWidget);
    await tapKey(tester, 'board-configure');
    expect(tester.widget<DropdownButton<int>>(find.byKey(const Key('board-cols'))).value, 2);
  });

  testWidgets('saved sets load, add to the queue, rename and delete', (tester) async {
    final s = library();
    s.audioSets['p1'] = {
      'id': 'p1',
      'kind': 'playlist',
      'name': 'Tavern',
      'entries': [
        {'audio_id': 'a2', 'loop': false},
        {'audio_id': 'deleted', 'loop': false},
      ],
      'layout': null,
    };
    s.audioSets['b1'] = {
      'id': 'b1',
      'kind': 'soundboard',
      'name': 'Storm',
      'entries': [
        {'audio_id': 'thunder', 'loop': true},
      ],
      'layout': {'cols': 3, 'rows': 2},
    };
    final rig = await open(tester, s);
    await tapKey(tester, 'folder-Inns');
    await tapKey(tester, 'track-play-a1');

    await tapKey(tester, 'audio-sets');
    expect(find.text('2 tracks'), findsOneWidget);
    expect(find.text('1 pad'), findsOneWidget);
    await tapKey(tester, 'set-load-p1');
    // The queue isn't empty: it asks first.
    await tapKey(tester, 'confirm');
    expect(text(tester, 'player-title'), 'Brawl');
    expect(find.text('1 track is no longer in your library and was skipped.'), findsOneWidget);
    await messageGone(tester);

    await tapKey(tester, 'audio-sets');
    await tapKey(tester, 'set-append-p1');
    await tapKey(tester, 'player-queue');
    expect(find.text('Queue (2)'), findsOneWidget);
    expect(rig.main.calls.last, isNot('open a2'), reason: 'adding does not interrupt');

    await tapKey(tester, 'audio-sets');
    await tapKey(tester, 'set-load-b1');
    expect(find.byKey(const Key('pad-thunder')), findsOneWidget);
    final loop = find.descendant(
      of: find.byKey(const Key('pad-loop-thunder')),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(loop).isSelected, isTrue);

    await tapKey(tester, 'audio-sets');
    await tapKey(tester, 'set-rename-b1');
    await tester.enterText(find.byKey(const Key('rename-set-name')), 'Gale');
    await tapKey(tester, 'rename-set-confirm');
    expect(s.audioSets['b1']!['name'], 'Gale');
    await tapKey(tester, 'set-delete-p1');
    expect(s.audioSets.containsKey('p1'), isFalse);
    expect(find.text('Tavern'), findsNothing);
  });

  testWidgets('a track that won\'t play says so; a missing one has no play button', (tester) async {
    final s = library();
    final rig = await open(tester, s);
    rig.players.refuse['a1'] = 'File missing';
    await tapKey(tester, 'folder-Inns');
    await tapKey(tester, 'track-play-a1');
    expect(text(tester, 'player-subtitle'), 'File missing');
    await tapKey(tester, 'folder-Ambience');
    expect(find.byKey(const Key('track-play-gone')), findsNothing);
    await tapKey(tester, 'gallery-item-gone');
    expect(find.text("This track's file is missing from the library."), findsOneWidget);
    expect(find.byKey(const Key('track-play')), findsNothing);
  });

  testWidgets('a campaign\'s audio opens on its page; a server can hide audio', (tester) async {
    final s = library();
    s.resources['c1'] = [
      {
        'id': 'r1',
        'resource_type': 'audio',
        'resource_id': 'a1',
        'name': 'Hearth',
        'visibility': 'public',
        'sort_order': 0,
      },
    ];
    await open(tester, s);
    await tester.tap(find.text('Campaigns'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hearth'));
    await tester.pumpAndSettle();
    expect(text(tester, 'audio-title'), 'Hearth');
    await tapKey(tester, 'track-play');
    // Playing carries on away from the page.
    await tapKey(tester, 'audio-back');
    expect(text(tester, 'player-title'), 'Hearth');
  });

  testWidgets('hidden by the server, there is no Audio', (tester) async {
    final s = library()..uiSettings['hide_audio'] = true;
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'grimoire.example': s}));
    await tester.pumpAndSettle();
    expect(find.text('Audio'), findsNothing);
  });
}

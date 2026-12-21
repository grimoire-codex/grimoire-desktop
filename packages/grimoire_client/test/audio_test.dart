import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

QueueTrack t(String id) => QueueTrack(id: id, title: id);

List<String> ids(PlayQueue q) => [for (final t in q.tracks) t.id];

void main() {
  group('names', () {
    test('a track is named by number and title, else its file', () {
      expect(trackLabel(filename: 'x.mp3', title: 'Tavern', trackNumber: 3), '03 · Tavern');
      expect(trackLabel(filename: 'x.mp3', title: 'Tavern'), 'Tavern');
      expect(trackLabel(filename: 'x.mp3', title: 'Tavern', trackNumber: 0), 'Tavern');
      expect(trackLabel(filename: 'rain loop.ogg'), 'rain loop');
      expect(trackLabel(filename: 'pack.zip', title: 'T', isArchive: true), 'pack.zip');
    });

    test('details: artist and album, else size; then its length', () {
      expect(trackDetails(artist: 'Bard', album: 'Inns', duration: 187), 'Bard · Inns · 3:07');
      expect(trackDetails(fileSize: 2048, duration: 3729), '2.0 KB · 1:02:09');
      expect(trackDetails(album: 'Inns'), 'Inns');
      expect(formatDuration(null), '0:00');
      expect(formatDuration(59.6), '1:00');
    });

    test('chapters: the one playing, and a name for each', () {
      const chapters = [
        AudioChapterOut(start: 0, title: 'Intro'),
        AudioChapterOut(start: 60, title: ''),
        AudioChapterOut(start: 120, title: 'End'),
      ];
      expect(chapterAt(chapters, 0), 0);
      expect(chapterAt(chapters, 61), 1);
      expect(chapterAt(chapters, 500), 2);
      expect(chapterAt(const [], 5), -1);
      expect(chapterName(chapters[1], 1), 'Chapter 2');
      expect(chapterName(chapters[0], 0), 'Intro');
    });
  });

  group('the queue', () {
    test('starting, adding next and at the end', () {
      final q = PlayQueue.start([t('a'), t('b'), t('c')], 9);
      expect(q.index, 2, reason: 'clamped');
      expect(PlayQueue.start(const []).isEmpty, isTrue);
      final at1 = PlayQueue.start([t('a'), t('b'), t('c')], 1);
      expect(ids(at1.insertNext(t('x'))), ['a', 'b', 'x', 'c']);
      expect(ids(at1.append(t('x'))), ['a', 'b', 'c', 'x']);
      expect(at1.append(t('x')).index, 1);
      // On an empty queue, either starts it.
      expect(const PlayQueue().insertNext(t('x')).current?.id, 'x');
      expect(const PlayQueue().append(t('x')).index, 0);
      expect(ids(at1.appendAll([t('y'), t('z')])), ['a', 'b', 'c', 'y', 'z']);
      expect(const PlayQueue().appendAll([t('y')]).current?.id, 'y');
      expect(at1.jumpTo(2).current?.id, 'c');
      expect(at1.jumpTo(7).index, 1);
      expect(at1.hasNext && at1.hasPrevious, isTrue);
    });

    test('removing: before, the current one (which moves on), after, the last', () {
      final q = PlayQueue.start([t('a'), t('b'), t('c')], 1);
      final before = q.removeAt(0);
      expect(
        [ids(before.queue), before.queue.index, before.restarts],
        [
          ['b', 'c'],
          0,
          false,
        ],
      );
      final current = q.removeAt(1);
      expect([current.queue.current?.id, current.restarts], ['c', true]);
      final lastPlaying = PlayQueue.start([t('a'), t('b')], 1).removeAt(1);
      expect([lastPlaying.queue.current?.id, lastPlaying.restarts], ['a', true]);
      final after = q.removeAt(2);
      expect([after.queue.index, after.restarts], [1, false]);
      expect(PlayQueue.start([t('a')]).removeAt(0).queue.isEmpty, isTrue);
      expect(q.removeAt(5).queue, same(q));
    });

    test('moving keeps the current track playing', () {
      final q = PlayQueue.start([t('a'), t('b'), t('c'), t('d')], 1);
      expect(
        [ids(q.move(1, 3)), q.move(1, 3).index],
        [
          ['a', 'c', 'd', 'b'],
          3,
        ],
      );
      expect(q.move(0, 2).current?.id, 'b');
      expect(q.move(3, 0).current?.id, 'b');
      expect(q.move(2, 3).current?.id, 'b');
      expect(q.move(0, 9), same(q));
    });

    test('names arrive later', () {
      final q = PlayQueue.start([const QueueTrack(id: 'a')]);
      expect(
        q.named({'a': const QueueTrack(id: 'a', title: 'Tavern', artist: 'Bard')}).current?.title,
        'Tavern',
      );
    });
  });

  group('the soundboard', () {
    test('pads are added once, moved, and kept with their loops', () {
      final first = addPads(const [], [t('a'), t('b'), t('a')]);
      expect([for (final p in first.pads) p.id], ['a', 'b']);
      expect(first.added, 2);
      final again = addPads(first.pads, [t('b'), t('c')]);
      expect(again.added, 1);
      expect([for (final p in movePad(again.pads, 0, 2)) p.id], ['b', 'c', 'a']);
      expect([for (final p in movePad(again.pads, 2, 0)) p.id], ['c', 'a', 'b']);
      expect(movePad(again.pads, 1, 9), same(again.pads));
      const p = Pad(id: 'a', title: 'Rain', loop: true);
      expect(Pad.fromJson(p.toJson()), p);
      expect(p.copyWith(loop: false).loop, isFalse);
    });

    test('the grid stays within 1-8 columns and 1-15 rows', () {
      expect(BoardLayout.clamped(null, null), const BoardLayout());
      expect(BoardLayout.clamped(20, 0), const BoardLayout(cols: 8, rows: 1));
      expect(BoardLayout.fromJson({'cols': 3.4, 'rows': 99}), const BoardLayout(cols: 3, rows: 15));
      expect(BoardLayout.fromJson(const BoardLayout(cols: 5, rows: 2).toJson()).cols, 5);
    });

    test('a saved set loads as pads or tracks, and says what went missing', () {
      final set = AudioSetOut.fromJson({
        'id': 's',
        'kind': 'soundboard',
        'name': 'Tavern',
        'missing': 2,
        'entries': [
          {'audio_id': 'a', 'loop': true, 'title': 'Rain', 'artist': 'Bard', 'has_artwork': true},
        ],
      });
      expect(padsOfSet(set).single, const Pad(id: 'a', title: 'Rain', loop: true));
      expect(tracksOfSet(set).single.artist, 'Bard');
      expect(missingNotice(set), '2 tracks are no longer in your library and were skipped.');
      expect(
        missingNotice(AudioSetOut.fromJson({'id': 's', 'kind': 'x', 'name': 'n', 'missing': 1})),
        'None of the tracks are in your library any more.',
      );
    });
  });

  group('client', () {
    test('lists, a track, chapters, covers and saved sets', () async {
      final sent = <http.Request>[];
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient((r) async {
          sent.add(r);
          final p = r.url.path;
          if (p == '/api/audio') return _json({'total': 0, 'audio': []});
          if (p == '/api/audio/groups') return _json({'total': 0, 'groups': []});
          if (p == '/api/audio-folders') return _json({'folders': []});
          if (p.endsWith('/chapters')) {
            return _json({
              'chapters': [
                {'start': 0, 'title': 'One'},
              ],
            });
          }
          if (p == '/api/audio-sets' && r.method == 'GET') {
            return _json({
              'sets': [
                {'id': 's1', 'kind': 'playlist', 'name': 'Inn', 'count': 2},
              ],
            });
          }
          if (p.startsWith('/api/audio-sets')) {
            return _json({'id': 's1', 'kind': 'playlist', 'name': 'Inn', 'missing': 0});
          }
          if (r.method != 'GET') return _json({'status': 'ok'});
          return _json({
            'id': 'a1',
            'filename': 'inn.mp3',
            'relative_path': 'audio/Inns/inn.mp3',
            'folder_path': 'Inns',
            'folder_tags': [],
            'tags': [],
            'duration': 187.0,
            'title': 'Inn',
            'artist': 'Bard',
            'album': '',
            'has_artwork': false,
            'is_missing': false,
            'is_archive': false,
          });
        }),
      );
      await client.audio(const MediaFilter(sort: 'track'), folder: 'Inns', limit: 500);
      await client.audioGroups(const MediaFilter());
      await client.audioFolders();
      await client.setAudioFolderTags('Inns', ['Calm']);
      final a = await client.track('a1');
      expect(QueueTrack.ofDetail(a).title, 'Inn');
      await client.updateTrack('a1', const AudioUpdate(tags: ['Calm']));
      expect((await client.trackChapters('a1')).single.title, 'One');
      await client.uploadTrackCover(
        'a1',
        const Upload([1], filename: 'c.png', contentType: 'image/png'),
      );
      await client.removeTrackCover('a1');
      expect((await client.audioSets(kind: 'playlist')).single.count, 2);
      await client.audioSet('s1');
      await client.saveAudioSet(
        const AudioSetCreate(
          kind: 'soundboard',
          name: 'Inn',
          entries: [SetEntryIn(audioId: 'a1', loop: true)],
          layout: LayoutIn(cols: 3, rows: 2),
        ),
      );
      await client.updateAudioSet('s1', const AudioSetUpdate(name: 'Tavern'));
      await client.deleteAudioSet('s1');
      expect(
        [
          for (final r in sent)
            '${r.method} ${r.url.path}${r.url.hasQuery ? '?${Uri.decodeQueryComponent(r.url.query)}' : ''}',
        ],
        [
          'GET /api/audio?sort=track&order=asc&folder=Inns&limit=500&offset=0',
          'GET /api/audio/groups',
          'GET /api/audio-folders',
          'PATCH /api/audio-folders',
          'GET /api/audio/a1',
          'PATCH /api/audio/a1',
          'GET /api/audio/a1/chapters',
          'POST /api/audio/a1/cover',
          'DELETE /api/audio/a1/cover',
          'GET /api/audio-sets?kind=playlist',
          'GET /api/audio-sets/s1',
          'POST /api/audio-sets',
          'PATCH /api/audio-sets/s1',
          'DELETE /api/audio-sets/s1',
        ],
      );
      expect(jsonDecode(sent[11].body), {
        'kind': 'soundboard',
        'name': 'Inn',
        'entries': [
          {'audio_id': 'a1', 'loop': true},
        ],
        'layout': {'cols': 3, 'rows': 2},
      });
      expect(jsonDecode(sent[12].body), {'name': 'Tavern'});
    });

    test('a track streams whole, or a range of its bytes', () async {
      final ranges = <String?>[];
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://g.example'),
        credentials: const Credentials(accessToken: 'a'),
        httpClient: MockClient.streaming((r, _) async {
          final range = r.headers['Range'];
          ranges.add(range);
          if (range == null) {
            return http.StreamedResponse(
              Stream.value([1, 2, 3, 4]),
              200,
              contentLength: 4,
              headers: {'content-type': 'audio/ogg'},
            );
          }
          return http.StreamedResponse(
            Stream.value([2, 3]),
            206,
            contentLength: 2,
            headers: {'content-type': 'audio/ogg', 'content-range': 'bytes 1-2/4'},
          );
        }),
      );
      final whole = await client.streamTrack('a1');
      expect(
        [whole.length, whole.total, whole.offset, whole.contentType],
        [4, 4, null, 'audio/ogg'],
      );
      expect(await whole.bytes.expand((b) => b).toList(), [1, 2, 3, 4]);
      final part = await client.streamTrack('a1', start: 1, end: 3);
      expect([part.length, part.total, part.offset], [2, 4, 1]);
      await part.bytes.drain<void>();
      await (await client.streamTrack('a1', start: 1)).bytes.drain<void>();
      // The end is exclusive here and inclusive in HTTP.
      expect(ranges, [null, 'bytes=1-2', 'bytes=1-']);
    });
  });
}

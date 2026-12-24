import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/app/router.dart';
import 'package:grimoire_app/library/library_repository.dart';
import 'package:grimoire_app/library/remote_library.dart';
import 'package:grimoire_app/library/library_prefs.dart';
import 'package:grimoire_app/offline/disk_cache.dart';
import 'package:grimoire_app/offline/offline_items.dart';
import 'package:grimoire_app/offline/offline_library.dart';
import 'package:grimoire_app/offline/reachability.dart';
import 'package:grimoire_app/reader/local_page_image.dart';
import 'package:grimoire_app/reader/pdf_reader.dart';
import 'package:grimoire_app/sources/client_providers.dart';
import 'package:grimoire_app/widgets/grimoire_image.dart';
import 'package:grimoire_app/sources/sources_controller.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_player.dart';
import 'support/fakes.dart';
import 'support/fonts.dart';

/// PDFs of three pages, drawn without PDFium.
class FakePdfs implements PdfReader {
  final drawn = <(String, int)>[];

  @override
  Future<int> pageCount(String path) async => 3;

  @override
  Future<PdfFacts> read(String path, {required int thumbnailWidth}) => throw UnimplementedError();

  @override
  Future<ui.Image> renderPage(String path, int page, {required int pixelWidth}) async {
    drawn.add((path, page));
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    return recorder.endRecording().toImageSync(8, 10);
  }
}

/// Preferences on a slow disk, as they come at start.
class SlowPrefs extends MemoryLibraryPrefsStore {
  @override
  Future<Map<String, Object?>> read(String key) =>
      Future.delayed(const Duration(milliseconds: 200), () => super.read(key));
}

void main() {
  setUpAll(loadFonts);
  late Directory data;
  setUp(() => data = Directory.systemTemp.createTempSync('offline-test'));
  tearDown(() => data.deleteSync(recursive: true));

  group('keeping items', () {
    // What the server says and serves.
    var token = 'v1';
    var file = 'pdf bytes';
    Completer<void>? hold;
    http.Response? refuse;
    // A file's bytes as they arrive, and what happens as its answer is given.
    Stream<List<int>>? arriving;
    void Function()? onFile;
    final asked = <String>[];

    setUp(() {
      (token, file, hold, refuse) = ('v1', 'pdf bytes', null, null);
      (arriving, onFile) = (null, null);
      asked.clear();
    });

    ProviderContainer container() {
      final client = GrimoireClient(
        baseUrl: Uri.parse('https://home.example'),
        httpClient: MockClient.streaming((r, _) async {
          final path = r.url.path;
          asked.add(path);
          http.StreamedResponse answer(List<int> bytes, String type) => http.StreamedResponse(
            Stream.value(bytes),
            200,
            contentLength: bytes.length,
            headers: {'content-type': type},
          );
          if (path.endsWith('/toc')) {
            return answer(
              utf8.encode(
                jsonEncode({
                  'toc': [
                    {'title': 'Intro', 'page': 1, 'level': 1, 'children': <Object?>[]},
                  ],
                }),
              ),
              'application/json',
            );
          }
          if (path.endsWith('/thumbnail')) return answer([1, 2, 3], 'image/webp');
          if (RegExp(r'^/api/books/[^/]+$').hasMatch(path)) {
            return answer(
              utf8.encode(
                jsonEncode({
                  'id': path.split('/').last,
                  'title': 'Core Rules',
                  'filename': 'core.PDF',
                  'page_count': 3,
                  'content_token': token,
                }),
              ),
              'application/json',
            );
          }
          if (refuse case final r?) {
            return http.StreamedResponse(Stream.value(r.bodyBytes), r.statusCode);
          }
          await hold?.future;
          onFile?.call();
          if (arriving case final bytes?) {
            return http.StreamedResponse(bytes, 200, contentLength: file.length);
          }
          return answer(utf8.encode(file), 'application/pdf');
        }),
      );
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          appDataDirProvider.overrideWithValue(data.path),
          clientForSourceProvider.overrideWith((ref, id) => client),
        ],
      );
      addTearDown(c.dispose);
      c.listen(offlineItemsProvider, (_, _) {});
      return c;
    }

    Future<OfflineItem?> until(ProviderContainer c, String key, bool Function(OfflineItem?) done) =>
        Future(() async {
          for (var i = 0; i < 500 && !done(c.read(offlineItemsProvider)[key]); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          return c.read(offlineItemsProvider)[key];
        });

    void keep(ProviderContainer c, [String id = 'b1', String source = 'a']) => c
        .read(offlineItemsProvider.notifier)
        .keep(sourceId: source, type: 'book', id: id, title: 'Core');

    test('a book is kept with its cover and outline, and found on the next run', () async {
      final c = container();
      keep(c);
      final item = await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      expect(item!.title, 'Core Rules');
      expect(item.isPdf, isTrue);
      expect(item.toc.single.title, 'Intro');
      final items = c.read(offlineItemsProvider.notifier);
      expect(items.file(item).readAsStringSync(), 'pdf bytes');
      expect(items.cover(item).readAsBytesSync(), [1, 2, 3]);
      expect(items.file(item).parent.listSync(), hasLength(2), reason: 'no half files left');

      final next = container();
      final again = next.read(offlineItemsProvider)['a/book/b1']!;
      expect(again.isReady, isTrue);
      expect(again.book.pageCount, 3);
      expect(again.size, 'pdf bytes'.length);

      // A file that has gone is not offered.
      items.file(item).deleteSync();
      expect(container().read(offlineItemsProvider), isEmpty);
    });

    test('downloading again replaces the older version', () async {
      final c = container();
      keep(c);
      final first = await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      final items = c.read(offlineItemsProvider.notifier);
      final old = items.file(first!);
      (token, file) = ('v2', 'second edition');
      keep(c);
      final item = await until(c, 'a/book/b1', (i) => i!.isReady && i.size != first.size);
      expect(items.file(item!).readAsStringSync(), 'second edition');
      await until(c, 'a/book/b1', (_) => !old.existsSync());
      expect(old.existsSync(), isFalse);
    });

    test('a refused download says why; an older copy stays good', () async {
      final c = container();
      refuse = http.Response('{"detail":"Not allowed to download"}', 400);
      keep(c);
      final failed = await until(c, 'a/book/b1', (i) => i?.status == OfflineStatus.failed);
      expect(failed!.error, 'Not allowed to download');
      expect(container().read(offlineItemsProvider), isEmpty);

      refuse = null;
      keep(c);
      await until(c, 'a/book/b1', (i) => i!.isReady);
      refuse = http.Response('', 500);
      keep(c);
      final kept = await until(c, 'a/book/b1', (i) => i!.isReady && i.error != null);
      expect(c.read(offlineItemsProvider.notifier).file(kept!).existsSync(), isTrue);
    });

    test('two at a time; removing one stops it and starts the next', () async {
      final c = container();
      hold = Completer();
      for (final id in ['b1', 'b2', 'b3']) {
        keep(c, id);
      }
      await until(c, 'a/book/b2', (i) => asked.contains('/api/books/b2/file'));
      expect(c.read(offlineItemsProvider)['a/book/b3']!.status, OfflineStatus.waiting);
      await c.read(offlineItemsProvider.notifier).remove('a/book/b1');
      expect(c.read(offlineItemsProvider).keys, isNot(contains('a/book/b1')));
      hold!.complete();
      final third = await until(c, 'a/book/b3', (i) => i?.isReady ?? false);
      expect(third!.isReady, isTrue);
      expect(c.read(offlineItemsProvider).keys, unorderedEquals(['a/book/b2', 'a/book/b3']));
      expect(Directory(offlineItemDir(data.path, 'a', 'book', 'b1')).existsSync(), isFalse);
    });

    test('stopped and asked for again, it is still this one that arrives', () async {
      final c = container();
      hold = Completer();
      keep(c);
      await until(c, 'a/book/b1', (_) => asked.contains('/api/books/b1/file'));
      final gone = c.read(offlineItemsProvider.notifier).remove('a/book/b1');
      keep(c);
      await gone;
      await until(c, 'a/book/b1', (_) => asked.where((p) => p.endsWith('/file')).length == 2);
      hold!.complete();
      final item = await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      expect(item!.isReady, isTrue);
      final file = c.read(offlineItemsProvider.notifier).file(item);
      expect(file.readAsStringSync(), 'pdf bytes');
      await until(c, 'a/book/b1', (_) => file.parent.listSync().length == 2);
      expect(file.parent.listSync(), hasLength(2));
    });

    test('a file arrives in pieces, whole and in order', () async {
      final c = container();
      final pieces = [for (var i = 0; i < 200; i++) '$i,' * 50];
      file = pieces.join();
      arriving = Stream.fromIterable(pieces.map(utf8.encode));
      keep(c);
      final item = await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      expect(c.read(offlineItemsProvider.notifier).file(item!).readAsStringSync(), file);
    });

    test('removed with part of the file here, it stops and makes room', () async {
      final c = container();
      final items = c.read(offlineItemsProvider.notifier);
      for (final id in ['x1', 'x2']) {
        var stopped = false;
        final body = StreamController<List<int>>(onCancel: () => stopped = true);
        arriving = body.stream;
        final folder = Directory(offlineItemDir(data.path, 'a', 'book', id));
        keep(c, id);
        body.add(utf8.encode('pdf'));
        bool begun() =>
            folder.existsSync() &&
            folder.listSync().whereType<File>().any(
              (f) => f.path.contains('incoming-') && f.lengthSync() == 3,
            );
        await until(c, 'a/book/$id', (_) => begun());
        expect(begun(), isTrue);
        await items.remove('a/book/$id');
        await until(c, 'a/book/$id', (_) => stopped && !folder.existsSync());
        expect(stopped, isTrue);
        expect(folder.existsSync(), isFalse);
        expect(c.read(offlineItemsProvider), isEmpty);
      }
      arriving = null;
      keep(c);
      expect((await until(c, 'a/book/b1', (i) => i?.isReady ?? false))!.isReady, isTrue);
    });

    test('removed just as its file is opened, it leaves its place to others', () async {
      final c = container();
      final items = c.read(offlineItemsProvider.notifier);
      for (final id in ['x1', 'x2', 'x3', 'x4']) {
        final removed = Completer<void>();
        onFile = () =>
            Timer(Duration.zero, () => items.remove('a/book/$id').then((_) => removed.complete()));
        keep(c, id);
        await removed.future;
      }
      onFile = null;
      keep(c);
      expect((await until(c, 'a/book/b1', (i) => i?.isReady ?? false))!.isReady, isTrue);
      expect(c.read(offlineItemsProvider).keys, ['a/book/b1']);
    });

    test('a file that stalls or stops short is not kept', () async {
      final usual = OfflineItems.quiet;
      addTearDown(() => OfflineItems.quiet = usual);
      OfflineItems.quiet = const Duration(milliseconds: 100);
      final c = container();
      var stopped = false;
      final body = StreamController<List<int>>(onCancel: () => stopped = true)
        ..add(utf8.encode('pdf'));
      arriving = body.stream;
      keep(c);
      final stalled = await until(c, 'a/book/b1', (i) => i?.status == OfflineStatus.failed);
      expect(stalled!.error, 'The download stopped arriving.');
      expect(stopped, isTrue);

      arriving = Stream.value(utf8.encode('pdf'));
      keep(c, 'b2');
      final short = await until(c, 'a/book/b2', (i) => i?.status == OfflineStatus.failed);
      expect(short!.error, 'The download was cut short.');
      for (final id in ['b1', 'b2']) {
        final folder = Directory(offlineItemDir(data.path, 'a', 'book', id));
        bool half() => folder.listSync().any((f) => f.path.contains('incoming-'));
        await until(c, 'a/book/$id', (_) => !half());
        expect(half(), isFalse);
      }
    });

    test('what the last run left behind is cleared, and only that', () async {
      final c = container();
      keep(c);
      final item = await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      final folder = c.read(offlineItemsProvider.notifier).file(item!).parent;
      File('${folder.path}/incoming-1').writeAsStringSync('half');
      final stray = Directory('${folder.parent.path}/book-old')..createSync();
      File('${stray.path}/file-v1.pdf').writeAsStringSync('removed while open');
      expect(container().read(offlineItemsProvider)['a/book/b1']!.isReady, isTrue);
      expect(folder.listSync(), hasLength(2));
      expect(stray.existsSync(), isFalse);

      // A list that can't be read is no reason to delete anything.
      File(offlineManifest(data.path)).writeAsStringSync('{');
      expect(container().read(offlineItemsProvider), isEmpty);
      expect(folder.listSync(), hasLength(2));
    });

    test('libraries keep their own, removed together', () async {
      final c = container();
      keep(c);
      keep(c, 'b1', 'other');
      await until(c, 'other/book/b1', (i) => i?.isReady ?? false);
      await until(c, 'a/book/b1', (i) => i?.isReady ?? false);
      final items = c.read(offlineItemsProvider.notifier);
      await items.removeAll('a');
      expect(items.ready('a', 'book', 'b1'), isNull);
      expect(items.ready('other', 'book', 'b1'), isNotNull);
    });

    test('an id cannot name a place outside its folder', () {
      final dir = offlineItemDir('/data', '../x', 'book', '../../etc');
      expect(dir, '/data/offline/___x/book-______etc');
      expect(offlineFileName('a/../../b.sh%2f', '../v'), 'file-___v');
      expect(offlineFileName('Map.PNG', null), 'file-.png');
    });
  });

  group('the picture cache', () {
    final five = Uint8List(5);

    test('keeps pictures, drops the least used, and forgets a library', () async {
      final cache = DiskCache(Directory('${data.path}/p'), limit: 10);
      var fetched = 0;
      Future<Uint8List> fetch() async {
        fetched++;
        return five;
      }

      await cache.get('a/page/1', fetch);
      // The picture is written after it is handed over.
      for (var i = 0; i < 200 && await cache.read('a/page/1') == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(await cache.get('a/page/1', fetch), hasLength(5));
      expect(fetched, 1);

      await cache.write('b/page/1', five);
      final old = File('${data.path}/p/a/page/1')
        ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));
      await cache.write('b/page/2', five);
      await cache.trim();
      expect(old.existsSync(), isFalse);
      expect(await cache.read('b/page/2'), hasLength(5));

      await cache.forget('b');
      expect(await cache.read('b/page/2'), isNull);
      await cache.write('../../out', five);
      expect(File('${data.parent.path}/out').existsSync(), isFalse);
    });

    test('only pictures with a version are kept', () async {
      final cache = DiskCache(Directory('${data.path}/p'));
      final library = RemoteLibrary(
        'a',
        GrimoireClient(
          baseUrl: Uri.parse('https://home.example'),
          httpClient: MockClient((_) async => http.Response.bytes(FakeGrimoire.png, 200)),
        ),
        cache: cache,
      );
      final cover = library.bookCover('b1', version: 'v7')! as GrimoireImage;
      expect(cover.cacheKey, 'a/book/b1/thumb/v7');
      expect(library.bookCover('b1'), isNot(cover));
    });
  });

  group('a library with copies', () {
    const book = BookDetail(id: 'b1', title: 'Core', pageCount: 3, contentToken: 'v1');
    final item = OfflineItem(
      sourceId: 'a',
      type: 'book',
      id: 'b1',
      title: 'Core',
      filename: 'core.pdf',
      detail: book.toJson(),
      toc: const [TocEntry(title: 'Intro', page: 1, level: 1)],
      status: OfflineStatus.ready,
    );
    var online = true;
    http.Response? answer;
    var reached = true;
    var prefer = false;
    OfflineItem? kept = item;

    LibraryRepository library() => OfflineLibrary(
      RemoteLibrary(
        'a',
        GrimoireClient(
          baseUrl: Uri.parse('https://home.example'),
          httpClient: MockClient((r) async {
            if (!online) throw http.ClientException('No route');
            if (answer case final a?) return a;
            return FakeGrimoire.json(
              r.url.path.endsWith('/toc') ? {'toc': <Object?>[]} : {'id': 'b1', 'title': 'Newer'},
            );
          }),
        ),
      ),
      saved: (_) => kept,
      reached: () => reached,
      preferSaved: () => prefer,
      render: (_, _, _) => throw UnimplementedError(),
    );

    setUp(() {
      (online, reached, prefer, kept) = (true, true, false, item);
      answer = null;
    });

    test('answers from the server, and from the copy without it', () async {
      expect((await library().book('b1')).title, 'Newer');
      expect(await library().toc('b1'), isEmpty);
      online = false;
      expect((await library().book('b1')).title, 'Core');
      expect((await library().toc('b1')).single.title, 'Intro');
      online = true;
      // A proxy with nothing behind it is no server; one that says no is.
      answer = http.Response('<h1>Bad gateway</h1>', 502, headers: {'content-type': 'text/html'});
      expect((await library().book('b1')).title, 'Core');
      answer = FakeGrimoire.json({'detail': 'Not yours'}, 403);
      await expectLater(library().book('b1'), throwsA(isA<GrimoireException>()));
      answer = null;
      online = false;
      kept = null;
      await expectLater(library().book('b1'), throwsA(isA<GrimoireException>()));
    });

    test('draws pages here offline, or when asked to for the same version', () {
      ImageProvider page([BookDetail of = book]) =>
          library().page(of, 1, width: 300, pixelRatio: 2);
      expect(page(), isA<GrimoireImage>());
      prefer = true;
      expect(page(), isA<LocalPageImage>());
      const newer = BookDetail(id: 'b1', pageCount: 3, contentToken: 'v2');
      expect(page(newer), isA<GrimoireImage>());
      reached = false;
      expect(page(newer), isA<LocalPageImage>());
      kept = null;
      expect(page(), isA<GrimoireImage>());
    });
  });

  group('in the app', () {
    /// Books on the server, whose files download, until it is [down].
    late FakeGrimoire server;
    late FakePdfs pdfs;
    late FakePlayers players;

    Future<void> open(WidgetTester tester, {AppHost host = phoneHost}) async {
      host.phone ? usePhone(tester) : useDesktopWindow(tester);
      server = FakeGrimoire(
        systems: [
          {'id': 's1', 'name': 'Mothership', 'book_count': 1, 'game_type': 'ttrpg'},
        ],
        books: [
          {
            'id': 'b1',
            'title': 'Core Rules',
            'filename': 'core.pdf',
            'file_type': 'pdf',
            'has_thumbnail': false,
            'game_system_id': 's1',
          },
        ],
      );
      server.mapLibrary.add('Caves/cave.png', id: 'cave');
      server.mapImages.add('cave');
      server.audioLibrary.add('rain.ogg', id: 'rain');
      pdfs = FakePdfs();
      imageCache.clear(); // Pages an earlier test drew.
      players = FakePlayers();
      await tester.pumpWidget(
        testApp(
          store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
          servers: {'home.example': server},
          host: host,
          appDataDir: data.path,
          pdfReader: pdfs,
          players: players,
        ),
      );
      await tester.pumpAndSettle();
    }

    ProviderContainer scope(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

    Future<void> keep(WidgetTester tester, String type, String id) async {
      final c = scope(tester);
      c.read(offlineItemsProvider.notifier).keep(sourceId: 'a', type: type, id: id, title: id);
      await settleIo(tester, () => c.read(offlineItemsProvider)['a/$type/$id']?.isReady ?? false);
      expect(c.read(offlineItemsProvider)['a/$type/$id']?.error, isNull);
      expect(c.read(offlineItemsProvider)['a/$type/$id']!.isReady, isTrue);
    }

    Future<void> goDown(WidgetTester tester) async {
      server.down = true;
      await scope(tester).read(reachabilityProvider.notifier).check();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a kept book opens with the server gone, and it says so', (tester) async {
      await open(tester);
      await keep(tester, 'book', 'b1');
      await goDown(tester);
      expect(find.byKey(const Key('offline-banner')), findsOneWidget);
      await tester.tap(find.byKey(const Key('offline-downloads')));
      await tester.pumpAndSettle();
      expect(find.text('Core Rules'), findsOneWidget);
      await tester.tap(find.text('Core Rules'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.byKey(const Key('reading-offline')), findsOneWidget);
      expect(pdfs.drawn.map((d) => d.$2), containsAll([1, 2]));

      server.down = false;
      await tester.pump(Reachability.retryEvery);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reading-offline')), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('offline-banner')), findsNothing);
    });

    testWidgets('maps open from their file and tracks play', (tester) async {
      await open(tester);
      await keep(tester, 'map', 'cave');
      await keep(tester, 'audio', 'rain');
      await goDown(tester);
      await tester.tap(find.byKey(const Key('offline-downloads')));
      await tester.pumpAndSettle();
      // Read ahead: under the test's clock a picture from a file never arrives.
      final items = scope(tester).read(offlineItemsProvider);
      final file = scope(tester).read(offlineItemsProvider.notifier).file(items['a/map/cave']!);
      final somewhere = tester.element(find.byType(Navigator).first);
      await tester.runAsync(() => precacheImage(FileImage(file), somewhere));
      await tester.tap(find.byKey(const Key('download-map-cave')));
      await tester.pumpAndSettle();
      expect(find.text('cave.png'), findsOneWidget);
      expect(find.byKey(const Key('zoom-waiting')), findsNothing);
      expect(find.byKey(const Key('zoom-error')), findsNothing);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download-audio-rain')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('player-bar')), findsOneWidget);
    });

    testWidgets('signed out, a kept book still opens; someone else starts afresh', (tester) async {
      await open(tester);
      await keep(tester, 'book', 'b1');
      final c = scope(tester);
      await c.read(sourcesProvider.notifier).updateCredentials('a', Credentials.none);
      c.read(routerProvider).go('/read/b1');
      await tester.pumpAndSettle();
      expect(pdfs.drawn, isNotEmpty);

      c.read(routerProvider).go('/library');
      await tester.pumpAndSettle();
      server.me = {...server.me, 'username': 'rae'};
      await tester.enterText(find.byKey(const Key('username')), 'rae');
      await tester.enterText(find.byKey(const Key('password')), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await settleIo(tester, () => c.read(offlineItemsProvider).isEmpty);
      expect(c.read(offlineItemsProvider), isEmpty);
      expect(find.textContaining("Removed gm's downloads"), findsOneWidget);
      expect(c.read(sourcesProvider).requireValue.active!.username, 'rae');
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets("a guest back in their campaign keeps their copies; another's go", (tester) async {
      await open(tester);
      server
        ..guestAccess = true
        ..campaigns.add(
          FakeGrimoire.campaign(
            'c1',
            players: [
              {
                ...FakeGrimoire.player('g1', guest: true),
                'display_name': 'Robin',
                'guest_code': 'ROBIN12345',
              },
            ],
          ),
        );
      await keep(tester, 'book', 'b1');
      final c = scope(tester);
      Future<void> joinAfter(String campaign, {bool guest = true}) async {
        await c
            .read(sourcesProvider.notifier)
            .updateCredentials(
              'a',
              Credentials.none,
              username: 'Robin',
              guest: guest,
              guestCampaign: guest ? campaign : null,
            );
        c.read(routerProvider).go('/campaigns');
        await tester.pumpAndSettle();
        if (!guest) {
          await tester.tap(find.byKey(const Key('switch-guest')));
          await tester.pumpAndSettle();
        }
        await tester.enterText(find.byKey(const Key('guest-code')), 'ROBIN12345');
        await tester.tap(find.byKey(const Key('guest-join')));
        await tester.pumpAndSettle();
        final source = c.read(sourcesProvider).requireValue.active!;
        expect((source.isSignedIn, source.guest, source.guestCampaign), (true, true, 'c1'));
      }

      await joinAfter('c1');
      expect(c.read(offlineItemsProvider), hasLength(1));
      await joinAfter('c0');
      expect(c.read(offlineItemsProvider), isEmpty);

      // An account of the same name is someone else too.
      await keep(tester, 'book', 'b1');
      await joinAfter('', guest: false);
      expect(c.read(offlineItemsProvider), isEmpty);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('a book opens where it was left, however early it is opened', (tester) async {
      await open(tester);
      await keep(tester, 'book', 'b1');
      final prefs = SlowPrefs()
        ..saved['reading:a:u1'] = {
          'pages': {'b1': 3, 'b2': 40},
          'recent': [
            {'id': 'b2', 'title': 'Other', 'opened_at': 1},
          ],
        };
      // The app starts again, straight into the book.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        testApp(
          store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
          servers: {'home.example': server},
          host: phoneHost,
          appDataDir: data.path,
          pdfReader: pdfs,
          libraryPrefs: prefs,
        ),
      );
      await tester.pump();
      scope(tester).read(routerProvider).go('/read/b1');
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      expect(prefs.saved['reading:a:u1']!['pages'], {'b1': 3, 'b2': 40});
      expect(
        [for (final b in prefs.saved['reading:a:u1']!['recent']! as List) (b as Map)['id']],
        ['b1', 'b2'],
      );
    });

    testWidgets('kept from the reader, and removed on the Downloads page', (tester) async {
      await open(tester, host: testHost);
      await tester.tap(find.text('Mothership'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Core Rules'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Keep offline'));
      await settleIo(
        tester,
        () => scope(tester).read(offlineItemsProvider)['a/book/b1']?.isReady ?? false,
      );
      expect(find.byTooltip('Remove offline copy'), findsOneWidget);
      await tester.tap(find.byTooltip('Back (Esc)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Downloads'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('downloads-size')), findsOneWidget);
      await tester.tap(find.byKey(const Key('read-saved')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download-book-b1')));
      await tester.pumpAndSettle();
      expect(pdfs.drawn, isNotEmpty);
      await tester.tap(find.byTooltip('Back (Esc)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('downloads-clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('downloads-clear-confirm')));
      await settleIo(tester, () => scope(tester).read(offlineItemsProvider).isEmpty);
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing yet'), findsOneWidget);
    });
  });
}

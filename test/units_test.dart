import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/library/library_repository.dart';
import 'package:grimoire_desktop/reader/toc_panel.dart';
import 'package:grimoire_desktop/sources/source.dart';
import 'package:grimoire_desktop/sources/sources_controller.dart';
import 'package:grimoire_desktop/widgets/snippet_text.dart';

import 'support/fakes.dart';

void main() {
  group('snippets', () {
    test('marks become highlighted parts, entities are undone', () {
      expect(parseSnippet('a <mark>b&amp;c</mark> &lt;d&gt;'), [
        (text: 'a ', marked: false),
        (text: 'b&c', marked: true),
        (text: ' <d>', marked: false),
      ]);
    });

    test('escaped markup stays text', () {
      expect(parseSnippet('&lt;mark&gt;x&lt;/mark&gt;'), [(text: '<mark>x</mark>', marked: false)]);
    });

    test('newlines collapse to spaces', () {
      expect(parseSnippet('one\n\ntwo'), [(text: 'one two', marked: false)]);
    });
  });

  test('render widths snap to the shared buckets', () {
    expect(renderWidthFor(640), 800);
    expect(renderWidthFor(1200), 1200);
    expect(renderWidthFor(1201), 1600);
    expect(renderWidthFor(9000), 3000);
  });

  test('the outline flattens depth-first with depths', () {
    const toc = [
      TocEntry(
        title: 'A',
        page: 1,
        children: [TocEntry(title: 'A1', page: 2)],
      ),
      TocEntry(title: 'B', page: 9),
    ];
    expect(flattenToc(toc).map((r) => '${r.entry.title}:${r.depth}'), ['A:0', 'A1:1', 'B:0']);
  });

  group('sources', () {
    test('the non-secret part round-trips; credentials are not in it', () {
      final source = remoteSource('a', 'home.example');
      final json = source.toJson();
      expect(json.containsKey('credentials'), isFalse);
      expect(json.toString(), isNot(contains('token-1')));
      final back = Source.fromJson(json)!;
      expect(back.baseUrl, source.baseUrl);
      expect(back.kind, SourceKind.remote);
      expect(back.username, 'gm');
      expect(back.credentials, Credentials.none);
    });

    test('malformed entries are skipped', () {
      expect(Source.fromJson('nope'), isNull);
      expect(Source.fromJson({'id': 1}), isNull);
    });

    late MemorySourceStore store;
    late ProviderContainer container;

    setUp(() {
      store = MemorySourceStore([remoteSource('a', 'one.example')], 'a');
      container = ProviderContainer(overrides: [sourceStoreProvider.overrideWithValue(store)]);
      addTearDown(container.dispose);
    });

    test('adding opens the new library and saves its credentials', () async {
      await container.read(sourcesProvider.future);
      final controller = container.read(sourcesProvider.notifier);
      await controller.add(remoteSource('b', 'two.example'));
      expect(container.read(sourcesProvider).value!.active!.id, 'b');
      expect(store.activeId, 'b');
      expect(store.credentials['b']?.accessToken, 'token-1');
    });

    test('removing the open library opens the next one', () async {
      await container.read(sourcesProvider.future);
      final controller = container.read(sourcesProvider.notifier);
      await controller.add(remoteSource('b', 'two.example'));
      await controller.remove('b');
      expect(store.activeId, 'a');
      expect(store.credentials.containsKey('b'), isFalse);
    });

    test('rename trims and ignores blanks', () async {
      await container.read(sourcesProvider.future);
      final controller = container.read(sourcesProvider.notifier);
      await controller.rename('a', '  Home  ');
      await controller.rename('a', '   ');
      expect(store.sources.single.name, 'Home');
    });

    test('credential updates reach the store; a sign-out clears them', () async {
      await container.read(sourcesProvider.future);
      final controller = container.read(sourcesProvider.notifier);
      await controller.updateCredentials('a', const Credentials(accessToken: 'new'));
      expect(store.credentials['a']?.accessToken, 'new');
      await controller.updateCredentials('a', Credentials.none);
      expect(container.read(sourcesProvider).value!.active!.isSignedIn, isFalse);
    });

    test('a guest sign-in is kept with the list, and an account sign-in ends it', () async {
      await container.read(sourcesProvider.future);
      final controller = container.read(sourcesProvider.notifier);
      await controller.updateCredentials(
        'a',
        const Credentials(accessToken: 'g'),
        username: 'Robin',
        guest: true,
      );
      expect(store.sources.single.guest, isTrue);
      expect(store.sources.single.username, 'Robin');
      // The same credentials and who: nothing to save.
      final before = store.sources;
      await controller.updateCredentials('a', const Credentials(accessToken: 'g'), guest: true);
      expect(identical(store.sources, before), isTrue);
      await controller.updateCredentials(
        'a',
        const Credentials(accessToken: 'p'),
        username: 'gm',
        guest: false,
      );
      expect(store.sources.single.guest, isFalse);
    });

    test('the guest flag survives a round trip and is left out for accounts', () {
      final guest = Source(
        id: 'g',
        name: 'n',
        kind: SourceKind.remote,
        baseUrl: Uri.parse('https://x.example'),
        guest: true,
      );
      expect(Source.fromJson(guest.toJson())!.guest, isTrue);
      final account = guest.copyWith(guest: false);
      expect(account.toJson().containsKey('guest'), isFalse);
      expect(Source.fromJson(account.toJson())!.guest, isFalse);
      expect(account.copyWith(name: 'm').guest, isFalse);
    });

    test('the first saved library opens when none was marked open', () async {
      store.activeId = null;
      final state = await container.read(sourcesProvider.future);
      expect(state.activeId, 'a');
    });

    test('new ids are random hex', () {
      final a = SourcesController.newId();
      expect(a, matches(RegExp(r'^[0-9a-f]{24}$')));
      expect(SourcesController.newId(), isNot(a));
    });
  });
}

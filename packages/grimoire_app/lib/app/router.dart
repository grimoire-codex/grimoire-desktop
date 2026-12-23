import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../campaigns/campaign_view.dart';
import '../campaigns/campaigns_view.dart';
import '../campaigns/wiki/notes_view.dart';
import '../campaigns/wiki/wiki_editor.dart' show activeNoteEditorGuard;
import '../characters/character_view.dart';
import '../characters/characters_view.dart';
import '../connect/connect_view.dart';
import '../connect/welcome_view.dart';
import '../duplicates/duplicates_view.dart';
import '../duplicates/review_view.dart';
import '../library/favorites_view.dart';
import '../library/library_view.dart';
import '../library/tags_view.dart';
import '../library/system_view.dart';
import '../media/map_view.dart';
import '../media/audio.dart';
import '../media/audio_view.dart';
import '../media/maps.dart';
import '../media/token_view.dart';
import '../media/tokens.dart';
import '../reader/reader_view.dart';
import '../search/search_view.dart';
import '../settings/settings_common.dart';
import '../settings/settings_view.dart';
import '../shell/app_shell.dart';
import '../shell/page_history.dart';
import '../shell/phone_shell.dart';
import '../sources/sources_controller.dart';
import '../sources/sources_view.dart';
import '../offline/downloads_view.dart';
import '../offline/offline_item_view.dart';

/// The app's routes. Until a library has been added, everything leads to /welcome.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/library',
    redirect: (context, state) {
      final sources = ref.read(sourcesProvider).value;
      if (sources == null) return null;
      final path = state.matchedLocation;
      final setup = path == '/welcome' || path == '/connect';
      if (sources.sources.isEmpty && !setup) return '/welcome';
      if (sources.sources.isNotEmpty && path == '/welcome') return '/library';
      if (sources.active?.guest == true && guestBarred(path)) return '/campaigns';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeView()),
      GoRoute(path: '/connect', builder: (_, _) => const ConnectView()),
      GoRoute(
        path: '/read/:bookId',
        builder: (_, state) => ReaderView(
          bookId: state.pathParameters['bookId']!,
          initialPage: int.tryParse(state.uri.queryParameters['page'] ?? ''),
        ),
      ),
      ShellRoute(
        builder: (_, _, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/library',
            builder: (_, _) =>
                const LibraryView(key: Key('library'), gameType: 'ttrpg', title: 'Library'),
          ),
          GoRoute(
            path: '/armory',
            builder: (_, _) =>
                const LibraryView(key: Key('armory'), gameType: 'wargame', title: 'Armory'),
          ),
          GoRoute(
            path: '/system/:systemId',
            builder: (_, state) => SystemView(
              key: ValueKey(state.pathParameters['systemId']),
              systemId: state.pathParameters['systemId']!,
            ),
          ),
          GoRoute(
            path: '/maps',
            builder: (_, state) => MapsView(folder: state.uri.queryParameters['folder'] ?? ''),
          ),
          GoRoute(
            path: '/maps/:mapId',
            builder: (_, state) => MapView(
              key: ValueKey(state.pathParameters['mapId']),
              mapId: state.pathParameters['mapId']!,
            ),
          ),
          GoRoute(
            path: '/tokens',
            builder: (_, state) => TokensView(folder: state.uri.queryParameters['folder'] ?? ''),
          ),
          GoRoute(
            path: '/tokens/:tokenId',
            builder: (_, state) => TokenView(
              key: ValueKey(state.pathParameters['tokenId']),
              tokenId: state.pathParameters['tokenId']!,
            ),
          ),
          GoRoute(
            path: '/audio',
            builder: (_, state) => AudioView(folder: state.uri.queryParameters['folder'] ?? ''),
          ),
          GoRoute(
            path: '/audio/:audioId',
            builder: (_, state) => TrackView(
              key: ValueKey(state.pathParameters['audioId']),
              audioId: state.pathParameters['audioId']!,
            ),
          ),
          GoRoute(
            path: '/search',
            builder: (_, state) => SearchView(initialQuery: state.uri.queryParameters['q'] ?? ''),
          ),
          GoRoute(path: '/favorites', builder: (_, _) => const FavoritesView()),
          GoRoute(
            path: '/tags',
            builder: (_, state) => TagsView(tag: state.uri.queryParameters['tag']),
          ),
          GoRoute(
            path: '/duplicates',
            builder: (_, state) => DuplicatesView(
              key: ValueKey(state.uri.toString()),
              filterType: state.uri.queryParameters['type'] ?? '',
              match: state.uri.queryParameters['match'] ?? '',
            ),
          ),
          GoRoute(
            path: '/duplicates/review/:type',
            builder: (_, state) {
              final q = state.uri.queryParameters;
              return DuplicateReviewView(
                key: ValueKey(state.uri.toString()),
                type: state.pathParameters['type']!,
                group: q['group'],
                ids: [
                  for (final id in (q['ids'] ?? '').split(','))
                    if (id.isNotEmpty) id,
                ],
                filterType: q['type'] ?? '',
                match: q['match'] ?? '',
              );
            },
          ),
          GoRoute(path: '/downloads', builder: (_, _) => const DownloadsView()),
          GoRoute(
            path: '/downloads/:type/:id',
            builder: (_, state) => OfflineItemView(
              key: ValueKey(state.uri.path),
              type: state.pathParameters['type']!,
              id: state.pathParameters['id']!,
            ),
          ),
          GoRoute(path: '/more', builder: (_, _) => const MoreView()),
          GoRoute(path: '/sources', builder: (_, _) => const SourcesView()),
          GoRoute(
            path: '/settings',
            onExit: (context, _) => leaveSettings(context, ref),
            builder: (_, _) => const SettingsView(key: Key('settings')),
          ),
          GoRoute(
            path: '/settings/:area',
            onExit: (context, _) => leaveSettings(context, ref),
            builder: (_, state) =>
                SettingsView(key: const Key('settings'), area: state.pathParameters['area']),
          ),
          GoRoute(path: '/campaigns', builder: (_, _) => const CampaignsView()),
          GoRoute(
            path: '/campaigns/:campaignId',
            builder: (_, state) => CampaignView(
              key: ValueKey(state.pathParameters['campaignId']),
              campaignId: state.pathParameters['campaignId']!,
            ),
          ),
          GoRoute(
            path: '/campaigns/:campaignId/notes',
            // An edit that won't save itself asks before the notes are left.
            onExit: (_, _) async => await activeNoteEditorGuard?.call() ?? true,
            builder: (_, state) => NotesView(
              key: ValueKey('notes-${state.pathParameters['campaignId']}'),
              campaignId: state.pathParameters['campaignId']!,
              initialNote: state.uri.queryParameters['note'],
            ),
          ),
          GoRoute(path: '/characters', builder: (_, _) => const CharactersView()),
          GoRoute(
            path: '/characters/:characterId',
            builder: (_, state) => CharacterView(
              key: ValueKey(state.pathParameters['characterId']),
              characterId: state.pathParameters['characterId']!,
            ),
          ),
        ],
      ),
    ],
  );
  ref.listen(sourcesProvider.select((s) => s.value?.sources.isEmpty), (_, _) => router.refresh());
  ref.listen(sourcesProvider.select((s) => s.value?.active?.guest), (_, _) => router.refresh());
  // Pages opened with `go`, for a phone's Back button. Pushed pages (the
  // reader, a map opened from a campaign) pop by themselves.
  void track() {
    final matches = router.routerDelegate.currentConfiguration;
    if (matches.isEmpty || matches.matches.any((m) => m is ImperativeRouteMatch)) return;
    ref.read(pageHistoryProvider).opened(matches.uri.toString());
  }

  router.routerDelegate.addListener(track);
  ref.listen(
    sourcesProvider.select((s) => s.value?.activeId),
    (_, _) => ref.read(pageHistoryProvider).clear(),
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Whether a guest is kept from [path]. A campaign's guest has no library,
/// armory, galleries or search: only their campaigns, their characters, and
/// what their GM shares with them (books in the reader, a map on its page).
bool guestBarred(String path) =>
    path == '/library' ||
    path == '/armory' ||
    path == '/maps' ||
    path == '/tokens' ||
    path == '/audio' ||
    path == '/search' ||
    path == '/favorites' ||
    path == '/tags' ||
    path.startsWith('/downloads') ||
    path.startsWith('/settings') ||
    path.startsWith('/duplicates') ||
    path.startsWith('/system/');

/// Whether Settings may be left: asks first when edits are unsaved.
Future<bool> leaveSettings(BuildContext context, Ref ref) async {
  if (ref.read(settingsDirtyProvider).isEmpty) return true;
  final ok = await confirmDiscard(context);
  if (ok) ref.read(settingsDirtyProvider.notifier).clear();
  return ok;
}

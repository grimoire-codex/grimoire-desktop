import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_host.dart';
import '../app/theme.dart';
import '../audio/player_bar.dart';
import '../audio/player_controller.dart';
import '../audio/soundboard_controller.dart';
import '../audio/soundboard_panel.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import 'library_switcher.dart';
import 'sign_in_again.dart';

/// The window's frame: the sidebar, and the open library's current page beside it.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(activeSourceProvider);
    final needsSignIn = source != null && !source.isSignedIn;
    final path = GoRouterState.of(context).uri.path;
    final playing = ref.watch(playerProvider.select((s) => s.current != null));
    final theme = Theme.of(context);
    return CallbackShortcuts(
      bindings: {
        if (source?.guest != true)
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () => context.go('/search'),
      },
      child: Focus(
        autofocus: true,
        // Messages float over the page, clear of the sidebar and the player.
        child: Theme(
          data: theme.copyWith(
            snackBarTheme: theme.snackBarTheme.copyWith(
              behavior: SnackBarBehavior.floating,
              insetPadding: EdgeInsets.fromLTRB(264, 0, 16, playing ? 88 : 16),
            ),
          ),
          child: Scaffold(
            body: Row(
              children: [
                SizedBox(width: 248, child: _Sidebar(path: path)),
                const VerticalDivider(width: 1),
                Expanded(
                  child: needsSignIn && path != '/sources'
                      ? SignInAgain(key: ValueKey(source.id), source: source)
                      : source?.kind == SourceKind.remote
                      ? _WithAudio(child: child)
                      : child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The page with the audio player along its foot, and the queue, chapters and
/// soundboard over it when open. Playing carries on from page to page.
class _WithAudio extends ConsumerWidget {
  const _WithAudio({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(playerProvider.select((s) => s.showQueue));
    final chapters = ref.watch(playerProvider.select((s) => s.showChapters));
    final playing = ref.watch(playerProvider.select((s) => s.current != null));
    final board = ref.watch(soundboardProvider.select((b) => (b.open, b.pads.isNotEmpty)));
    final moved = ref.watch(soundboardProvider.select((b) => b.offset));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Positioned.fill(child: child),
                if (board.$1)
                  // Dragged anywhere, but never out of the window.
                  Positioned(
                    left: (16 + moved.dx).clamp(0, (box.maxWidth - 240).clamp(0, double.infinity)),
                    bottom: (16 - moved.dy).clamp(
                      0,
                      (box.maxHeight - 120).clamp(0, double.infinity),
                    ),
                    top: 16,
                    child: const _BottomAligned(SoundboardPanel()),
                  )
                else if (board.$2 && !playing)
                  Positioned(
                    left: 16,
                    bottom: 16,
                    child: FloatingActionButton.small(
                      key: const Key('soundboard-launcher'),
                      tooltip: 'Open soundboard',
                      onPressed: () => ref.read(soundboardProvider.notifier).setOpen(true),
                      child: const Icon(Icons.grid_view),
                    ),
                  ),
                if (queue) const Positioned(right: 16, bottom: 16, child: QueuePanel()),
                if (chapters) const Positioned(right: 16, bottom: 16, child: ChaptersPanel()),
              ],
            ),
          ),
        ),
        const PlayerBar(),
      ],
    );
  }
}

/// Its child at the bottom of the room it is given, no taller than its own size.
class _BottomAligned extends StatelessWidget {
  const _BottomAligned(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.end,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Flexible(child: child)],
  );
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(activeSourceProvider);
    final text = Theme.of(context).textTheme;
    final inLibrary = path == '/library' || path.startsWith('/system/');
    // A campaign's guest has only their campaigns and characters.
    final guest = source?.guest == true;
    // Sections the server's admin has hidden.
    final hidden = source?.kind == SourceKind.remote && !guest
        ? ref.watch(uiSettingsProvider).value ?? const UISettingsResponse()
        : const UISettingsResponse();
    return ColoredBox(
      color: GrimoireColors.sidebar,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LibrarySwitcher(),
            const SizedBox(height: 16),
            if (!guest) ...[
              if (!hidden.hideLibrary)
                _NavItem(
                  icon: Icons.auto_stories_outlined,
                  label: 'Library',
                  selected: inLibrary,
                  onTap: () => context.go('/library'),
                ),
              if (!hidden.hideArmory)
                _NavItem(
                  icon: Icons.shield_outlined,
                  label: 'Armory',
                  selected: path == '/armory',
                  onTap: () => context.go('/armory'),
                ),
              // The galleries are the server's; a local library holds books.
              if (source?.kind == SourceKind.remote && !hidden.hideMaps)
                _NavItem(
                  icon: Icons.map_outlined,
                  label: 'Maps',
                  selected: path.startsWith('/maps'),
                  onTap: () => context.go('/maps'),
                ),
              if (source?.kind == SourceKind.remote && !hidden.hideAudio)
                _NavItem(
                  icon: Icons.music_note_outlined,
                  label: 'Audio',
                  selected: path.startsWith('/audio'),
                  onTap: () => context.go('/audio'),
                ),
              if (source?.kind == SourceKind.remote && !hidden.hideTokens)
                _NavItem(
                  icon: Icons.person_pin_circle_outlined,
                  label: 'Tokens',
                  selected: path.startsWith('/tokens'),
                  onTap: () => context.go('/tokens'),
                ),
            ],
            // Hiding Campaigns hides Characters too, as on the web.
            if (source?.kind == SourceKind.remote && !hidden.hideCampaigns)
              _NavItem(
                icon: Icons.history_edu,
                label: 'Campaigns',
                selected: path.startsWith('/campaigns'),
                onTap: () => context.go('/campaigns'),
              ),
            if (source?.kind == SourceKind.remote && !hidden.hideCampaigns)
              _NavItem(
                icon: Icons.person_outline,
                label: 'Characters',
                selected: path.startsWith('/characters'),
                onTap: () => context.go('/characters'),
              ),
            // Favorites and tags are kept on a server.
            if (!guest && source?.kind == SourceKind.remote) ...[
              _NavItem(
                icon: Icons.favorite_border,
                label: 'Favorites',
                selected: path == '/favorites',
                onTap: () => context.go('/favorites'),
              ),
              _NavItem(
                icon: Icons.sell_outlined,
                label: 'Tags',
                selected: path == '/tags',
                onTap: () => context.go('/tags'),
              ),
            ],
            if (!guest)
              _NavItem(
                icon: Icons.search,
                label: 'Search',
                selected: path == '/search',
                onTap: () => context.go('/search'),
              ),
            const Spacer(),
            if (source != null && source.kind == SourceKind.local)
              ref.watch(appHostProvider).localLibraries?.status() ?? const SizedBox.shrink()
            else if (source != null) ...[
              if (source.username != null && source.isSignedIn)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: Text(
                    guest
                        ? 'Signed in as ${source.username} (guest)'
                        : 'Signed in as ${source.username}',
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
                ),
              if (!guest)
                _NavItem(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  selected: path.startsWith('/settings'),
                  onTap: () => context.go('/settings'),
                ),
              _NavItem(
                icon: Icons.open_in_new,
                label: 'Open in browser',
                selected: false,
                onTap: () => launchUrl(source.baseUrl),
              ),
            ],
            _NavItem(
              icon: Icons.tune,
              label: 'Manage libraries',
              selected: path == '/sources',
              onTap: () => context.go('/sources'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? GrimoireColors.accentBright : GrimoireColors.textDim;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? GrimoireColors.card : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

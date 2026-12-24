import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/shortcut.dart';
import '../app/app_host.dart';
import '../app/theme.dart';
import '../audio/player_bar.dart';
import '../audio/player_controller.dart';
import '../audio/soundboard_controller.dart';
import '../audio/soundboard_panel.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import 'library_switcher.dart';
import 'phone_shell.dart';
import 'sections.dart';
import 'sign_in_again.dart';
import '../offline/offline_banner.dart';
import '../widgets/compact.dart';

/// Pages that work without being signed in: the libraries themselves, and what
/// is on this device.
const signedOutPages = ['/sources', '/more', '/downloads'];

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
    final phone = ref.watch(appHostProvider).phone;
    final tabs = phone && isCompact(context);
    final signIn = needsSignIn && !signedOutPages.any((p) => path == p || path.startsWith('$p/'));
    final body = signIn
        ? SignInAgain(key: ValueKey(source.id), source: source)
        : source?.kind == SourceKind.remote
        ? _WithAudio(child: child)
        : child;
    final page = source?.kind == SourceKind.remote
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OfflineBanner(path: path),
              Expanded(child: body),
            ],
          )
        : body;
    final frame = Scaffold(
      body: tabs
          ? SafeArea(bottom: false, child: page)
          : SafeArea(
              child: Row(
                children: [
                  SizedBox(width: 248, child: _Sidebar(path: path)),
                  const VerticalDivider(width: 1),
                  Expanded(child: page),
                ],
              ),
            ),
      bottomNavigationBar: tabs ? PhoneTabs(path: path) : null,
    );
    return CallbackShortcuts(
      bindings: {
        if (source?.guest != true) shortcut(LogicalKeyboardKey.keyF): () => context.go('/search'),
      },
      child: Focus(
        autofocus: true,
        // Messages float over the page, clear of the sidebar and the player.
        child: Theme(
          data: theme.copyWith(
            snackBarTheme: theme.snackBarTheme.copyWith(
              behavior: SnackBarBehavior.floating,
              insetPadding: EdgeInsets.fromLTRB(tabs ? 16 : 264, 0, 16, playing ? 88 : 16),
            ),
          ),
          child: phone ? PhoneBack(child: frame) : frame,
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
    final guest = source?.guest == true;
    return ColoredBox(
      color: GrimoireColors.sidebar,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LibrarySwitcher(),
            const SizedBox(height: 16),
            for (final section in ref.watch(sectionsProvider))
              _NavItem(
                icon: section.icon,
                label: section.label,
                selected: section.holds(path),
                onTap: () => context.go(section.path),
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
              if (ref.watch(hasSettingsProvider))
                _NavItem(
                  icon: settingsSection.icon,
                  label: settingsSection.label,
                  selected: settingsSection.holds(path),
                  onTap: () => context.go(settingsSection.path),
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

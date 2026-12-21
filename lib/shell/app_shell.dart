import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import 'library_switcher.dart';
import 'local_status.dart';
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
    return CallbackShortcuts(
      bindings: {
        if (source?.guest != true)
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () => context.go('/search'),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              SizedBox(width: 248, child: _Sidebar(path: path)),
              const VerticalDivider(width: 1),
              Expanded(
                child: needsSignIn && path != '/sources'
                    ? SignInAgain(key: ValueKey(source.id), source: source)
                    : child,
              ),
            ],
          ),
        ),
      ),
    );
  }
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
              _NavItem(
                icon: Icons.auto_stories_outlined,
                label: 'Library',
                selected: inLibrary,
                onTap: () => context.go('/library'),
              ),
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
              if (source?.kind == SourceKind.remote && !hidden.hideTokens)
                _NavItem(
                  icon: Icons.person_pin_circle_outlined,
                  label: 'Tokens',
                  selected: path.startsWith('/tokens'),
                  onTap: () => context.go('/tokens'),
                ),
            ],
            if (source?.kind == SourceKind.remote)
              _NavItem(
                icon: Icons.history_edu,
                label: 'Campaigns',
                selected: path.startsWith('/campaigns'),
                onTap: () => context.go('/campaigns'),
              ),
            if (source?.kind == SourceKind.remote)
              _NavItem(
                icon: Icons.person_outline,
                label: 'Characters',
                selected: path.startsWith('/characters'),
                onTap: () => context.go('/characters'),
              ),
            if (!guest)
              _NavItem(
                icon: Icons.search,
                label: 'Search',
                selected: path == '/search',
                onTap: () => context.go('/search'),
              ),
            const Spacer(),
            if (source != null && source.kind == SourceKind.local)
              const LocalStatus()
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

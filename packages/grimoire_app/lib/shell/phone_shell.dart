import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import 'library_switcher.dart';
import 'page_history.dart';
import 'sections.dart';

/// Where everything without a tab of its own is listed.
const moreSection = AppSection('/more', 'More', Icons.menu);

/// The tabs a phone shows: the four used most at a table, then the rest.
List<AppSection> phoneTabs(List<AppSection> sections) => [
  for (final s in const [librarySection, campaignsSection, charactersSection, searchSection])
    if (sections.contains(s)) s,
  moreSection,
];

/// The tabs along a phone's foot.
class PhoneTabs extends ConsumerWidget {
  const PhoneTabs({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = phoneTabs(ref.watch(sectionsProvider));
    final at = tabs.indexWhere((t) => t.holds(path));
    return NavigationBar(
      key: const Key('phone-tabs'),
      height: 64,
      backgroundColor: GrimoireColors.sidebar,
      // Anything without a tab was reached from More.
      selectedIndex: at < 0 ? tabs.length - 1 : at,
      onDestinationSelected: (i) => context.go(tabs[i].path),
      destinations: [
        for (final t in tabs)
          NavigationDestination(key: Key('tab-${t.label}'), icon: Icon(t.icon), label: t.label),
      ],
    );
  }
}

/// The phone's More tab: the library switcher, and every section without a tab.
class MoreView extends ConsumerWidget {
  const MoreView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(activeSourceProvider);
    final sections = ref.watch(sectionsProvider);
    final tabs = phoneTabs(sections);
    final text = Theme.of(context).textTheme;
    Widget item(AppSection s) => ListTile(
      key: Key('more-${s.label}'),
      leading: Icon(s.icon, color: GrimoireColors.accent),
      title: Text(s.label),
      trailing: const Icon(Icons.chevron_right, color: GrimoireColors.textMuted),
      onTap: () => context.go(s.path),
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: LibrarySwitcher()),
        for (final s in sections)
          if (!tabs.contains(s)) item(s),
        const Divider(),
        if (ref.watch(hasSettingsProvider)) item(settingsSection),
        item(const AppSection('/sources', 'Manage libraries', Icons.tune)),
        if (source != null)
          ListTile(
            leading: const Icon(Icons.open_in_new, color: GrimoireColors.accent),
            title: const Text('Open in browser'),
            onTap: () => launchUrl(source.baseUrl, mode: LaunchMode.externalApplication),
          ),
        if (source?.username != null && source!.isSignedIn)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Signed in as ${source.username}${source.guest ? ' (guest)' : ''}',
              style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
            ),
          ),
      ],
    );
  }
}

/// Makes the system's Back retrace the pages opened inside [child], then
/// return to the first tab, and only then leave the app.
class PhoneBack extends ConsumerWidget {
  const PhoneBack({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.toString();
    final home = phoneTabs(ref.watch(sectionsProvider)).first.path;
    final history = ref.read(pageHistoryProvider);
    final back = history.before(location) ?? (location == home ? null : home);
    return PopScope(
      canPop: back == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && back != null) context.go(back);
      },
      child: child,
    );
  }
}

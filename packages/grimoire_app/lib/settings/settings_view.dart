import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/current_user.dart';
import 'access_sections.dart';
import 'account_sections.dart';
import 'addon_sections.dart';
import 'backup_sections.dart';
import 'catalogue_sections.dart';
import 'connection_sections.dart';
import 'guest_sections.dart';
import 'library_sections.dart';
import 'logs_section.dart';
import 'naming_sections.dart';
import 'oidc_section.dart';
import 'overview_section.dart';
import 'people_sections.dart';
import 'preference_sections.dart';
import 'settings_common.dart';
import 'share_link_sections.dart';
import 'sidebar_sections.dart';
import 'sign_in_sections.dart';
import '../widgets/compact.dart';

/// One searchable section of an area.
typedef SettingsEntry = ({String id, String title, String keywords});

/// An area of Settings: its own page in the rail, made of sections.
class SettingsArea {
  const SettingsArea({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.entries,
    required this.build,
    this.server = false,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;

  /// Whether it is one of the server's (admins only), rather than the user's own.
  final bool server;
  final List<SettingsEntry> entries;
  final List<Widget> Function(AuthMeResponse me, UISettingsResponse? ui) build;
}

/// Every area, in the rail's order. Mirrors the web's settings `registry.ts`.
final settingsAreas = <SettingsArea>[
  SettingsArea(
    id: 'account',
    title: 'Account',
    description:
        'Your name and email, your password and signed-in devices, and deleting your account.',
    icon: Icons.person_outline,
    entries: const [
      (id: 'profile', title: 'Profile', keywords: 'display name, email, mail, address'),
      (id: 'password', title: 'Change password', keywords: 'password, reset'),
      (
        id: 'sessions',
        title: 'Signed-in devices',
        keywords: 'devices, log out, sign out, sessions',
      ),
      (id: 'delete-account', title: 'Delete account', keywords: 'remove, close account'),
    ],
    build: (me, ui) => const [
      ProfileSection(),
      PasswordSection(),
      SessionsSection(),
      DeleteAccountSection(),
    ],
  ),
  SettingsArea(
    id: 'preferences',
    title: 'Preferences',
    description: 'What you see, and the stats in your sidebar on the web.',
    icon: Icons.tune,
    entries: const [
      (id: 'explicit', title: 'Content', keywords: 'explicit, adult, 18+, mature'),
      (id: 'sidebar-stats', title: 'Sidebar stats', keywords: 'stats, counts, sidebar'),
    ],
    build: (me, ui) => const [ExplicitSection(), SidebarStatsSection()],
  ),
  SettingsArea(
    id: 'connections',
    title: 'Connections',
    description: 'Reading apps, API keys and share links.',
    icon: Icons.link,
    entries: const [
      (id: 'opds', title: 'OPDS feed', keywords: 'e-reader, kavita, panels, chunky, feed, ebook'),
      (id: 'api-keys', title: 'API keys', keywords: 'token, scripts, mcp, homepage, automation'),
      (
        id: 'share-links',
        title: 'Share links',
        keywords: 'share, public link, revoke, password, expire, vtt, discord',
      ),
    ],
    build: (me, ui) => [
      const OpdsSection(),
      if ((ui?.apiKeysEnabled ?? false) && me.apiKeysAllowed) const ApiKeysSection(),
      // Listed while the server has share links at all, so someone whose
      // permission was withdrawn can still revoke what they made.
      if ((ui?.shareLinksEnabled ?? false) && me.role != 'guest')
        ShareLinksSection(canShare: canShareLinks(me, ui)),
    ],
  ),
  SettingsArea(
    id: 'overview',
    title: 'Overview',
    description: 'How the server stands at a glance. Each line opens the settings behind it.',
    icon: Icons.dashboard_outlined,
    server: true,
    entries: const [
      (
        id: 'overview',
        title: 'Overview',
        keywords: 'status, summary, at a glance, health, attention, updates',
      ),
    ],
    build: (me, ui) => const [OverviewSection()],
  ),
  SettingsArea(
    id: 'people',
    title: 'People',
    description:
        'Accounts on this server, their roles and permissions, and the guests GMs have invited.',
    icon: Icons.group_outlined,
    server: true,
    entries: const [
      (
        id: 'users',
        title: 'Users',
        keywords:
            'accounts, add user, roles, admin, gm, player, permissions, password, email, '
            'delete, access grants, restricted, campaigns, api keys, share links, explicit, activity',
      ),
      (id: 'guests', title: 'Guests', keywords: 'guest accounts, convert, merge, invite code'),
    ],
    build: (me, ui) => const [UsersSection(), GuestsSection()],
  ),
  SettingsArea(
    id: 'access',
    title: 'Access',
    description:
        'What people can see and do across the server: restricted categories and folders, '
        'campaign upload limits, every API key in use, and who may make share links.',
    icon: Icons.shield_outlined,
    server: true,
    entries: const [
      (
        id: 'category-access',
        title: 'Category restrictions',
        keywords: 'restricted, hide, gm only, admin only, categories, adventures, supplements',
      ),
      (
        id: 'folder-access',
        title: 'Folder restrictions',
        keywords: 'restricted, hide, folder, gm guide, books, armory',
      ),
      (
        id: 'campaign-uploads',
        title: 'Campaign uploads',
        keywords: 'upload, files, limit, size, megabytes, mb, quota',
      ),
      (id: 'all-api-keys', title: 'All API keys', keywords: 'api keys, tokens, revoke, apps'),
      (
        id: 'share-link-roles',
        title: 'Share links by role',
        keywords: 'share links, public link, gm, player, roles, permission',
      ),
    ],
    build: (me, ui) => [
      const CategoryAccessSection(),
      const FolderAccessSection(),
      const CampaignUploadsSection(),
      if (ui?.apiKeysEnabled ?? false) const ApiKeysSection(all: true),
      const ShareLinkRolesSection(),
    ],
  ),
  SettingsArea(
    id: 'sign-in',
    title: 'Sign-in',
    description:
        'How people get in: passwords, single sign-on, guest codes and the sign-in page\'s '
        'message.',
    icon: Icons.login,
    server: true,
    entries: const [
      (
        id: 'password-sign-in',
        title: 'Password sign-in',
        keywords: 'password, login, authentication, local accounts',
      ),
      (
        id: 'oidc',
        title: 'Single sign-on',
        keywords:
            'oidc, openid, sso, keycloak, authentik, authelia, auth0, okta, provider, client '
            'secret, groups, login button, redirect',
      ),
      (id: 'guest-access', title: 'Guest access', keywords: 'guest, invite codes, campaign'),
      (
        id: 'login-message',
        title: 'Sign-in message',
        keywords: 'login message, welcome, notice, legal, custom message',
      ),
    ],
    build: (me, ui) => const [
      SignInKeyNote(),
      PasswordSignInSection(),
      OidcSection(),
      GuestCodesSection(),
      LoginMessageSection(),
    ],
  ),
  SettingsArea(
    id: 'library',
    title: 'Library',
    description:
        'Keeping the library folder and Grimoire in step: scanning, how files and folders are '
        'read, and removing the records of files that are gone.',
    icon: Icons.folder_open_outlined,
    server: true,
    entries: const [
      (id: 'rescan', title: 'Rescan library', keywords: 'scan, index, refresh, new files, ocr'),
      (
        id: 'watch',
        title: 'Watch for changes',
        keywords: 'watch, inotify, polling, network share, nfs, smb, automatic',
      ),
      (
        id: 'scheduled-rescan',
        title: 'Scheduled rescan',
        keywords: 'schedule, nightly, daily, weekly, hourly, time, cleanup',
      ),
      (
        id: 'folder-reading',
        title: 'Reading folders',
        keywords: 'category inference, folder names, book folder media, maps, tokens, galleries',
      ),
      (
        id: 'folder-naming',
        title: 'Folder naming patterns',
        keywords: 'filenames, titles, rename, pattern, publisher, year, version',
      ),
      (
        id: 'variant-rules',
        title: 'Variant filename rules',
        keywords: 'variants, gridless, printer friendly, markers, duplicates',
      ),
      (
        id: 'duplicates',
        title: 'Duplicate detection',
        keywords: 'duplicates, copies, merge, identical, same file, versions, dedupe',
      ),
      (
        id: 'cleanup',
        title: 'Database cleanup',
        keywords: 'missing files, remove records, clean, orphaned',
      ),
    ],
    build: (me, ui) => const [
      RescanSection(),
      WatchSection(),
      ScheduleSection(),
      FolderReadingSection(),
      FolderNamingSection(),
      VariantRulesSection(),
      DuplicatesSection(),
      CleanupSection(),
    ],
  ),
  SettingsArea(
    id: 'catalogue',
    title: 'Catalogue',
    description:
        'Where book and system details come from and what they may say: Grimoire Codex DB, the '
        'lookup lists the editors offer, and the sidecar files written back into the library.',
    icon: Icons.menu_book_outlined,
    server: true,
    entries: const [
      (
        id: 'codex',
        title: 'Grimoire Codex DB',
        keywords: 'codex, catalogue, metadata, collection, sync',
      ),
      (id: 'genres', title: 'Genres', keywords: 'genre, lookup, tags, fantasy, horror'),
      (id: 'system-families', title: 'System families', keywords: 'family, lookup, pbta, d20'),
      (id: 'parent-systems', title: 'Parent systems', keywords: 'parent, editions, lookup'),
      (id: 'licenses', title: 'Licenses', keywords: 'license, ogl, creative commons, lookup'),
      (
        id: 'dice-materials',
        title: 'Dice and materials',
        keywords: 'dice, cards, materials, lookup',
      ),
      (
        id: 'sidecars',
        title: 'Metadata sidecars',
        keywords: 'opf, nfo, json, yaml, calibre, jellyfin, export, covers',
      ),
    ],
    build: (me, ui) => const [
      CodexSection(),
      LookupSection(
        list: 'genres',
        title: 'Genres',
        description:
            'The genres the editors offer. The defaults can be removed; add your own, under '
            'another if you like.',
      ),
      LookupSection(
        list: 'system-families',
        title: 'System families',
        description: 'The system families the editors offer.',
      ),
      LookupSection(
        list: 'parent-systems',
        title: 'Parent systems',
        description:
            'Parent systems (such as "Dungeons & Dragons") that group related systems and '
            'editions.',
        placeholder: 'Parent system name',
      ),
      LookupSection(
        list: 'licenses',
        title: 'Licenses',
        description:
            'The licenses systems and books can be under. A book can have its own, apart from its '
            'system\'s.',
        placeholder: 'License name',
      ),
      LookupSection(
        list: 'dice-materials',
        title: 'Dice and materials',
        description: 'The dice and materials the system editor offers, by group.',
      ),
      SidecarSection(),
    ],
  ),
  SettingsArea(
    id: 'addons',
    title: 'Add-ons',
    description: 'Community add-ons, and the character content packs installed on the server.',
    icon: Icons.extension_outlined,
    server: true,
    entries: const [
      (
        id: 'community-addons',
        title: 'Community add-ons',
        keywords: 'add-ons, plugins, scrapers, importers, scripts, sources, index, token',
      ),
      (
        id: 'content-packs',
        title: 'Content packs',
        keywords: 'content, packs, classes, spells, items, rulesets, srd',
      ),
    ],
    build: (me, ui) => const [AddonsSection(), ContentPacksSection()],
  ),
  SettingsArea(
    id: 'sidebar',
    title: 'Sidebar',
    description: 'What the sidebar shows everyone.',
    icon: Icons.view_sidebar_outlined,
    server: true,
    entries: const [
      (
        id: 'sidebar-visibility',
        title: 'Sidebar sections',
        keywords:
            'hide, maps, tokens, audio, models, campaigns, armies, leagues, armory, navigation',
      ),
      (
        id: 'default-stats',
        title: 'Default sidebar stats',
        keywords: 'stats, counts, footer, default',
      ),
    ],
    build: (me, ui) => const [SidebarVisibilitySection(), DefaultStatsSection()],
  ),
  SettingsArea(
    id: 'backups',
    title: 'Backups',
    description: 'Backing up the database and Grimoire\'s own files, by hand or on a schedule.',
    icon: Icons.backup_outlined,
    server: true,
    entries: const [
      (id: 'backup-list', title: 'Backups', keywords: 'back up now, download, restore, zip'),
      (
        id: 'backup-schedule',
        title: 'Automatic backups',
        keywords: 'schedule, retention, keep, folder, location, nightly',
      ),
    ],
    build: (me, ui) => const [BackupListSection(), BackupScheduleSection()],
  ),
  SettingsArea(
    id: 'logs',
    title: 'Logs',
    description: 'What the server has been doing, to follow live or look back through.',
    icon: Icons.receipt_long_outlined,
    server: true,
    entries: const [
      (id: 'logs', title: 'Server log', keywords: 'log, errors, warnings, debug, activity'),
    ],
    build: (me, ui) => const [LogsSection()],
  ),
];

/// Settings: the user's own areas, and the server's for an admin. Mirrors
/// the web's `SettingsView`.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key, this.area});

  final String? area;

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  String _query = '';

  Future<void> _open(String area) async {
    if (area == widget.area) return;
    await openSettingsArea(context, ref, area);
  }

  List<SettingsArea> _visible(AuthMeResponse me) => [
    for (final a in settingsAreas)
      if (!a.server || me.role == 'admin') a,
  ];

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final ui = ref.watch(uiSettingsProvider).value;
    final user = me.value;
    if (user == null) {
      return me.isLoading
          ? const Center(child: CircularProgressIndicator())
          : const Center(child: Text('Sign in to change settings.'));
    }
    final areas = _visible(user);
    // An admin lands on the Overview; everyone else on their account.
    final landing = user.role == 'admin' ? 'overview' : 'account';
    final area =
        areas.where((a) => a.id == widget.area).firstOrNull ??
        areas.firstWhere((a) => a.id == landing, orElse: () => areas.first);
    final compact = isCompact(context);
    final inset = pageInset(context, wide: 32);
    return ListAndDetail(
      listWidth: 240,
      // A phone starts from the list of areas, with none of them marked.
      open: widget.area != null,
      list: _rail(areas, compact ? null : area),
      detail: ListView(
        key: ValueKey('page-${area.id}'),
        padding: EdgeInsets.fromLTRB(inset, compact ? 8 : 24, inset, 40),
        children: [
          if (compact)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('settings-back'),
                onPressed: () => context.go('/settings'),
                icon: const Icon(Icons.chevron_left, size: 18),
                label: const Text('Settings'),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(area.title, style: Theme.of(context).textTheme.headlineSmall)),
              if (area.server) const QuickRescan(),
            ],
          ),
          const SizedBox(height: 4),
          Text(area.description, style: const TextStyle(color: GrimoireColors.textMuted)),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: area.build(user, ui),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rail(List<SettingsArea> areas, SettingsArea? current) {
    final q = _query.toLowerCase();
    final hits = [
      if (q.isNotEmpty)
        for (final a in areas)
          for (final e in a.entries)
            if ('${a.title} ${e.title} ${e.keywords}'.toLowerCase().contains(q))
              (area: a, entry: e),
    ];
    Widget item(SettingsArea a) => ListTile(
      key: Key('area-${a.id}'),
      dense: true,
      selected: a.id == current?.id,
      selectedTileColor: GrimoireColors.cardHover,
      leading: Icon(a.icon, size: 18),
      title: Text(a.title),
      onTap: () => _open(a.id),
    );
    final own = [
      for (final a in areas)
        if (!a.server) a,
    ];
    final server = [
      for (final a in areas)
        if (a.server) a,
    ];
    return Material(
      color: GrimoireColors.sidebar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            key: const Key('settings-search'),
            decoration: const InputDecoration(
              hintText: 'Search settings',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          if (q.isNotEmpty) ...[
            if (hits.isEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Nothing matches.', style: TextStyle(color: GrimoireColors.textMuted)),
              ),
            for (final h in hits)
              ListTile(
                key: Key('hit-${h.entry.id}'),
                dense: true,
                title: Text(h.entry.title),
                subtitle: Text(h.area.title),
                onTap: () => _open(h.area.id),
              ),
          ] else ...[
            const _Group('You'),
            for (final a in own) item(a),
            if (server.isNotEmpty) ...[const SizedBox(height: 12), const _Group('Server')],
            for (final a in server) item(a),
          ],
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontSize: 11, letterSpacing: 1, color: GrimoireColors.textMuted),
    ),
  );
}

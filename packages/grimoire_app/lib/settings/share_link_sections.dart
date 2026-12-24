import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../share/share_links.dart';
import '../widgets/async_body.dart';
import 'server_settings.dart';
import 'settings_common.dart';

/// Your share links, across everything you shared. Shown even after an admin
/// takes the permission away: the links are suspended rather than deleted,
/// and this is where you see that, or take one down for good.
class ShareLinksSection extends StatelessWidget {
  const ShareLinksSection({super.key, required this.canShare});

  final bool canShare;

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-share-links'),
    title: 'Share links',
    description: canShare
        ? "Every link you've made. Copy one again, or revoke it to stop it working."
        : "You can't create share links right now. Links you made before are paused, not "
              'deleted, and work again if an admin restores your permission.',
    child: const ShareLinkList(
      query: ownShareLinks,
      emptyText: "You haven't made any share links.",
      showItem: true,
    ),
  );
}

/// Which roles may make share links by default. Admins always may; a
/// person's own setting, under People, overrides this either way.
class ShareLinkRolesSection extends ConsumerWidget {
  const ShareLinkRolesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    key: const Key('section-share-link-roles'),
    title: 'Share links by role',
    description:
        "Who can create public share links by default. A person's own setting, under People, "
        'overrides this.',
    child: AsyncBody(
      value: ref.watch(serverSettingsProvider),
      onRetry: () => ref.invalidate(serverSettingsProvider),
      data: (s) => !s.shareLinksEnabled
          ? const Text(
              'Share links are turned off on this server (SHARE_LINKS_ENABLED=false).',
              key: Key('share-roles-off'),
              style: TextStyle(color: GrimoireColors.textMuted),
            )
          : const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  key: Key('share-role-admin'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('Admin'),
                  subtitle: Text('Admins can always create share links'),
                  trailing: Text('Always', style: TextStyle(color: GrimoireColors.textMuted)),
                ),
                ServerSwitch(setting: 'share_links_role_gm', title: 'GM'),
                ServerSwitch(setting: 'share_links_role_player', title: 'Player'),
              ],
            ),
    ),
  );
}

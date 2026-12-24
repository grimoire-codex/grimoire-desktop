import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_format.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'people_dialogs.dart';
import 'people_providers.dart';
import 'settings_common.dart';
import 'user_editor.dart';
import '../widgets/compact.dart';

const _gmColor = Color(0xFFD4913A);

/// Every permanent account, each opening into an editor. Mirrors the web's
/// `UsersTab`.
class UsersSection extends ConsumerStatefulWidget {
  const UsersSection({super.key});

  @override
  ConsumerState<UsersSection> createState() => _UsersSectionState();
}

class _UsersSectionState extends ConsumerState<UsersSection> {
  String? _open;

  Future<void> _add() async {
    final rules = await passwordRules(ref);
    if (!mounted) return;
    final user = await showDialog<UserOut>(
      context: context,
      builder: (_) => AddUserDialog(passwords: rules.enabled, minLength: rules.minLength),
    );
    if (user == null || !mounted) return;
    ref.read(usersProvider.notifier).added(user);
    settingsTell(context, 'Added ${user.username}.');
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider);
    final me = ref.watch(currentUserProvider).value;
    final ui = ref.watch(uiSettingsProvider).value;
    return SettingsSection(
      title: 'Users',
      description: 'Add accounts, change roles and permissions, and set passwords.',
      child: AsyncBody<List<UserOut>>(
        value: users,
        onRetry: () => ref.invalidate(usersProvider),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  list.length == 1 ? '1 user' : '${list.length} users',
                  style: const TextStyle(color: GrimoireColors.textMuted),
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('add-user'),
                  onPressed: _add,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add user'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final u in list)
              _UserRow(
                key: Key('user-${u.id}'),
                user: u,
                isSelf: u.id == me?.id,
                open: _open == u.id,
                apiKeysOn: ui?.apiKeysEnabled ?? false,
                shareLinksOn: ui?.shareLinksEnabled ?? false,
                onToggle: () => setState(() => _open = _open == u.id ? null : u.id),
              ),
          ],
        ),
      ),
    );
  }
}

/// This server's password rules, or the usual ones when they can't be read.
Future<({bool enabled, int minLength})> passwordRules(WidgetRef ref) async {
  try {
    return await ref.read(passwordRulesProvider.future);
  } on GrimoireException {
    return (enabled: true, minLength: 8);
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    super.key,
    required this.user,
    required this.isSelf,
    required this.open,
    required this.apiKeysOn,
    required this.shareLinksOn,
    required this.onToggle,
  });

  final UserOut user;
  final bool isSelf;
  final bool open;
  final bool apiKeysOn;
  final bool shareLinksOn;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final badges = permissionBadges(user, apiKeysOn: apiKeysOn, shareLinksOn: shareLinksOn);
    final now = DateTime.now().toUtc();
    final active = utcTime(user.lastActiveAt);
    final login = utcTime(user.lastLoginAt);
    final tone = switch (recency(active, now)) {
      Recency.day => GrimoireColors.text,
      Recency.month => GrimoireColors.textDim,
      _ => GrimoireColors.textMuted,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: open ? GrimoireColors.bgDeep : GrimoireColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: GrimoireColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('user-row-${user.id}'),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      open ? Icons.expand_more : Icons.chevron_right,
                      size: 18,
                      color: GrimoireColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    if (isCompact(context))
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            _name(),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                RoleChip(user.role),
                                for (final b in badges) _Badge(b),
                                Text(
                                  active == null ? 'Never signed in' : timeAgo(active, now),
                                  key: Key('user-active-${user.id}'),
                                  style: TextStyle(fontSize: 12, color: tone),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Expanded(flex: 3, child: _name()),
                      SizedBox(
                        width: 84,
                        child: Align(alignment: Alignment.centerLeft, child: RoleChip(user.role)),
                      ),
                      Expanded(
                        flex: 4,
                        child: badges.isEmpty
                            ? const Text(
                                'None',
                                style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                              )
                            : Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [for (final b in badges) _Badge(b)],
                              ),
                      ),
                      SizedBox(
                        width: 112,
                        child: Tooltip(
                          message: [
                            if (active != null) 'Last active ${formatWhen(active)}',
                            if (login != null) 'Last signed in ${formatWhen(login)}',
                          ].join('\n'),
                          child: Text(
                            active == null ? 'Never' : timeAgo(active, now),
                            key: Key('user-active-${user.id}'),
                            style: TextStyle(fontSize: 13, color: tone),
                          ),
                        ),
                      ),
                      Tooltip(
                        message: 'Owned campaigns',
                        child: SizedBox(
                          width: 44,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Icon(
                                Icons.history_edu,
                                size: 15,
                                color: user.campaignCount > 0
                                    ? GrimoireColors.accent
                                    : GrimoireColors.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Text('${user.campaignCount}'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (open) ...[
              const Divider(height: 1),
              UserEditor(
                key: Key('user-editor-${user.id}'),
                user: user,
                isSelf: isSelf,
                apiKeysOn: apiKeysOn,
                shareLinksOn: shareLinksOn,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _name() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              user.username,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          if (isSelf)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Text('(you)', style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
            ),
          if (user.oidcLinked)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Tooltip(
                message: 'This account is linked to an OpenID Connect identity provider.',
                child: _Chip('OIDC', GrimoireColors.textDim),
              ),
            ),
        ],
      ),
      if (user.email != null)
        Text(
          user.email!,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
        ),
    ],
  );
}

/// A time as the editor shows it: "Dec 21, 2026, 2:00 PM", in local time.
String formatWhen(DateTime at) => formatDateTime(at.toLocal());

/// An account's role as a small coloured label.
class RoleChip extends StatelessWidget {
  const RoleChip(this.role, {super.key});

  final String? role;

  @override
  Widget build(BuildContext context) => _Chip(roleLabel(role).toUpperCase(), switch (role) {
    'admin' => GrimoireColors.accent,
    'gm' => _gmColor,
    _ => GrimoireColors.textDim,
  });
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      border: Border.all(color: color.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: color),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (label) {
      'Campaigns' => (Icons.history_edu, GrimoireColors.accent),
      'API keys' => (Icons.key, GrimoireColors.textDim),
      'Share links' => (Icons.share, GrimoireColors.textDim),
      _ => (Icons.local_fire_department, GrimoireColors.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    );
  }
}

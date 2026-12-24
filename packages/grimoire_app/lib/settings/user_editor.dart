import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../share/share_links.dart';
import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'logs_section.dart';
import 'people_dialogs.dart';
import 'people_providers.dart';
import 'people_sections.dart';
import 'settings_common.dart';

/// One account's editor: email, role, permissions, activity, a new password,
/// library access grants, the campaigns it runs, and deleting it. Mirrors the
/// web's `UserExpandedEditor`.
class UserEditor extends ConsumerStatefulWidget {
  const UserEditor({
    super.key,
    required this.user,
    required this.isSelf,
    required this.apiKeysOn,
    required this.shareLinksOn,
  });

  final UserOut user;
  final bool isSelf;
  final bool apiKeysOn;
  final bool shareLinksOn;

  @override
  ConsumerState<UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends ConsumerState<UserEditor> {
  late final _email = TextEditingController(text: widget.user.email ?? '');
  final _password = TextEditingController();
  var _settingPassword = false;
  var _busy = false;
  // Bumped when a change is refused, so the menus show the saved value again.
  var _refusals = 0;
  String? _emailError;
  String? _passwordError;

  UserOut get _user => widget.user;
  String get _dirtyId => 'user-email-${_user.id}';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  void deactivate() {
    // A closed editor's unsaved email no longer holds Settings open; marked
    // after this frame, as providers can't change while the tree is building.
    final dirty = ref.read(settingsDirtyProvider.notifier);
    final id = _dirtyId;
    Future.microtask(() => dirty.mark(id, false));
    super.deactivate();
  }

  /// Saves [changes]; says [done] once saved, or the server's refusal.
  Future<bool> _change(UserUpdate changes, {String? done}) async {
    setState(() => _busy = true);
    final error = await ref.read(usersProvider.notifier).change(_user.id, changes);
    if (!mounted) return false;
    setState(() => _busy = false);
    if (error != null) _refusals++;
    final message = error ?? done;
    if (message != null) settingsTell(context, message);
    return error == null;
  }

  Future<void> _saveEmail() async {
    setState(() => _busy = true);
    final error = await ref
        .read(usersProvider.notifier)
        .change(_user.id, UserUpdate(email: _email.text.trim()));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _emailError = error;
    });
    if (error == null) {
      ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, false);
      settingsTell(context, _email.text.trim().isEmpty ? 'Email removed.' : 'Email saved.');
    }
  }

  Future<void> _setPassword() async {
    final rules = await passwordRules(ref);
    if (_password.text.length < rules.minLength) {
      return setState(() => _passwordError = 'At least ${rules.minLength} characters.');
    }
    setState(() => _busy = true);
    final error = await ref
        .read(usersProvider.notifier)
        .change(_user.id, UserUpdate(password: _password.text));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _passwordError = error;
      if (error == null) {
        _settingPassword = false;
        _password.clear();
      }
    });
    if (error == null) {
      settingsTell(
        context,
        "${_user.username}'s password is set, and they were signed out everywhere.",
      );
    }
  }

  Future<void> _role(String role) async {
    if (role == _user.role) return;
    final wasGm = _user.role == 'gm';
    if (wasGm) {
      // The server drops a GM's grants with the role: say so first.
      final grants = await ref
          .read(accessGrantsProvider(_user.id).future)
          .catchError((Object _) => <AccessGrantOut>[]);
      if (!mounted) return;
      if (grants.isNotEmpty &&
          !await confirmAction(
            context,
            title: 'Change ${_user.username} to ${roleLabel(role)}?',
            message:
                'Only GMs hold library access grants, so their '
                '${grants.length == 1 ? 'grant is' : '${grants.length} grants are'} removed.',
            action: 'Change role',
          )) {
        if (mounted) setState(() => _refusals++);
        return;
      }
    }
    if (!mounted) return;
    final done = await _change(
      UserUpdate(role: role),
      done:
          "${_user.username}'s role is now ${roleLabel(role)}. They were signed out everywhere, "
          'to sign in again with it.',
    );
    if (done && wasGm) ref.invalidate(accessGrantsProvider(_user.id));
  }

  Future<void> _delete() async {
    final owned = _user.campaignCount;
    if (!await confirmAction(
      context,
      title: 'Delete ${_user.username}?',
      message:
          'Their account is deleted for good, with their characters and armies'
          '${owned == 0
              ? ''
              : owned == 1
              ? ' and the campaign they run'
              : ' and the $owned campaigns they run'}. '
          "This can't be undone.",
      action: 'Delete user',
    )) {
      return;
    }
    final name = _user.username;
    final error = await ref.read(usersProvider.notifier).delete(_user.id);
    if (mounted) settingsTell(context, error ?? 'Deleted $name.');
  }

  @override
  Widget build(BuildContext context) {
    final passwords = ref.watch(passwordRulesProvider).value?.enabled ?? true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 28,
            runSpacing: 18,
            children: [
              _Field(label: 'Email', child: _emailField()),
              _Field(label: 'Role', child: _roleField()),
              _Field(label: 'Permissions', child: _permissions()),
              _Field(label: 'Activity', child: _activity()),
              if (passwords && !widget.isSelf) _Field(label: 'Password', child: _passwordField()),
            ],
          ),
          if (!widget.isSelf) ...[const Divider(height: 32), _AccessGrants(user: _user)],
          const Divider(height: 32),
          _Campaigns(user: _user),
          if (widget.shareLinksOn) ...[const Divider(height: 32), _ShareLinks(user: _user)],
          const Divider(height: 32),
          Align(
            alignment: Alignment.centerRight,
            child: maybeTooltip(
              widget.isSelf ? "You can't delete your own account" : null,
              OutlinedButton.icon(
                key: Key('delete-user-${_user.id}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: GrimoireColors.danger,
                  side: const BorderSide(color: GrimoireColors.danger),
                ),
                onPressed: widget.isSelf || _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete user'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emailField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              key: Key('user-email-${_user.id}'),
              controller: _email,
              autocorrect: false,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(hintText: 'user@example.com', isDense: true),
              onChanged: (v) => ref
                  .read(settingsDirtyProvider.notifier)
                  .mark(_dirtyId, v.trim() != (_user.email ?? '')),
              onSubmitted: (_) => _saveEmail(),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('user-email-save-${_user.id}'),
            onPressed: _busy ? null : _saveEmail,
            child: const Text('Save'),
          ),
        ],
      ),
      SettingsError(_emailError),
    ],
  );

  Widget _roleField() => maybeTooltip(
    widget.isSelf ? "You can't change your own role" : null,
    // A menu keeps what was picked: made again when the saved role changes,
    // or a change is refused, so it always shows the saved one.
    KeyedSubtree(key: ValueKey('${_user.role}-$_refusals'), child: _roleMenu()),
  );

  Widget _roleMenu() => DropdownButtonFormField<String>(
    key: Key('user-role-${_user.id}'),
    initialValue: _user.role ?? 'player',
    isExpanded: true,
    isDense: true,
    decoration: const InputDecoration(isDense: true),
    items: [for (final r in accountRoles) DropdownMenuItem(value: r, child: Text(roleLabel(r)))],
    onChanged: widget.isSelf || _busy ? null : (r) => _role(r ?? 'player'),
  );

  Widget _permissions() {
    final admin = _user.role == 'admin';
    Widget toggle(
      String key,
      String label,
      bool value,
      ValueChanged<bool>? onChanged, {
      String? tip,
    }) => maybeTooltip(
      tip,
      CheckboxListTile(
        key: Key('$key-${_user.id}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        visualDensity: VisualDensity.compact,
        value: value,
        title: Text(label),
        onChanged: onChanged == null || _busy ? null : (v) => onChanged(v ?? false),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        toggle(
          'perm-campaigns',
          'Campaigns',
          _user.campaignAccess,
          (v) => _change(UserUpdate(campaignAccess: v)),
          tip: 'Create, join and manage campaigns',
        ),
        if (widget.apiKeysOn)
          toggle(
            'perm-api-keys',
            'API keys',
            holdsApiKeys(_user),
            admin ? null : (v) => _change(UserUpdate(apiKeysEnabled: v)),
            tip: admin ? 'Admins can always use API keys' : 'Create and use API keys',
          ),
        toggle(
          'perm-explicit',
          'Explicit',
          _user.allowExplicit,
          widget.isSelf ? null : (v) => _change(UserUpdate(allowExplicit: v)),
          tip: widget.isSelf ? 'Change your own under Preferences' : 'See explicit content',
        ),
        if (widget.shareLinksOn) ...[
          const SizedBox(height: 10),
          KeyedSubtree(
            key: ValueKey('${_user.shareLinks}-$_refusals'),
            child: DropdownButtonFormField<String>(
              key: Key('perm-share-links-${_user.id}'),
              initialValue: shareLinkChoices.containsKey(_user.shareLinks)
                  ? _user.shareLinks
                  : 'role',
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Share links', isDense: true),
              items: [
                for (final e in shareLinkChoices.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _user.shareLinksSource == 'disabled' || _busy
                  ? null
                  : (v) => _change(UserUpdate(shareLinks: v)),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            shareLinksStatus(_user),
            key: Key('share-links-status-${_user.id}'),
            style: TextStyle(
              fontSize: 12,
              color: _user.shareLinksAllowed ? GrimoireColors.accent : GrimoireColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _activity() {
    Widget line(String label, String? iso) {
      final at = utcTime(iso);
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              child: Text(label, style: const TextStyle(color: GrimoireColors.textMuted)),
            ),
            Expanded(
              child: Text(
                at == null ? 'Never' : formatWhen(at),
                style: TextStyle(color: at == null ? GrimoireColors.textMuted : null),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line('Signed in', _user.lastLoginAt),
        line('Active', _user.lastActiveAt),
        TextButton.icon(
          key: Key('user-logs-${_user.id}'),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () {
            ref.read(logsUserProvider.notifier).set(_user.username);
            openSettingsArea(context, ref, 'logs');
          },
          icon: const Icon(Icons.receipt_long_outlined, size: 16),
          label: const Text('View in logs'),
        ),
      ],
    );
  }

  Widget _passwordField() => !_settingPassword
      ? Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: Key('set-password-${_user.id}'),
            onPressed: () => setState(() => _settingPassword = true),
            child: const Text('Set password'),
          ),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: Key('new-password-${_user.id}'),
              controller: _password,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'New password', isDense: true),
              onChanged: (_) => setState(() => _passwordError = null),
              onSubmitted: (_) => _setPassword(),
            ),
            SettingsError(_passwordError),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton(
                  key: Key('save-password-${_user.id}'),
                  onPressed: _busy ? null : _setPassword,
                  child: const Text('Save'),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _settingPassword = false;
                    _passwordError = null;
                    _password.clear();
                  }),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 236,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 11, letterSpacing: 0.8, color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 6),
        child,
      ],
    ),
  );
}

const _heading = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
const _note = TextStyle(fontSize: 13, color: GrimoireColors.textMuted, height: 1.4);

/// The admin-only systems and books a GM may see anyway (issue #258). Only
/// GMs hold grants, so anyone else gets the reason instead.
class _AccessGrants extends ConsumerStatefulWidget {
  const _AccessGrants({required this.user});

  final UserOut user;

  @override
  ConsumerState<_AccessGrants> createState() => _AccessGrantsState();
}

class _AccessGrantsState extends ConsumerState<_AccessGrants> {
  var _busy = false;

  Future<void> _run(Future<void> Function(GrimoireClient c) action, String done) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(activeClientProvider)!);
      ref.invalidate(accessGrantsProvider(widget.user.id));
      if (mounted) settingsTell(context, done);
    } on GrimoireException catch (e) {
      if (mounted) settingsTell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grant({required bool books}) async {
    final picked = await showDialog<GrantOption>(
      context: context,
      builder: (_) => GrantPickerDialog(books: books),
    );
    if (picked == null || !mounted) return;
    await _run(
      (c) => c.grantAccess(
        widget.user.id,
        AccessGrantCreate(
          scopeType: books ? 'book' : 'system',
          scopeId: picked.id,
          level: grantLevel,
        ),
      ),
      '${widget.user.username} can now see ${picked.name}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.user.role != 'gm') {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Library access grants', style: _heading),
          SizedBox(height: 4),
          Text(
            'Only GMs can hold access grants. Admins already see everything, and players '
            'cannot be granted past a restriction.',
            style: _note,
          ),
        ],
      );
    }
    final grants = ref.watch(accessGrantsProvider(widget.user.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Library access grants', style: _heading),
        const SizedBox(height: 4),
        const Text(
          'Let this GM see systems or books kept to admins, without lifting the restriction '
          'for anyone else.',
          style: _note,
        ),
        const SizedBox(height: 8),
        AsyncBody<List<AccessGrantOut>>(
          value: grants,
          onRetry: () => ref.invalidate(accessGrantsProvider(widget.user.id)),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (list.isEmpty)
                const Text(
                  'No grants yet.',
                  style: TextStyle(fontStyle: FontStyle.italic, color: GrimoireColors.textMuted),
                ),
              for (final g in list)
                Row(
                  key: Key('grant-${g.id}'),
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: g.scopeName.isEmpty ? '(deleted)' : g.scopeName),
                            TextSpan(
                              text: '  ${g.scopeType == 'book' ? 'Book' : 'System'}',
                              style: const TextStyle(color: GrimoireColors.textMuted),
                            ),
                            // Made on the web at its default level, which a GM
                            // is already past: say so rather than imply access.
                            if (!grantable(g.level))
                              const TextSpan(
                                text: '  · no effect: GMs already see this level',
                                style: TextStyle(color: GrimoireColors.danger, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('revoke-grant-${g.id}'),
                      tooltip: 'Revoke',
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              (c) => c.revokeAccessGrant(widget.user.id, g.id),
                              'Revoked ${g.scopeName.isEmpty ? 'the grant' : g.scopeName}.',
                            ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('grant-system'),
                    onPressed: _busy ? null : () => _grant(books: false),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Grant a system'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('grant-book'),
                    onPressed: _busy ? null : () => _grant(books: true),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Grant a book'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The campaigns an account runs, fetched only once opened.
class _Campaigns extends ConsumerWidget {
  const _Campaigns({required this.user});

  final UserOut user;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      key: Key('user-campaigns-${user.id}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text('Campaigns (${user.campaignCount})', style: _heading.copyWith(fontSize: 14)),
      children: [_CampaignList(userId: user.id)],
    ),
  );
}

/// Every share link an account made, fetched only once opened. The admin can
/// revoke any of them; one suspended because its owner lost the permission is
/// listed as such, since it comes back if the permission does.
class _ShareLinks extends StatelessWidget {
  const _ShareLinks({required this.user});

  final UserOut user;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      key: Key('user-share-links-${user.id}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text('Share links', style: _heading.copyWith(fontSize: 14)),
      children: [
        ShareLinkList(
          query: (type: null, id: null, userId: user.id),
          emptyText: 'No share links.',
          showItem: true,
        ),
      ],
    ),
  );
}

class _CampaignList extends ConsumerWidget {
  const _CampaignList({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<List<AdminCampaignOut>>(
    value: ref.watch(userCampaignsProvider(userId)),
    onRetry: () => ref.invalidate(userCampaignsProvider(userId)),
    data: (list) => list.isEmpty
        ? const Text('No campaigns.', style: TextStyle(color: GrimoireColors.textMuted))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in list)
                Container(
                  key: Key('user-campaign-${c.id}'),
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: GrimoireColors.card,
                    border: Border.all(color: GrimoireColors.border),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.history_edu, size: 14, color: GrimoireColors.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                          if (c.isGmCampaign ?? false)
                            const Padding(padding: EdgeInsets.only(left: 6), child: RoleChip('gm')),
                          if (c.systemName != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Text(
                                c.systemName!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: GrimoireColors.textMuted,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if ((c.description ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            c.description!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
  );
}

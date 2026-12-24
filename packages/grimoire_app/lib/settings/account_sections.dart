import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'settings_common.dart';
import '../app/app_host.dart';

GrimoireClient _client(WidgetRef ref) => ref.read(activeClientProvider)!;

/// One saved text field: the name shown to others, or the email.
class _ProfileField extends ConsumerStatefulWidget {
  const _ProfileField({
    super.key,
    required this.id,
    required this.label,
    required this.saved,
    required this.save,
    this.hint,
  });

  final String id;
  final String label;
  final String saved;
  final String? hint;
  final PreferencesUpdate Function(String value) save;

  @override
  ConsumerState<_ProfileField> createState() => _ProfileFieldState();
}

class _ProfileFieldState extends ConsumerState<_ProfileField> {
  late final _text = TextEditingController(text: widget.saved);
  bool _saving = false;
  String? _error;

  bool get _dirty => _text.text.trim() != widget.saved;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      ref.read(settingsDirtyProvider.notifier).mark(widget.id, _dirty);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _client(ref).updatePreferences(widget.save(_text.text.trim()));
      ref.read(settingsDirtyProvider.notifier).mark(widget.id, false);
      ref.invalidate(currentUserProvider);
      if (mounted) settingsTell(context, 'Saved.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: Key('${widget.id}-field'),
              controller: _text,
              decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
              onSubmitted: (_) => _dirty ? _save() : null,
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            key: Key('${widget.id}-save'),
            onPressed: _saving || !_dirty ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
      SettingsError(_error),
    ],
  );
}

/// The name shown to others, and the email address.
class ProfileSection extends ConsumerWidget {
  const ProfileSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null) return const SizedBox.shrink();
    return SettingsSection(
      key: const Key('section-profile'),
      title: 'Profile',
      description:
          'Your display name is shown to other people in place of your username; leave it '
          'blank to use ${me.username}. Your email is optional, and lets single sign-on find '
          'your account.',
      child: Column(
        children: [
          _ProfileField(
            key: ValueKey('display-${me.displayName}'),
            id: 'display-name',
            label: 'Display name',
            hint: me.username,
            saved: me.displayName ?? '',
            save: (v) => PreferencesUpdate(displayName: v),
          ),
          const SizedBox(height: 12),
          _ProfileField(
            key: ValueKey('email-${me.email}'),
            id: 'email',
            label: 'Email',
            saved: me.email ?? '',
            save: (v) => PreferencesUpdate(email: v),
          ),
        ],
      ),
    );
  }
}

/// A new password, given the current one.
class PasswordSection extends ConsumerStatefulWidget {
  const PasswordSection({super.key});

  @override
  ConsumerState<PasswordSection> createState() => _PasswordSectionState();
}

class _PasswordSectionState extends ConsumerState<PasswordSection> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_current, _next, _again]) {
      c.addListener(() {
        final typed = [_current, _next, _again].any((c) => c.text.isNotEmpty);
        ref.read(settingsDirtyProvider.notifier).mark('password', typed);
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_current, _next, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final client = _client(ref);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final min = (await client.authStatus()).passwordMinLength;
      if (_next.text != _again.text) {
        setState(() => _error = 'The new passwords do not match.');
        return;
      }
      if (_next.text.length < min) {
        setState(() => _error = 'The new password must be at least $min characters.');
        return;
      }
      await client.changePassword(_current.text, _next.text);
      for (final c in [_current, _next, _again]) {
        c.clear();
      }
      if (mounted) settingsTell(context, 'Password updated.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String key, String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: Key(key),
      controller: c,
      obscureText: true,
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-password'),
    title: 'Change password',
    description:
        'You stay signed in on this ${ref.read(appHostProvider).device} after changing it.',
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _field('password-current', 'Current password', _current),
          _field('password-new', 'New password', _next),
          _field('password-again', 'Confirm new password', _again),
          FilledButton(
            key: const Key('password-save'),
            onPressed: _saving || _current.text.isEmpty || _next.text.isEmpty ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Update password'),
          ),
          SettingsError(_error),
        ],
      ),
    ),
  );
}

final sessionsProvider = FutureProvider.autoDispose<List<SessionOut>>(
  (ref) => ref.watch(activeClientProvider)!.sessions(),
);

/// The devices signed in to the account, each to sign out.
class SessionsSection extends ConsumerStatefulWidget {
  const SessionsSection({super.key});

  @override
  ConsumerState<SessionsSection> createState() => _SessionsSectionState();
}

class _SessionsSectionState extends ConsumerState<SessionsSection> {
  String? _busy;
  String? _error;

  Future<void> _run(String id, Future<void> Function() action) async {
    setState(() {
      _busy = id;
      _error = null;
    });
    try {
      await action();
      ref.invalidate(sessionsProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(sessionsProvider);
    return SettingsSection(
      key: const Key('section-sessions'),
      title: 'Signed-in devices',
      description:
          'Devices signed in to your account. Signing one out can take up to 30 minutes to '
          'take full effect.',
      child: AsyncBody(
        value: sessions,
        onRetry: () => ref.invalidate(sessionsProvider),
        data: (list) {
          final others = list.where((s) => !s.current).length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (list.isEmpty)
                const Text(
                  'No devices are signed in with a password or single sign-on; this one may '
                  'use an API key.',
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
              for (final s in list)
                ListTile(
                  key: Key('session-${s.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    s.current ? Icons.verified_user_outlined : Icons.laptop_outlined,
                    color: s.current ? GrimoireColors.accent : GrimoireColors.textMuted,
                  ),
                  title: Text(
                    [
                      describeDevice(s.userAgent) ?? s.userAgent ?? 'Unknown device',
                      if (s.current) '(this device)',
                    ].join(' '),
                  ),
                  subtitle: Text(
                    [
                      sessionOrigin(s.origin),
                      ?s.ipAddress,
                      if (whenText(s.lastUsedAt ?? s.createdAt) case final used?) 'last used $used',
                    ].join(' · '),
                  ),
                  trailing: s.current
                      ? null
                      : TextButton(
                          key: Key('session-revoke-${s.id}'),
                          onPressed: _busy != null
                              ? null
                              : () => _run(s.id, () => _client(ref).revokeSession(s.id)),
                          child: const Text('Sign out'),
                        ),
                ),
              if (others > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(
                    key: const Key('sessions-revoke-others'),
                    onPressed: _busy != null
                        ? null
                        : () => _run('others', () async => _client(ref).revokeOtherSessions()),
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('Sign out all other devices'),
                  ),
                ),
              SettingsError(_error),
            ],
          );
        },
      ),
    );
  }
}

/// Deleting the account for good; not for an admin.
class DeleteAccountSection extends ConsumerStatefulWidget {
  const DeleteAccountSection({super.key});

  @override
  ConsumerState<DeleteAccountSection> createState() => _DeleteAccountSectionState();
}

class _DeleteAccountSectionState extends ConsumerState<DeleteAccountSection> {
  bool _busy = false;
  String? _error;

  Future<void> _delete(AuthMeResponse me) async {
    final ok = await confirmAction(
      context,
      title: 'Delete your account?',
      message:
          'Your account ${me.username}, with its bookmarks and favorites, is deleted for good. '
          'This cannot be undone.',
      action: 'Yes, delete my account',
    );
    if (!ok) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = _client(ref);
    try {
      await client.deleteAccount();
      // The account is gone; this computer forgets its sign-in too.
      await client.logout();
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null) return const SizedBox.shrink();
    final admin = me.role == 'admin';
    return SettingsSection(
      key: const Key('section-delete-account'),
      title: 'Delete account',
      danger: true,
      description: admin
          ? 'Admin accounts cannot be deleted by their owner. Another admin can delete it, or '
                'make it a GM or player first.'
          : 'Deletes your account and its bookmarks and favorites for good.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton(
            key: const Key('delete-account'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: admin || _busy ? null : () => _delete(me),
            child: Text(_busy ? 'Deleting…' : 'Delete my account'),
          ),
          SettingsError(_error),
        ],
      ),
    );
  }
}

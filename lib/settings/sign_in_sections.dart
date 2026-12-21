import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/login_message.dart';
import 'message_editor.dart';
import 'server_settings.dart';
import 'settings_common.dart';

/// Said at the top of Sign-in on a device connected with an API key, which
/// the server never lets change how people sign in.
class SignInKeyNote extends ConsumerWidget {
  const SignInKeyNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(usesApiKeyProvider)) return const SizedBox.shrink();
    return Container(
      key: const Key('sign-in-key-note'),
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GrimoireColors.warning.withValues(alpha: 0.6)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.key_outlined, size: 18, color: GrimoireColors.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'This app is connected to the server with an API key, and only someone signed in '
              'with a password can change how people sign in. These settings are shown as they '
              'are; change them on the web, or sign in here with your password.',
              style: TextStyle(color: GrimoireColors.textDim, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// A section reading the server's settings, retried as one.
Widget _settingsBody(WidgetRef ref, Widget Function(SettingsResponse s) data) => AsyncBody(
  value: ref.watch(serverSettingsProvider),
  onRetry: () => ref.invalidate(serverSettingsProvider),
  data: data,
);

/// Whether anyone can sign in with a username and password. Turning it off
/// leaves single sign-on as the only way in, so it asks first, and can't
/// while single sign-on isn't set up.
class PasswordSignInSection extends ConsumerWidget {
  const PasswordSignInSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    key: const Key('section-password-sign-in'),
    title: 'Password sign-in',
    description:
        'Let people sign in with a username and password. Turned off, nobody can sign in with a '
        'password, admins included.',
    child: _settingsBody(ref, (s) {
      final readOnly = ref.watch(usesApiKeyProvider);
      final blocked = s.passwordAuthEnabled && !s.oidcConfigured;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSwitch(
            setting: 'password_auth_enabled',
            title: 'Allow password sign-in',
            readOnly: readOnly,
            blocked: blocked,
            pinnedNote: (v) =>
                'Set by the ALLOW_PASSWORD_AUTHENTICATION environment variable (now $v).',
            confirm: (next) async =>
                next ||
                await confirmAction(
                  context,
                  title: 'Turn off password sign-in?',
                  message:
                      'Everyone, admins included, will have to sign in with single sign-on. If it '
                      'stops working, set the ALLOW_PASSWORD_AUTHENTICATION environment variable to '
                      'true and restart Grimoire to turn password sign-in back on.\n\n'
                      'This app can\'t sign in with single sign-on yet, so to connect it again '
                      'you\'ll need an API key.',
                  action: 'Turn off password sign-in',
                ),
          ),
          if (blocked && !readOnly && !settingLocked(s, 'password_auth_enabled'))
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Password sign-in can\'t be turned off until single sign-on is set up below - '
                'otherwise nobody could sign in.',
                key: Key('password-needs-oidc'),
                style: TextStyle(fontSize: 13, color: GrimoireColors.textDim),
              ),
            ),
        ],
      );
    }),
  );
}

/// Whether GMs and admins can hand out campaign guest codes.
class GuestCodesSection extends ConsumerWidget {
  const GuestCodesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    key: const Key('section-guest-access'),
    title: 'Guest access',
    description:
        'Let GMs and admins make guest invite codes for their campaigns. A guest gets a '
        'code-only account limited to one campaign.',
    child: _settingsBody(
      ref,
      (s) => ServerSwitch(
        setting: 'guest_access_enabled',
        title: 'Allow guest invite codes',
        readOnly: ref.watch(usesApiKeyProvider),
        pinnedNote: (v) => 'Set by the GUEST_ACCESS_ENABLED environment variable (now $v).',
      ),
    ),
  );
}

/// A message shown above the sign-in form. The switch saves at once; the
/// words have their own Save, and Settings asks before leaving them unsaved.
class LoginMessageSection extends ConsumerStatefulWidget {
  const LoginMessageSection({super.key});

  @override
  ConsumerState<LoginMessageSection> createState() => _LoginMessageSectionState();
}

class _LoginMessageSectionState extends ConsumerState<LoginMessageSection> {
  final _text = TextEditingController();

  /// The Markdown the saved message reads as; null until loaded.
  String? _from;
  String? _fromHtml;
  bool _saving = false;
  String? _error;

  static const _dirtyId = 'login-message';

  @override
  void initState() {
    super.initState();
    ref.listenManual(serverSettingsProvider, (_, next) {
      final html = next.value?.customLoginMessage;
      if (html == null || html == _fromHtml) return;
      final first = _from == null;
      final markdown = messageToMarkdown(html);
      // Taken from the server only while nothing is being written here.
      if (first || _text.text == _from) _text.text = markdown;
      _from = markdown;
      _fromHtml = html;
      if (!first) _mark();
    }, fireImmediately: true);
  }

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _dirty => _from != null && _text.text != _from;

  void _mark() {
    if (!mounted) return;
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, _dirty);
    setState(() {});
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({
      'custom_login_message': markdownToMessage(_text.text),
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null) {
      // As the server keeps it, which may tidy what was written.
      final html = ref.read(serverSettingsProvider).value?.customLoginMessage ?? '';
      _text.text = _from = messageToMarkdown(html);
      _fromHtml = html;
      _mark();
      settingsTell(context, 'Sign-in message saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final readOnly = ref.watch(usesApiKeyProvider);
    return SettingsSection(
      key: const Key('section-login-message'),
      title: 'Sign-in message',
      description:
          'A message above the sign-in form: legal notices, who to ask for an account, or a '
          'welcome.',
      child: _settingsBody(
        ref,
        (s) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServerSwitch(
              setting: 'custom_login_message_enabled',
              title: 'Show a message on the sign-in page',
              readOnly: readOnly,
            ),
            if (s.customLoginMessageEnabled) ...[
              const SizedBox(height: 10),
              MessageEditor(
                controller: _text,
                readOnly: readOnly,
                base: ref.watch(activeClientProvider)?.baseUrl,
                onChanged: _mark,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton(
                    key: const Key('message-save'),
                    onPressed: _dirty && !_saving && !readOnly ? _save : null,
                    child: Text(_saving ? 'Saving…' : 'Save message'),
                  ),
                  const SizedBox(width: 10),
                  if (_dirty)
                    TextButton(
                      key: const Key('message-revert'),
                      onPressed: _saving
                          ? null
                          : () {
                              _text.text = _from!;
                              _mark();
                            },
                      child: const Text('Undo changes'),
                    ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Not saved - $_error',
                    key: const Key('message-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

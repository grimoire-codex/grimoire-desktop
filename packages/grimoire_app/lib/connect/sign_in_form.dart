import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import '../widgets/login_message.dart';

/// Signs [client] in with a password or an API key.
///
/// Single sign-on needs a redirect back into the app, which Grimoire doesn't
/// offer desktop apps yet, so an SSO-only server is signed in to with an API key.
class SignInForm extends StatefulWidget {
  const SignInForm({
    super.key,
    required this.client,
    required this.onSignedIn,
    this.config,
    this.initialUsername,
    this.submitLabel = 'Sign in',
  });

  final GrimoireClient client;

  /// What the server offers; null when it couldn't be read (assume passwords).
  final AuthConfigResponse? config;
  final String? initialUsername;
  final String submitLabel;

  /// Called with the signed-in username once the client holds working credentials.
  final void Function(String username) onSignedIn;

  @override
  State<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<SignInForm> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _password = TextEditingController();
  final _apiKey = TextEditingController();
  late bool _useApiKey = !_passwordsAllowed;
  bool _busy = false;
  String? _error;

  bool get _passwordsAllowed => widget.config?.passwordAuthEnabled ?? true;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final String username;
      if (_useApiKey) {
        final key = _apiKey.text.trim();
        if (key.isEmpty) throw const GrimoireException('Paste an API key');
        widget.client.useApiKey(key);
        try {
          username = (await widget.client.me()).username;
        } on GrimoireException {
          await widget.client.logout(); // don't keep a key that doesn't work
          rethrow;
        }
      } else {
        final user = _username.text.trim();
        if (user.isEmpty || _password.text.isEmpty) {
          throw const GrimoireException('Enter your username and password');
        }
        username = (await widget.client.login(user, _password.text)).user.username;
      }
      if (mounted) widget.onSignedIn(username);
    } on GrimoireException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.isUnauthorized && !_useApiKey
            ? 'Wrong username or password.'
            : e.isUnauthorized
            ? "That API key wasn't accepted."
            : e.isForbidden && _useApiKey
            ? _keyRefused(e)
            : describeError(e),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Why a key that exists is turned away: older servers let no key ask who
  /// is signed in. Anything else, the server explains.
  static String _keyRefused(GrimoireException e) => e.message.contains('for this endpoint')
      ? "This server's version of Grimoire can't sign apps in with an API key. "
            'Update Grimoire on the server, then try again.'
      : e.message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final config = widget.config;
    final message = config != null && config.customLoginMessageEnabled
        ? config.customLoginMessage.trim()
        : '';
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The server keeps it as a little HTML, drawn here as text.
          if (messageHasText(message)) ...[
            LoginMessageView(
              key: const Key('login-message'),
              html: message,
              base: widget.client.baseUrl,
              style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
            ),
            const SizedBox(height: 16),
          ],
          if (!_passwordsAllowed) ...[
            Text(
              "This server signs in with single sign-on, which this app doesn't support "
              "yet. Create an API key in Grimoire's settings (your admin may need to allow it), "
              'let it read and write everything you want to use here, and paste it in.',
              style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
            ),
            const SizedBox(height: 16),
          ],
          if (_useApiKey)
            TextField(
              key: const Key('api-key'),
              controller: _apiKey,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'API key'),
              onSubmitted: (_) => _submit(),
            )
          else ...[
            TextField(
              key: const Key('username'),
              controller: _username,
              autofocus: widget.initialUsername == null,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(labelText: 'Username'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('password'),
              controller: _password,
              autofocus: widget.initialUsername != null,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _submit(),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.submitLabel),
          ),
          if (_passwordsAllowed) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _useApiKey = !_useApiKey;
                      _error = null;
                    }),
              child: Text(_useApiKey ? 'Use a password instead' : 'Use an API key instead'),
            ),
          ],
        ],
      ),
    );
  }
}

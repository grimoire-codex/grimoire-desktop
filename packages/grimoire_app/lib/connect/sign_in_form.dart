import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/oidc_button.dart';
import '../widgets/async_body.dart';
import '../widgets/login_message.dart';
import 'single_sign_on.dart';

/// Signs [client] in with a password, the server's single sign-on or an API key.
///
/// Older servers can't hand a single sign-on to an app; one that offers
/// nothing else is signed in to with an API key.
class SignInForm extends ConsumerStatefulWidget {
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
  ConsumerState<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends ConsumerState<SignInForm> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _password = TextEditingController();
  final _apiKey = TextEditingController();
  late bool _useApiKey = !_passwordsAllowed && !_browserAllowed;
  late final Future<Uint8List?> _icon = _loadIcon();
  bool _busy = false;
  String? _error;

  /// The sign-in going on in the browser.
  SingleSignOn? _inBrowser;

  bool get _passwordsAllowed => widget.config?.passwordAuthEnabled ?? true;

  bool get _browserAllowed =>
      (widget.config?.oidcEnabled ?? false) && (widget.config?.oidcAppSignIn ?? false);

  Future<Uint8List?> _loadIcon() async {
    final url = widget.config?.oidcButtonIconUrl ?? '';
    if (url.isEmpty) return null;
    try {
      return await widget.client.oidcButtonIcon(url);
    } on Exception {
      return null; // The button does without.
    }
  }

  @override
  void dispose() {
    _inBrowser?.cancel();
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

  Future<void> _signInWithBrowser() async {
    final signIn = SingleSignOn(widget.client);
    setState(() {
      _inBrowser = signIn;
      _error = null;
    });
    try {
      final login = await signIn.run(ref.read(signInBrowserProvider));
      if (login != null && mounted) widget.onSignedIn(login.user.username);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Exception {
      // The browser wouldn't open, or this device wouldn't let the app wait for it.
      if (mounted) setState(() => _error = "Couldn't start the sign-in. Try again.");
    } finally {
      if (mounted) setState(() => _inBrowser = null);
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
          if (_inBrowser != null)
            ..._waiting(text)
          else ...[
            if (_browserAllowed) ...[_providerButton(), const SizedBox(height: 16)],
            if (_error != null && !_hasFields) _errorText(text),
            if (_hasFields) ..._fields(text),
            ..._otherWays(),
          ],
        ],
      ),
    );
  }

  /// Whether there is anything to type in: not where the browser does it all.
  bool get _hasFields => _useApiKey || _passwordsAllowed;

  Widget _errorText(TextTheme text) =>
      Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger));

  Widget _providerButton() {
    final config = widget.config!;
    return Center(
      child: FutureBuilder<Uint8List?>(
        future: _icon,
        builder: (context, icon) => OidcButton(
          key: const Key('single-sign-on'),
          label: config.oidcButtonText,
          background: config.oidcButtonBgColor,
          textColor: config.oidcButtonTextColor,
          borderColor: config.oidcButtonBorderColor,
          radius: '${config.oidcButtonRadius ?? ''}',
          icon: icon.data,
          onPressed: _busy ? null : _signInWithBrowser,
        ),
      ),
    );
  }

  List<Widget> _waiting(TextTheme text) => [
    const Center(child: CircularProgressIndicator()),
    const SizedBox(height: 16),
    Text('Finish signing in in your browser.', textAlign: TextAlign.center, style: text.bodyMedium),
    const SizedBox(height: 8),
    TextButton(
      key: const Key('cancel-single-sign-on'),
      onPressed: () => _inBrowser?.cancel(),
      child: const Text('Cancel'),
    ),
  ];

  List<Widget> _fields(TextTheme text) => [
    if (_useApiKey && !_passwordsAllowed) ...[
      Text(
        _browserAllowed
            ? "Create an API key in Grimoire's settings (your admin may need to allow it), "
                  'let it read and write everything you want to use here, and paste it in.'
            : "This server signs in with single sign-on, but can't pass that on to an app: "
                  'Grimoire there may need an update, or its admin has turned it off. Until '
                  "then, create an API key in Grimoire's settings (your admin may need to "
                  'allow it), let it read and write everything you want to use here, and '
                  'paste it in.',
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
    if (_error != null) ...[const SizedBox(height: 12), _errorText(text)],
    const SizedBox(height: 20),
    FilledButton(
      onPressed: _busy ? null : _submit,
      child: _busy
          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(widget.submitLabel),
    ),
  ];

  /// The switch between an API key and the server's own ways in.
  List<Widget> _otherWays() => [
    if (_passwordsAllowed || _browserAllowed) ...[
      const SizedBox(height: 8),
      TextButton(
        key: const Key('switch-api-key'),
        onPressed: _busy
            ? null
            : () => setState(() {
                _useApiKey = !_useApiKey;
                _error = null;
              }),
        child: Text(
          !_useApiKey
              ? 'Use an API key instead'
              : _passwordsAllowed
              ? 'Use a password instead'
              : "Don't use an API key",
        ),
      ),
    ],
  ];
}

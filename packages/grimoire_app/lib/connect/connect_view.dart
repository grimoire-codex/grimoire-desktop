import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';
import '../widgets/async_body.dart';
import 'create_admin_form.dart';
import 'guest_code_form.dart';
import 'sign_in_form.dart';

/// What a server said about itself before we sign in.
class _Probe {
  const _Probe(this.client, this.status, this.config);

  final GrimoireClient client;
  final AuthStatusResponse status;
  final AuthConfigResponse? config;
}

/// Adds a remote server: find it, then sign in (or set it up), then save it.
class ConnectView extends ConsumerStatefulWidget {
  const ConnectView({super.key});

  @override
  ConsumerState<ConnectView> createState() => _ConnectViewState();
}

class _ConnectViewState extends ConsumerState<ConnectView> {
  final _address = TextEditingController();
  _Probe? _probe;
  bool _busy = false;
  String? _error;

  /// Joining with an invite code rather than an account.
  bool _asGuest = false;

  /// The code from a pasted invite link, to fill the code form in.
  String? _inviteCode;

  @override
  void dispose() {
    _address.dispose();
    _probe?.client.close();
    super.dispose();
  }

  Future<void> _find() async {
    final input = _address.text;
    final invite = isGuestInviteLink(input) ? parseGuestInvite(input) : null;
    final Uri url;
    try {
      url = invite?.server ?? normalizeServerUrl(input);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var probe = await _probeAt(url);
      // A bare address gets https; a server on the home network often has only
      // http. Anywhere else, going without is for the person to say.
      final assumed = !input.contains('://') && url.scheme == 'https';
      if (probe == null && assumed && onHomeNetwork(url)) {
        probe = await _probeAt(url.replace(scheme: 'http'));
      }
      if (!mounted) return;
      if (probe == null) {
        setState(
          () => _error = assumed && !onHomeNetwork(url)
              ? "Couldn't reach a Grimoire server at ${url.host} over a secure connection. Check "
                    'the address, or put http:// in front of it if the server has no https.'
              : "Couldn't reach a Grimoire server at ${url.host}. Check the address.",
        );
      } else {
        setState(() {
          _probe = probe;
          _inviteCode = invite?.code;
          _asGuest = invite != null;
        });
      }
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The server's sign-in setup at [url], or null when nothing answered there.
  Future<_Probe?> _probeAt(Uri url) async {
    final client = ref.read(clientFactoryProvider)(url, Credentials.none, null);
    try {
      final status = await client.authStatus();
      AuthConfigResponse? config;
      try {
        config = await client.authConfig();
      } on GrimoireException {
        config = null; // an older server: assume passwords
      }
      return _Probe(client, status, config);
    } on GrimoireException catch (e) {
      client.close();
      if (e.isNetwork && !e.untrusted) return null;
      if (e.isNotFound) {
        throw GrimoireException("${url.host} answered, but it isn't a Grimoire server.");
      }
      rethrow;
    }
  }

  Future<void> _save(String username) async {
    final probe = _probe!;
    final url = probe.client.baseUrl;
    final source = Source(
      id: SourcesController.newId(),
      name: url.host,
      kind: SourceKind.remote,
      baseUrl: url,
      credentials: probe.client.credentials,
      username: username,
    );
    await ref.read(sourcesProvider.notifier).add(source);
    if (mounted) context.go('/library');
  }

  /// Saves the server signed in as a guest, and opens the campaign they joined.
  Future<void> _saveGuest(GuestSignIn guest) async {
    final probe = _probe!;
    final url = probe.client.baseUrl;
    final source = Source(
      id: SourcesController.newId(),
      name: url.host,
      kind: SourceKind.remote,
      baseUrl: url,
      credentials: probe.client.credentials,
      username: guest.name,
      guest: true,
      guestCampaign: guest.campaignId,
    );
    await ref.read(sourcesProvider.notifier).add(source);
    if (!mounted) return;
    final campaign = guest.campaignId;
    context.go(campaign == null ? '/campaigns' : '/campaigns/${Uri.encodeComponent(campaign)}');
  }

  void _back() {
    if (_probe != null) {
      _probe!.client.close();
      setState(() {
        _probe = null;
        _asGuest = false;
        _inviteCode = null;
      });
    } else if (ref.read(sourcesProvider).value?.sources.isNotEmpty ?? false) {
      context.go('/library');
    } else {
      context.go('/welcome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final probe = _probe;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Back'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  probe == null ? 'Connect to a server' : probe.client.baseUrl.host,
                  style: text.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  probe == null
                      ? 'The address of a Grimoire server: your own, or one a friend or your GM runs.'
                      : probe.client.baseUrl.scheme == 'http'
                      ? '${probe.client.baseUrl}\nNot encrypted: others on the same network could '
                            'read what you send, your password included.'
                      : probe.client.baseUrl.toString(),
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                ),
                const SizedBox(height: 24),
                if (probe == null)
                  ..._addressStep(text)
                else if (!probe.status.initialized)
                  CreateAdminForm(
                    client: probe.client,
                    minPasswordLength: probe.status.passwordMinLength,
                    onSignedIn: _save,
                  )
                else
                  ..._signInStep(text, probe),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _signInStep(TextTheme text, _Probe probe) {
    // An older server that couldn't say gets the benefit of the doubt.
    final guestsAllowed = probe.config?.guestAccessEnabled ?? true;
    return [
      if (_asGuest && !guestsAllowed) ...[
        Text(
          "This server has guest access turned off, so an invite code can't be used here. "
          'Ask your GM, or sign in with an account.',
          style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
        ),
        const SizedBox(height: 16),
      ],
      if (_asGuest && guestsAllowed)
        GuestCodeForm(client: probe.client, initialCode: _inviteCode, onSignedIn: _saveGuest)
      else
        SignInForm(client: probe.client, config: probe.config, onSignedIn: _save),
      if (guestsAllowed) ...[
        const SizedBox(height: 8),
        TextButton(
          key: const Key('switch-guest'),
          onPressed: () => setState(() => _asGuest = !_asGuest),
          child: Text(_asGuest ? 'Sign in with an account instead' : 'Have an invite code?'),
        ),
      ],
    ];
  }

  List<Widget> _addressStep(TextTheme text) => [
    TextField(
      key: const Key('server-address'),
      controller: _address,
      autofocus: true,
      enabled: !_busy,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(
        labelText: 'Server address or invite link',
        hintText: 'grimoire.example.com or 192.168.1.20:9481',
      ),
      onSubmitted: (_) => _find(),
    ),
    if (_error != null) ...[
      const SizedBox(height: 12),
      Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
    ],
    const SizedBox(height: 20),
    FilledButton(
      onPressed: _busy ? null : _find,
      child: _busy
          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Text('Continue'),
    ),
  ];
}

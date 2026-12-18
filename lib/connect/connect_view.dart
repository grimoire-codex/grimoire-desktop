import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';
import '../widgets/async_body.dart';
import 'create_admin_form.dart';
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

  @override
  void dispose() {
    _address.dispose();
    _probe?.client.close();
    super.dispose();
  }

  Future<void> _find() async {
    final input = _address.text;
    final Uri url;
    try {
      url = normalizeServerUrl(input);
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
      // A bare address gets https; a server on the home network often has only http.
      if (probe == null && !input.contains('://') && url.scheme == 'https') {
        probe = await _probeAt(url.replace(scheme: 'http'));
      }
      if (!mounted) return;
      if (probe == null) {
        setState(
          () => _error = "Couldn't reach a Grimoire server at ${url.host}. Check the address.",
        );
      } else {
        setState(() => _probe = probe);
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
      if (e.isNetwork) return null;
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

  void _back() {
    if (_probe != null) {
      _probe!.client.close();
      setState(() => _probe = null);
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
                  SignInForm(client: probe.client, config: probe.config, onSignedIn: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _addressStep(TextTheme text) => [
    TextField(
      key: const Key('server-address'),
      controller: _address,
      autofocus: true,
      enabled: !_busy,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(
        labelText: 'Server address',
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

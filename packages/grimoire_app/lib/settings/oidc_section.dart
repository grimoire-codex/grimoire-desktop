import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'oidc_button.dart';
import 'server_settings.dart';
import 'setting_field.dart';
import 'settings_common.dart';

/// Single sign-on through an OpenID Connect provider: the provider and this
/// server's client with it, the sign-in button, which groups give which role,
/// and how a sign-in finds its account. Mirrors the web's OIDCSettingsSection.
class OidcSection extends ConsumerStatefulWidget {
  const OidcSection({super.key});

  @override
  ConsumerState<OidcSection> createState() => _OidcSectionState();
}

class _OidcSectionState extends ConsumerState<OidcSection> {
  /// What each box holds now, typed or loaded, for Autopopulate.
  final _typed = <String, String>{};
  bool _discovering = false;
  String? _discoverError;
  String? _discovered;

  Future<void> _discover(SettingsResponse s) async {
    final issuer = (_typed['oidc_issuer_url'] ?? settingText(s, 'oidc_issuer_url')).trim();
    if (issuer.isEmpty) {
      setState(() => _discoverError = 'Enter the issuer URL first.');
      return;
    }
    setState(() {
      _discovering = true;
      _discoverError = null;
      _discovered = null;
    });
    final client = ref.read(activeClientProvider)!;
    try {
      final doc = await client.discoverOidc(issuer);
      final changes = discoveryChanges(
        doc,
        (k) => _typed[k] ?? settingText(s, k),
        (k) => settingLocked(s, k),
      );
      String? error;
      if (changes.isNotEmpty) {
        // Its values replace what is in those boxes, typed or not: the
        // issuer above all, which sign-ins must match exactly.
        error = await ref.read(serverSettingsProvider.notifier).save(changes, replace: true);
      }
      if (!mounted) return;
      setState(
        () => error != null
            ? _discoverError = 'Not saved - $error'
            : _discovered = changes.isEmpty
                  ? 'Nothing to fill in: every endpoint already has an address.'
                  : 'Filled in ${changes.length} ${changes.length == 1 ? 'field' : 'fields'} from '
                        'the provider.',
      );
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _discoverError = refusal(e));
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  // Keyed, so a group keeps its boxes' state (typed text) when the warning
  // above it comes or goes.
  Widget _group(String title, List<Widget> children) => Padding(
    key: ValueKey('group-$title'),
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w600,
            color: GrimoireColors.accent,
          ),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  Widget _field(
    String key,
    String label, {
    String? hint,
    String? placeholder,
    required bool readOnly,
    Widget? trailing,
  }) => SettingTextField(
    key: ValueKey(key),
    setting: key,
    label: label,
    hint: hint,
    placeholder: placeholder,
    readOnly: readOnly,
    trailing: trailing,
    onChanged: (v) => _typed[key] = v,
  );

  @override
  Widget build(BuildContext context) {
    final readOnly = ref.watch(usesApiKeyProvider);
    return SettingsSection(
      key: const Key('section-oidc'),
      title: 'Single sign-on (OpenID Connect)',
      description:
          'Let people sign in through an identity provider such as Keycloak, Authentik, '
          'Authelia, Auth0 or Okta. This app can\'t sign in that way yet: people using it '
          'connect with a password or an API key.',
      child: AsyncBody(
        value: ref.watch(serverSettingsProvider),
        onRetry: () => ref.invalidate(serverSettingsProvider),
        data: (s) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServerSwitch(
              setting: 'oidc_enabled',
              title: 'Turn on single sign-on',
              subtitle:
                  'Once it is set up, the sign-in page shows a button to sign in through your '
                  'provider.',
              readOnly: readOnly,
              pinnedNote: (v) => 'Set by an environment variable (now $v).',
            ),
            _RedirectUri(uri: s.oidcRedirectUri),
            if (s.oidcEnabled) ...[
              if (!s.oidcConfigured)
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Row(
                    key: Key('oidc-not-configured'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: GrimoireColors.warning),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Single sign-on won\'t work until the issuer URL, client ID and client '
                          'secret are set.',
                          style: TextStyle(color: GrimoireColors.warning),
                        ),
                      ),
                    ],
                  ),
                ),
              _group('Provider', [
                _field(
                  'oidc_issuer_url',
                  'Issuer URL',
                  placeholder: 'https://idp.example.com/realms/main',
                  hint:
                      'Your provider\'s base address. Autopopulate reads the rest from its '
                      'discovery document (.well-known/openid-configuration).',
                  readOnly: readOnly,
                  trailing: FilledButton.tonalIcon(
                    key: const Key('oidc-autopopulate'),
                    onPressed: readOnly || _discovering || settingLocked(s, 'oidc_issuer_url')
                        ? null
                        : () => _discover(s),
                    icon: _discovering
                        ? const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 17),
                    label: Text(_discovering ? 'Fetching…' : 'Autopopulate'),
                  ),
                ),
                if (_discoverError != null || _discovered != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _discoverError ?? _discovered!,
                      key: const Key('oidc-discover-status'),
                      style: TextStyle(
                        fontSize: 13,
                        color: _discoverError != null
                            ? GrimoireColors.danger
                            : GrimoireColors.textDim,
                      ),
                    ),
                  ),
                _field('oidc_token_issuer', 'Token issuer', readOnly: readOnly),
                _field('oidc_authorization_endpoint', 'Authorize URL', readOnly: readOnly),
                _field('oidc_token_endpoint', 'Token URL', readOnly: readOnly),
                _field('oidc_userinfo_endpoint', 'Userinfo URL', readOnly: readOnly),
                _field('oidc_jwks_uri', 'JWKS URL', readOnly: readOnly),
                _field(
                  'oidc_end_session_endpoint',
                  'Logout URL',
                  hint:
                      'Optional. Where people go when they sign out, if your provider supports '
                      'signing out from the app.',
                  readOnly: readOnly,
                ),
                SettingMenu(
                  setting: 'oidc_signing_alg',
                  label: 'Signing algorithm',
                  options: {for (final a in signingAlgs) a: a},
                  fallback: 'RS256',
                  readOnly: readOnly,
                  unknownLabel: (v) => '$v (not supported)',
                  hint:
                      signingAlgs.contains(
                        settingText(s, 'oidc_signing_alg').isEmpty
                            ? 'RS256'
                            : settingText(s, 'oidc_signing_alg'),
                      )
                      ? null
                      : 'This algorithm can\'t check your provider\'s sign-ins, so single sign-on '
                            'fails until you choose one of these - usually RS256.',
                ),
              ]),
              _group('Client', [
                _field('oidc_client_id', 'Client ID', readOnly: readOnly),
                _ClientSecret(readOnly: readOnly),
              ]),
              _group('Sign-in button', [OidcButtonAppearance(readOnly: readOnly)]),
              _group('Roles and permissions', [
                _field(
                  'oidc_groups_claim',
                  'Groups claim',
                  hint:
                      'The claim listing the person\'s groups (often "groups"). When set, roles '
                      'come from the admin, GM and player groups below, highest first, and '
                      'someone in none of them is refused.',
                  readOnly: readOnly,
                ),
                _field('oidc_admin_group', 'Admin group', placeholder: 'admin', readOnly: readOnly),
                _field('oidc_gm_group', 'GM group', placeholder: 'gm', readOnly: readOnly),
                _field(
                  'oidc_player_group',
                  'Player group',
                  placeholder: 'player',
                  hint:
                      'The group that gives each role, matched by its exact name, ignoring case '
                      '(Keycloak\'s "/admin" form of a top-level group counts too). Leave one '
                      'empty for "admin", "gm" or "player".',
                  readOnly: readOnly,
                ),
                _field(
                  'oidc_permissions_claim',
                  'Advanced permissions claim',
                  hint:
                      'The claim holding a permissions object for people who aren\'t admins. It '
                      'can say {viewNSFW: true or false}. Missing entirely, the sign-in is '
                      'refused; a missing key counts as false.',
                  readOnly: readOnly,
                ),
              ]),
              _group('Behaviour', [
                SettingMenu(
                  setting: 'oidc_match_by',
                  label: 'Match existing accounts by',
                  options: matchByOptions,
                  fallback: 'none',
                  readOnly: readOnly,
                  hint:
                      'On someone\'s first sign-in, link the account here with the same email or '
                      'username; later sign-ins match the provider\'s own id. Matching by '
                      'username never links an admin, and is only safe where people can\'t pick '
                      'their own username at the provider.',
                ),
                ServerSwitch(
                  setting: 'oidc_auto_launch',
                  title: 'Go straight to the provider',
                  subtitle:
                      'The sign-in page sends people to the provider at once. Add ?autoLaunch=0 '
                      'to its address to stop it.',
                  readOnly: readOnly,
                  pinnedNote: (v) => 'Set by an environment variable (now $v).',
                ),
                ServerSwitch(
                  setting: 'oidc_auto_register',
                  title: 'Make accounts for new people',
                  subtitle:
                      'Someone signing in for the first time gets an account here. Without '
                      'this, they need one already.',
                  readOnly: readOnly,
                  pinnedNote: (v) => 'Set by an environment variable (now $v).',
                ),
                _LinkActions(readOnly: readOnly),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// The address to register with the provider, to copy.
class _RedirectUri extends StatelessWidget {
  const _RedirectUri({required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Redirect URI (register this with your identity provider)',
          style: TextStyle(fontSize: 13, color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                uri,
                key: const Key('oidc-redirect-uri'),
                style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
              ),
            ),
            IconButton(
              key: const Key('oidc-copy-redirect'),
              tooltip: 'Copy',
              onPressed: () => copyText(context, uri, what: 'Redirect URI copied.'),
              icon: const Icon(Icons.copy, size: 17),
            ),
          ],
        ),
        const Text(
          'Set BASE_URL to your public address so this shows your real host. The path is fixed.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
      ],
    ),
  );
}

/// The client secret: never shown back, only its length. A new one saves on
/// its own Save; one already set can be cleared.
class _ClientSecret extends ConsumerStatefulWidget {
  const _ClientSecret({required this.readOnly});

  final bool readOnly;

  @override
  ConsumerState<_ClientSecret> createState() => _ClientSecretState();
}

class _ClientSecretState extends ConsumerState<_ClientSecret> {
  final _secret = TextEditingController();
  bool _show = false;
  bool _busy = false;
  bool _saved = false;
  String? _error;

  static const _dirtyId = 'oidc-secret';

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  Future<void> _send(String value) async {
    setState(() {
      _busy = true;
      _saved = false;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({
      'oidc_client_secret': value,
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _saved = error == null;
      if (error == null) _secret.clear();
    });
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, _secret.text.isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(serverSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final pinned = settingLocked(s, 'oidc_client_secret');
    final off = pinned || widget.readOnly || _busy;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Client secret',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              if (pinned) ...[const SizedBox(width: 8), const PinnedTag()],
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox.square(
                  dimension: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (_saved)
                const SavedMark(),
            ],
          ),
          const SizedBox(height: 6),
          if (s.oidcClientSecretSet && !pinned)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      key: const Key('oidc-secret-set'),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: GrimoireColors.bgDeep,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: GrimoireColors.border),
                      ),
                      child: Semantics(
                        label: 'A secret is set',
                        child: ExcludeSemantics(
                          child: Text(
                            '•' * s.oidcClientSecretLength.clamp(1, 40),
                            style: const TextStyle(color: GrimoireColors.textMuted),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('oidc-secret-clear'),
                    onPressed: off
                        ? null
                        : () async {
                            if (await confirmAction(
                              context,
                              title: 'Clear the client secret?',
                              message: 'Single sign-on stops working until a new secret is saved.',
                              action: 'Clear secret',
                            )) {
                              await _send(clearSecret);
                            }
                          },
                    child: const Text('Clear', style: TextStyle(color: GrimoireColors.danger)),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('oidc-secret'),
                  controller: _secret,
                  enabled: !pinned && !widget.readOnly,
                  obscureText: !_show,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: s.oidcClientSecretSet
                        ? 'Paste a new secret to replace it'
                        : 'Paste the secret to set it',
                    suffixIcon: IconButton(
                      tooltip: _show ? 'Hide' : 'Show',
                      onPressed: () => setState(() => _show = !_show),
                      icon: Icon(_show ? Icons.visibility_off : Icons.visibility, size: 18),
                    ),
                  ),
                  onChanged: (v) {
                    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, v.isNotEmpty);
                    setState(() {});
                  },
                  onSubmitted: (v) {
                    if (v.isNotEmpty && !off) _send(v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('oidc-secret-save'),
                onPressed: off || _secret.text.isEmpty ? null : () => _send(_secret.text),
                child: const Text('Save'),
              ),
            ],
          ),
          SettingsError(_error == null ? null : 'Not saved - $_error'),
        ],
      ),
    );
  }
}

/// What becomes of accounts linked through another provider after a change
/// of provider: until one is chosen, such a sign-in that matches nothing
/// else is refused.
class _LinkActions extends ConsumerStatefulWidget {
  const _LinkActions({required this.readOnly});

  final bool readOnly;

  @override
  ConsumerState<_LinkActions> createState() => _LinkActionsState();
}

class _LinkActionsState extends ConsumerState<_LinkActions> {
  String? _busy;
  String? _status;
  String? _error;

  Future<void> _run({
    required String id,
    required String question,
    required Future<int> Function(GrimoireClient c) action,
    required String Function(int n) done,
  }) async {
    if (!await confirmAction(
      context,
      title: 'Sign-in links',
      message: question,
      action: 'Go ahead',
      danger: false,
    )) {
      return;
    }
    setState(() {
      _busy = id;
      _status = null;
      _error = null;
    });
    try {
      final n = await action(ref.read(activeClientProvider)!);
      if (mounted) setState(() => _status = done(n));
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = refusal(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _action(String id, String label, String hint, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton(
          key: Key('oidc-$id-links'),
          onPressed: widget.readOnly || _busy != null ? null : onPressed,
          child: Text(_busy == id ? 'Working…' : label),
        ),
        const SizedBox(height: 4),
        Text(hint, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Sign-in links after a change of provider',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        const Text(
          'Accounts stay linked to the provider they first signed in through. A sign-in linked '
          'through a different one, that nothing else matches, is refused until you choose one '
          'of these.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted, height: 1.4),
        ),
        const SizedBox(height: 10),
        _action(
          'keep',
          'Keep sign-in links',
          'The same provider at a new address: save the new address first, then keep everyone\'s '
              'link for it before people sign in.',
          () => _run(
            id: 'keep',
            question:
                'Link every account linked to a sign-in provider to the one set up now? Only do '
                'this if it is the same provider at a new address and its new settings are saved.',
            action: (c) => c.keepOidcLinks(),
            done: (n) => n == 1
                ? '1 sign-in link now uses the current provider.'
                : '$n sign-in links now use the current provider.',
          ),
        ),
        _action(
          'forget',
          'Forget links from other providers',
          'A different provider: clear the links made through any other, so those accounts are '
              'matched by email or username, or made, afresh.',
          () => _run(
            id: 'forget',
            question:
                'Clear the sign-in link of every account linked through a provider other than the '
                'one set up now? Those people sign in again through the new provider.',
            action: (c) => c.forgetOidcLinks(),
            done: (n) => n == 1
                ? '1 sign-in link from another provider forgotten.'
                : '$n sign-in links from other providers forgotten.',
          ),
        ),
        if (_status != null)
          Text(
            _status!,
            key: const Key('oidc-links-status'),
            style: const TextStyle(color: GrimoireColors.textDim),
          ),
        SettingsError(_error),
      ],
    ),
  );
}

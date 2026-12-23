import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/app_host.dart';
import '../app/theme.dart';
import '../connect/guest_code_form.dart';
import '../connect/sign_in_form.dart';
import '../offline/disk_cache.dart';
import '../offline/offline_items.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../sources/sources_controller.dart';

/// Shown in place of a library whose session has ended (expired, revoked or signed out).
///
/// Signs in through the source's own client, so the new tokens go straight
/// to every screen already reading through it.
class SignInAgain extends ConsumerStatefulWidget {
  const SignInAgain({super.key, required this.source});

  final Source source;

  @override
  ConsumerState<SignInAgain> createState() => _SignInAgainState();
}

class _SignInAgainState extends ConsumerState<SignInAgain> {
  late final Future<AuthConfigResponse?> _config = _loadConfig();

  /// A guest signs in again with a code, unless they switch to an account.
  late bool _asGuest = widget.source.guest;

  Future<AuthConfigResponse?> _loadConfig() async {
    try {
      return await ref.read(clientForSourceProvider(widget.source.id)).authConfig();
    } on GrimoireException {
      return null;
    }
  }

  /// Keeps the sign-in. Someone else's downloads and pictures go first: they
  /// may be of things this person isn't let see.
  Future<void> _signedIn(
    GrimoireClient client,
    String username, {
    required bool guest,
    String? campaign,
  }) async {
    final Source(:id, username: before) = widget.source;
    // A guest's name is only a nickname, so their campaign has to match too.
    final same =
        before?.toLowerCase() == username.toLowerCase() &&
        guest == widget.source.guest &&
        campaign == widget.source.guestCampaign;
    if (before != null && !same) {
      final kept = ref.read(offlineItemsProvider).values.any((i) => i.sourceId == id);
      unawaited(ref.read(offlineItemsProvider.notifier).removeAll(id));
      unawaited(ref.read(diskCacheProvider).forget(id));
      if (kept) {
        final device = ref.read(appHostProvider).device;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Removed $before's downloads from this $device.")));
      }
    }
    await ref
        .read(sourcesProvider.notifier)
        .updateCredentials(
          id,
          client.credentials,
          username: username,
          guest: guest,
          guestCampaign: campaign,
        );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final client = ref.watch(clientForSourceProvider(widget.source.id));
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: FutureBuilder<AuthConfigResponse?>(
            future: _config,
            builder: (context, snapshot) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Sign in to ${widget.source.name}', style: text.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  widget.source.baseUrl.toString(),
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                ),
                const SizedBox(height: 24),
                if (snapshot.connectionState != ConnectionState.done)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_asGuest)
                    GuestCodeForm(
                      client: client,
                      onSignedIn: (guest) =>
                          _signedIn(client, guest.name, guest: true, campaign: guest.campaignId),
                    )
                  else
                    SignInForm(
                      client: client,
                      config: snapshot.data,
                      initialUsername: widget.source.guest ? null : widget.source.username,
                      onSignedIn: (username) => _signedIn(client, username, guest: false),
                    ),
                  if (widget.source.guest || (snapshot.data?.guestAccessEnabled ?? false)) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('switch-guest'),
                      onPressed: () => setState(() => _asGuest = !_asGuest),
                      child: Text(
                        _asGuest ? 'Sign in with an account instead' : 'Have an invite code?',
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

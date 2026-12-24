import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';

/// Who signed in with an invite code, and the campaign the code is for.
typedef GuestSignIn = ({String name, String? campaignId});

/// Signs [client] in with a campaign guest's invite code.
///
/// Takes the code itself or the whole invite link the GM sent; a link for
/// another server is turned away rather than sent here. A league's code signs
/// out again: the desktop app has no leagues yet.
class GuestCodeForm extends StatefulWidget {
  const GuestCodeForm({
    super.key,
    required this.client,
    required this.onSignedIn,
    this.initialCode,
  });

  final GrimoireClient client;
  final String? initialCode;
  final void Function(GuestSignIn guest) onSignedIn;

  @override
  State<GuestCodeForm> createState() => _GuestCodeFormState();
}

class _GuestCodeFormState extends State<GuestCodeForm> {
  late final _code = TextEditingController(text: widget.initialCode);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final invite = parseGuestInvite(_code.text);
    if (invite == null) {
      setState(() => _error = 'Enter the invite code from your GM.');
      return;
    }
    final server = invite.server;
    if (server != null && server != widget.client.baseUrl) {
      setState(
        () => _error =
            'That invite is for ${server.host}, not ${widget.client.baseUrl.host}. '
            'Go back and connect to ${server.host} instead.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final login = await widget.client.guestLogin(invite.code);
      if (login.user.guestScope == wargameGuestScope) {
        await widget.client.logout();
        throw const GrimoireException(
          "That code is for a league. This app doesn't have leagues yet, "
          'so open the invite in your browser.',
        );
      }
      final nickname = (login.user.displayName ?? '').trim();
      if (mounted) {
        widget.onSignedIn((
          name: nickname.isEmpty ? 'Guest' : nickname,
          campaignId: login.campaignId,
        ));
      }
    } on GrimoireException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.isUnauthorized
            ? "That code wasn't accepted. Check it with your GM: they may have made a new one."
            : e.isForbidden
            ? 'Guest access is turned off on this server.'
            : e.statusCode == 429
            ? 'Too many tries. Wait a minute, then try again.'
            : describeError(e),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Your GM sent you an invite to their campaign. Paste the code, or the whole link.',
          style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('guest-code'),
          controller: _code,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Invite code'),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('guest-join'),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Join as a guest'),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';

/// Creates the first admin on a server nobody has set up yet, and signs in as them.
class CreateAdminForm extends StatefulWidget {
  const CreateAdminForm({
    super.key,
    required this.client,
    required this.minPasswordLength,
    required this.onSignedIn,
  });

  final GrimoireClient client;
  final int minPasswordLength;
  final void Function(String username) onSignedIn;

  @override
  State<CreateAdminForm> createState() => _CreateAdminFormState();
}

class _CreateAdminFormState extends State<CreateAdminForm> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final problem = username.isEmpty
        ? 'Choose a username'
        : _password.text.length < widget.minPasswordLength
        ? 'Use at least ${widget.minPasswordLength} characters for the password'
        : _password.text != _confirm.text
        ? "The passwords don't match"
        : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final login = await widget.client.setup(username, _password.text);
      if (mounted) widget.onSignedIn(login.user.username);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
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
          'Nobody has set up this server yet. Create its admin account to start.',
          style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('admin-username'),
          controller: _username,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Admin username'),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('admin-password'),
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('admin-confirm'),
          controller: _confirm,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Confirm password'),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('Create admin and sign in'),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'people_providers.dart';
import 'settings_common.dart';

DropdownButtonFormField<String> _rolePicker(
  String value,
  ValueChanged<String> onChanged, {
  Key key = const Key('role-picker'),
}) => DropdownButtonFormField<String>(
  key: key,
  initialValue: value,
  decoration: const InputDecoration(labelText: 'Role'),
  items: [for (final r in accountRoles) DropdownMenuItem(value: r, child: Text(roleLabel(r)))],
  onChanged: (v) => onChanged(v ?? value),
);

/// A new account: name, password where this server uses them, role, email
/// and permissions. Pops the [UserOut] the server made. Mirrors the web's
/// `AddUserForm`.
class AddUserDialog extends ConsumerStatefulWidget {
  const AddUserDialog({super.key, required this.passwords, required this.minLength});

  final bool passwords;
  final int minLength;

  @override
  ConsumerState<AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends ConsumerState<AddUserDialog> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _email = TextEditingController();
  var _role = 'player';
  var _campaigns = true;
  // Off at first: an admin grants keys deliberately, one person at a time.
  var _apiKeys = false;
  var _explicit = true;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _username.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Give the account a username.');
    if (widget.passwords && _password.text.length < widget.minLength) {
      return setState(() => _error = 'Password must be at least ${widget.minLength} characters.');
    }
    final keysOn = ref.read(uiSettingsProvider).value?.apiKeysEnabled ?? false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final email = _email.text.trim();
      final user = await ref
          .read(activeClientProvider)!
          .createUser(
            UserCreate(
              username: name,
              role: _role,
              password: widget.passwords ? _password.text : null,
              email: email.isEmpty ? null : email,
              campaignAccess: _campaigns,
              allowExplicit: _explicit,
              apiKeysEnabled: keysOn ? _apiKeys : null,
            ),
          );
      if (mounted) Navigator.pop(context, user);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keysOn = ref.watch(uiSettingsProvider).value?.apiKeysEnabled ?? false;
    return AlertDialog(
      key: const Key('add-user-dialog'),
      title: const Text('Add user'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('new-username'),
                controller: _username,
                autofocus: true,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              if (widget.passwords) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('new-password'),
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least ${widget.minLength} characters',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _rolePicker(_role, (v) => setState(() => _role = v)),
              const SizedBox(height: 12),
              TextField(
                key: const Key('new-email'),
                controller: _email,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email (optional)'),
              ),
              const SizedBox(height: 16),
              const Text('Permissions', style: TextStyle(fontWeight: FontWeight.w600)),
              CheckboxListTile(
                key: const Key('new-campaigns'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _campaigns,
                title: const Text('Campaigns'),
                subtitle: const Text('Create, join and manage campaigns'),
                onChanged: (v) => setState(() => _campaigns = v ?? false),
              ),
              if (keysOn)
                CheckboxListTile(
                  key: const Key('new-api-keys'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _apiKeys || _role == 'admin',
                  title: const Text('API keys'),
                  subtitle: Text(
                    _role == 'admin' ? 'Admins can always use API keys' : 'Create and use API keys',
                  ),
                  onChanged: _role == 'admin' ? null : (v) => setState(() => _apiKeys = v ?? false),
                ),
              CheckboxListTile(
                key: const Key('new-explicit'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _explicit,
                title: const Text('Explicit'),
                subtitle: const Text('See explicit content'),
                onChanged: (v) => setState(() => _explicit = v ?? false),
              ),
              SettingsError(_error),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('add-user-save'),
          onPressed: _busy ? null : _create,
          child: Text(_busy ? 'Creating…' : 'Create user'),
        ),
      ],
    );
  }
}

/// Makes a guest a permanent account: a username, a password where this
/// server uses them, and a role. Pops the new [UserOut].
class ConvertGuestDialog extends ConsumerStatefulWidget {
  const ConvertGuestDialog({
    super.key,
    required this.guest,
    required this.passwords,
    required this.minLength,
  });

  final GuestAccountOut guest;
  final bool passwords;
  final int minLength;

  @override
  ConsumerState<ConvertGuestDialog> createState() => _ConvertGuestDialogState();
}

class _ConvertGuestDialogState extends ConsumerState<ConvertGuestDialog> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  var _role = 'player';
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _convert() async {
    final name = _username.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Give the account a username.');
    if (widget.passwords && _password.text.length < widget.minLength) {
      return setState(() => _error = 'Password must be at least ${widget.minLength} characters.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await ref
          .read(activeClientProvider)!
          .convertGuest(
            widget.guest.id,
            GuestConvert(
              username: name,
              role: _role,
              password: widget.passwords ? _password.text : null,
            ),
          );
      if (mounted) Navigator.pop(context, user);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('convert-dialog'),
    title: Text('Convert ${guestAccountName(widget.guest)}'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'They get a permanent account and keep their campaign, notes and characters. '
            'Their guest code stops working.',
            style: TextStyle(color: GrimoireColors.textMuted),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('convert-username'),
            controller: _username,
            autofocus: true,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          if (widget.passwords) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('convert-password'),
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Password',
                helperText: 'At least ${widget.minLength} characters',
              ),
            ),
          ],
          const SizedBox(height: 12),
          _rolePicker(_role, (v) => setState(() => _role = v), key: const Key('convert-role')),
          SettingsError(_error),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('convert-save'),
        onPressed: _busy ? null : _convert,
        child: Text(_busy ? 'Converting…' : 'Convert'),
      ),
    ],
  );
}

/// One thing a GM can be granted past: its id and name.
typedef GrantOption = ({String id, String name});

/// Picks an admin-only system ([books] false) or book to let a GM see. Pops
/// the [GrantOption].
class GrantPickerDialog extends ConsumerStatefulWidget {
  const GrantPickerDialog({super.key, required this.books});

  final bool books;

  @override
  ConsumerState<GrantPickerDialog> createState() => _GrantPickerDialogState();
}

class _GrantPickerDialogState extends ConsumerState<GrantPickerDialog> {
  String _query = '';
  GrantOption? _picked;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GrantOption>> options = widget.books
        ? ref
              .watch(restrictedBooksProvider)
              .whenData((books) => [for (final b in books) (id: b.id, name: b.title)])
        : ref
              .watch(restrictedSystemsProvider)
              .whenData((systems) => [for (final s in systems) (id: s.id, name: s.name)]);
    final what = widget.books ? 'book' : 'system';
    return AlertDialog(
      key: const Key('grant-dialog'),
      title: Text('Grant a $what'),
      content: SizedBox(
        width: 520,
        height: 440,
        child: AsyncBody<List<GrantOption>>(
          value: options,
          onRetry: () =>
              ref.invalidate(widget.books ? restrictedBooksProvider : restrictedSystemsProvider),
          data: (all) {
            if (all.isEmpty) {
              return Center(
                child: Text(
                  'No ${what}s are kept to admins, so there is nothing to grant.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GrimoireColors.textMuted),
                ),
              );
            }
            final q = _query.toLowerCase();
            final shown = [
              for (final o in all)
                if (o.name.toLowerCase().contains(q)) o,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GMs already see what is kept to GMs and admins, so only the ${what}s '
                  'kept to admins are listed.',
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('grant-search'),
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Find an admin-only $what',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: shown.isEmpty
                      ? const Center(
                          child: Text(
                            'Nothing matches.',
                            style: TextStyle(color: GrimoireColors.textMuted),
                          ),
                        )
                      : Material(
                          color: Colors.transparent,
                          child: ListView(
                            children: [
                              for (final o in shown)
                                ListTile(
                                  key: Key('grant-option-${o.id}'),
                                  dense: true,
                                  selected: o.id == _picked?.id,
                                  selectedTileColor: GrimoireColors.cardHover,
                                  title: Text(o.name),
                                  onTap: () => setState(() => _picked = o),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('grant-save'),
          onPressed: _picked == null ? null : () => Navigator.pop(context, _picked),
          child: const Text('Grant'),
        ),
      ],
    );
  }
}

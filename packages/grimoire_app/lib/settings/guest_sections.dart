import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'people_dialogs.dart';
import 'people_providers.dart';
import 'people_sections.dart';
import 'settings_common.dart';

/// The code-only accounts GMs invited, to convert, merge or delete. Guests
/// are never in the users list, so this is where an admin finds them. Merging
/// exists because one person invited to several campaigns gets a guest
/// account for each. Mirrors the web's `GuestsSection`.
class GuestsSection extends ConsumerStatefulWidget {
  const GuestsSection({super.key});

  @override
  ConsumerState<GuestsSection> createState() => _GuestsSectionState();
}

class _GuestsSectionState extends ConsumerState<GuestsSection> {
  final _selected = <String>{};
  String? _target;
  var _busy = false;

  void _forget(Iterable<String> ids) {
    _selected.removeAll(ids);
    if (ids.contains(_target)) _target = null;
  }

  Future<void> _convert(GuestAccountOut guest) async {
    final rules = await passwordRules(ref);
    if (!mounted) return;
    final user = await showDialog<UserOut>(
      context: context,
      builder: (_) =>
          ConvertGuestDialog(guest: guest, passwords: rules.enabled, minLength: rules.minLength),
    );
    if (user == null || !mounted) return;
    setState(() => _forget([guest.id]));
    ref.read(guestAccountsProvider.notifier).removed([guest.id]);
    ref.read(usersProvider.notifier).added(user);
    settingsTell(
      context,
      '${guestAccountName(guest)} is now ${user.username}, a permanent account.',
    );
  }

  Future<void> _delete(GuestAccountOut guest) async {
    final name = guestAccountName(guest);
    if (!await confirmAction(
      context,
      title: 'Delete $name?',
      message: 'Their guest account is deleted for good, and their contributions with it.',
      action: 'Delete guest',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(activeClientProvider)!.deleteUser(guest.id);
      ref.read(guestAccountsProvider.notifier).removed([guest.id]);
      if (mounted) {
        setState(() => _forget([guest.id]));
        settingsTell(context, 'Deleted $name.');
      }
    } on GrimoireException catch (e) {
      if (mounted) settingsTell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _merge(String targetName) async {
    final target = _target;
    final sources = mergeSources(_selected, target);
    if (target == null || sources.isEmpty) return;
    final one = sources.length == 1;
    if (!await confirmAction(
      context,
      title: 'Merge into $targetName?',
      message:
          "${one ? "This guest's" : "These ${sources.length} guests'"} campaigns, notes and "
          'characters move to $targetName, and the guest '
          '${one ? 'account is' : 'accounts are'} deleted.',
      action: 'Merge',
      danger: false,
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(activeClientProvider)!.mergeGuests(target, sources);
      ref.read(guestAccountsProvider.notifier).removed(sources);
      if (mounted) {
        setState(() {
          _selected.clear();
          _target = null;
        });
        settingsTell(
          context,
          'Merged ${one ? 'a guest account' : '${sources.length} guest accounts'} into $targetName.',
        );
      }
    } on GrimoireException catch (e) {
      if (mounted) settingsTell(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: 'Guests',
    description:
        'Code-only accounts GMs invited to their campaigns. Convert, merge or remove them.',
    child: AsyncBody<List<GuestAccountOut>>(
      value: ref.watch(guestAccountsProvider),
      onRetry: () => ref.invalidate(guestAccountsProvider),
      data: (guests) {
        if (guests.isEmpty) {
          return const Text('No guests yet.', style: TextStyle(color: GrimoireColors.textMuted));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_selected.isNotEmpty) _mergeBar(guests),
            const _Header(),
            for (final g in guests) _row(g),
          ],
        );
      },
    ),
  );

  Widget _mergeBar(List<GuestAccountOut> guests) {
    final users = ref.watch(usersProvider).value ?? const <UserOut>[];
    final targets = mergeTargets(guests, _selected, users);
    final names = {
      for (final g in targets.guests) g.id: guestAccountName(g),
      for (final u in targets.users) u.id: u.displayName ?? u.username,
    };
    final target = names.containsKey(_target) ? _target : null;
    DropdownMenuItem<String> group(String label) => DropdownMenuItem(
      enabled: false,
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(fontSize: 11, letterSpacing: 0.8, color: GrimoireColors.textMuted),
      ),
    );
    return Container(
      key: const Key('merge-bar'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: GrimoireColors.bgDeep,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(
            _selected.length == 1
                ? 'Merge this account into:'
                : 'Merge ${_selected.length} selected accounts into:',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String>(
              key: const Key('merge-target'),
              value: target,
              isExpanded: true,
              hint: const Text('Choose the account to keep'),
              items: [
                if (targets.guests.isNotEmpty) ...[
                  group('Guest accounts'),
                  for (final g in targets.guests)
                    DropdownMenuItem(
                      value: g.id,
                      child: Text(
                        [guestAccountName(g), ?guestPlace(g)].join(' — '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                if (targets.users.isNotEmpty) ...[
                  group('Existing users'),
                  for (final u in targets.users)
                    DropdownMenuItem(value: u.id, child: Text(names[u.id]!)),
                ],
              ],
              onChanged: (v) => setState(() => _target = v),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            key: const Key('merge'),
            onPressed: target == null || _busy ? null : () => _merge(names[target]!),
            child: const Text('Merge'),
          ),
        ],
      ),
    );
  }

  Widget _row(GuestAccountOut g) {
    const dim = TextStyle(color: GrimoireColors.textMuted);
    final name = guestAccountName(g);
    return Container(
      key: Key('guest-${g.id}'),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: GrimoireColors.border)),
      ),
      child: Row(
        children: [
          Checkbox(
            key: Key('select-guest-${g.id}'),
            value: _selected.contains(g.id),
            onChanged: (on) => setState(() {
              on == true ? _selected.add(g.id) : _forget([g.id]);
            }),
          ),
          Expanded(flex: 3, child: Text(g.displayName ?? '—', overflow: TextOverflow.ellipsis)),
          Expanded(
            flex: 3,
            child: Text(
              guestPlace(g) ?? '—',
              overflow: TextOverflow.ellipsis,
              style: guestPlace(g) == null ? dim : null,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              g.invitedBy ?? '—',
              overflow: TextOverflow.ellipsis,
              style: g.invitedBy == null ? dim : null,
            ),
          ),
          TextButton.icon(
            key: Key('convert-guest-${g.id}'),
            onPressed: _busy ? null : () => _convert(g),
            icon: const Icon(Icons.how_to_reg_outlined, size: 16),
            label: const Text('Convert'),
          ),
          IconButton(
            key: Key('delete-guest-${g.id}'),
            tooltip: 'Delete $name',
            color: GrimoireColors.danger,
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: _busy ? null : () => _delete(g),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 11, letterSpacing: 0.8, color: GrimoireColors.textMuted);
    return const Padding(
      padding: EdgeInsets.only(left: 48, bottom: 6, right: 140),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('NAME', style: style)),
          Expanded(flex: 3, child: Text('CAMPAIGN OR LEAGUE', style: style)),
          Expanded(flex: 2, child: Text('INVITED BY', style: style)),
        ],
      ),
    );
  }
}

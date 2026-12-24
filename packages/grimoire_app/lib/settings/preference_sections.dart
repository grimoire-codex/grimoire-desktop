import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'settings_common.dart';
import 'stats_picker.dart';

/// Whether explicit content is shown: tokens, books and the rest marked so.
class ExplicitSection extends ConsumerStatefulWidget {
  const ExplicitSection({super.key});

  @override
  ConsumerState<ExplicitSection> createState() => _ExplicitSectionState();
}

class _ExplicitSectionState extends ConsumerState<ExplicitSection> {
  bool _busy = false;
  String? _error;

  Future<void> _set(bool allow) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(activeClientProvider)!
          .updatePreferences(PreferencesUpdate(allowExplicit: allow));
      ref.invalidate(currentUserProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null) return const SizedBox.shrink();
    // An admin turned it off for this account: it can't be turned back on.
    final locked = !me.allowExplicit && me.explicitLocked == true;
    return SettingsSection(
      key: const Key('section-explicit'),
      title: 'Content',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const Key('explicit-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Show explicit content'),
            subtitle: Text(
              locked
                  ? 'An admin has turned this off for your account.'
                  : 'Tokens, books and other items marked explicit are hidden while this is off.',
            ),
            value: me.allowExplicit,
            onChanged: _busy || locked ? null : _set,
          ),
          SettingsError(_error),
        ],
      ),
    );
  }
}

/// The stats Grimoire's web sidebar shows this user: their own, or the
/// admin's default.
class SidebarStatsSection extends ConsumerStatefulWidget {
  const SidebarStatsSection({super.key});

  @override
  ConsumerState<SidebarStatsSection> createState() => _SidebarStatsSectionState();
}

class _SidebarStatsSectionState extends ConsumerState<SidebarStatsSection> {
  List<String>? _chosen;
  List<String>? _from;
  bool _saving = false;
  String? _error;

  void _set(List<String> next) {
    setState(() => _chosen = next);
    ref.read(settingsDirtyProvider.notifier).mark('sidebar-stats', !sameStats(next, _from!));
  }

  Future<void> _run(Future<PreferencesResponse> Function(GrimoireClient c) action) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await action(ref.read(activeClientProvider)!);
      ref.read(settingsDirtyProvider.notifier).mark('sidebar-stats', false);
      ref.invalidate(currentUserProvider);
      setState(() => _chosen = _from = null);
      if (mounted) settingsTell(context, 'Saved.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final ui = ref.watch(uiSettingsProvider);
    return SettingsSection(
      key: const Key('section-sidebar-stats'),
      title: 'Sidebar stats',
      description:
          'The library counts shown at the foot of your sidebar in Grimoire\'s web app. Tick up '
          'to $maxSidebarStats, and order them with the arrows.',
      child: AsyncBody(
        value: ui,
        onRetry: () => ref.invalidate(uiSettingsProvider),
        data: (settings) {
          final own = me?.sidebarStats;
          final saved = own ?? settings.sidebarStats ?? const <String>[];
          _from ??= [...saved];
          final chosen = _chosen ?? _from!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                own == null
                    ? 'These are the default stats your admin chose. Change them to make the '
                          'sidebar your own.'
                    : 'You chose these stats. Use the default to go back to the ones your admin '
                          'set.',
                key: const Key('stats-whose'),
                style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
              ),
              const SizedBox(height: 10),
              StatsPicker(value: chosen, onChanged: _set),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: const Key('stats-save'),
                    onPressed: _saving || sameStats(chosen, _from!)
                        ? null
                        : () => _run(
                            (c) => c.updatePreferences(PreferencesUpdate(sidebarStats: chosen)),
                          ),
                    child: const Text('Save'),
                  ),
                  TextButton(
                    key: const Key('stats-default'),
                    onPressed: _saving || own == null
                        ? null
                        : () => _run((c) => c.useDefaultSidebarStats()),
                    child: const Text('Use the default'),
                  ),
                ],
              ),
              SettingsError(_error),
            ],
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import 'settings_common.dart';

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
    ref.read(settingsDirtyProvider.notifier).mark('sidebar-stats', !_same(next, _from!));
  }

  static List<String> _moved(List<String> list, int from, int to) {
    final next = [...list];
    next.insert(to, next.removeAt(from));
    return next;
  }

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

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
          final full = chosen.length >= maxSidebarStats;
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
              Text(
                '${chosen.length} of $maxSidebarStats chosen',
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
              for (final (i, id) in chosen.indexed)
                Row(
                  key: Key('stat-chosen-$id'),
                  children: [
                    Expanded(child: Text('${i + 1}. ${statLabel(id)}')),
                    IconButton(
                      key: Key('stat-up-$id'),
                      tooltip: 'Move ${statLabel(id)} up',
                      onPressed: i == 0 ? null : () => _set(_moved(chosen, i, i - 1)),
                      icon: const Icon(Icons.arrow_upward, size: 16),
                    ),
                    IconButton(
                      key: Key('stat-down-$id'),
                      tooltip: 'Move ${statLabel(id)} down',
                      onPressed: i == chosen.length - 1
                          ? null
                          : () => _set(_moved(chosen, i, i + 1)),
                      icon: const Icon(Icons.arrow_downward, size: 16),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  for (final g in sidebarStatGroups)
                    SizedBox(
                      width: 210,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            g.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: GrimoireColors.textDim,
                            ),
                          ),
                          for (final e in g.stats.entries)
                            CheckboxListTile(
                              key: Key('stat-${e.key}'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(e.value),
                              value: chosen.contains(e.key),
                              onChanged: !chosen.contains(e.key) && full
                                  ? null
                                  : (on) => _set(
                                      // Not `[...chosen]..remove(id)` here: a cascade
                                      // would apply to the whole conditional.
                                      on == true
                                          ? [...chosen, e.key]
                                          : [...chosen.where((id) => id != e.key)],
                                    ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: const Key('stats-save'),
                    onPressed: _saving || _same(chosen, _from!)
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

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import 'server_settings.dart';
import 'settings_common.dart';
import 'stats_picker.dart';

/// The sidebar's sections, by the setting that hides each.
const sidebarSections = {
  'hide_library': 'Library',
  'hide_armory': 'Armory',
  'hide_maps': 'Maps',
  'hide_tokens': 'Tokens',
  'hide_audio': 'Audio',
  'hide_models': 'Models',
  'hide_campaigns': 'Campaigns',
  'hide_armies': 'Armies',
  'hide_leagues': 'Leagues',
};

/// Which sections the sidebar lists, for everyone (admins included).
class SidebarVisibilitySection extends ConsumerWidget {
  const SidebarVisibilitySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    key: const Key('section-sidebar-visibility'),
    title: 'Sidebar sections',
    description:
        'Hide sections from the sidebar, in this app and on the web, for everyone. Hiding '
        'Campaigns hides Characters too.',
    child: AsyncBody(
      value: ref.watch(serverSettingsProvider),
      onRetry: () => ref.invalidate(serverSettingsProvider),
      data: (_) => Column(
        children: [
          for (final e in sidebarSections.entries)
            ServerSwitch(setting: e.key, title: 'Hide ${e.value}'),
        ],
      ),
    ),
  );
}

/// The stats the web sidebar's footer shows everyone who hasn't chosen
/// their own, in order.
class DefaultStatsSection extends ConsumerStatefulWidget {
  const DefaultStatsSection({super.key});

  @override
  ConsumerState<DefaultStatsSection> createState() => _DefaultStatsSectionState();
}

class _DefaultStatsSectionState extends ConsumerState<DefaultStatsSection> {
  List<String>? _chosen;
  bool _saving = false;
  String? _error;

  static const _dirtyId = 'default-stats';

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  List<String> _saved() => ref.read(serverSettingsProvider).value?.sidebarStats ?? const [];

  void _set(List<String> next) {
    setState(() => _chosen = next);
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, !sameStats(next, _saved()));
  }

  Future<void> _save(List<String> layout) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({'sidebar_stats': layout});
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      if (error == null) _chosen = null;
    });
    if (error == null) {
      ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, false);
      settingsTell(context, 'Default stats saved.');
    }
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-default-stats'),
    title: 'Default sidebar stats',
    description:
        'Up to 10 library counts for the web sidebar\'s footer, in order. This is the default '
        'for everyone; each person can choose their own under Preferences.',
    child: AsyncBody(
      value: ref.watch(serverSettingsProvider),
      onRetry: () => ref.invalidate(serverSettingsProvider),
      data: (s) {
        final chosen = _chosen ?? s.sidebarStats ?? const <String>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatsPicker(value: chosen, onChanged: _set),
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton(
                  key: const Key('default-stats-save'),
                  onPressed: _saving || sameStats(chosen, s.sidebarStats ?? const [])
                      ? null
                      : () => _save(chosen),
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Not saved - $_error',
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
              ),
          ],
        );
      },
    ),
  );
}

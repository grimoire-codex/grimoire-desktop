import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import 'addon_sections.dart' show addonsProvider;
import 'backup_sections.dart' show backupSettingsProvider, backupsProvider;
import 'catalogue_sections.dart' show codexStatusProvider;
import 'library_sections.dart' show RescanDialog, utcOffsetProvider;
import 'people_providers.dart';
import 'scan_status.dart';
import 'server_settings.dart';
import 'settings_common.dart';
import '../widgets/compact.dart';

/// The admin's landing page: one line on each part of the server that can
/// need attention, each opening the settings behind it. Mirrors the web's
/// OverviewArea.
class OverviewSection extends ConsumerWidget {
  const OverviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offset = ref.watch(utcOffsetProvider);
    final settings = ref.watch(serverSettingsProvider);
    final scan = ref.watch(scanProvider);
    final backups = ref.watch(backupsProvider);
    final backupSettings = ref.watch(backupSettingsProvider).value;
    final users = ref.watch(usersProvider);
    final guests = ref.watch(guestAccountsProvider).value;
    final addons = ref.watch(addonsProvider);
    final codex = ref.watch(codexStatusProvider).value;

    final rows = <Widget>[
      _Row(
        area: 'library',
        label: 'Library',
        lines: _pending(settings, (s) {
          final status = scan.status;
          final state = s.libraryWatchState;
          return [
            _Line(
              scan.running && status != null
                  ? scanPhaseLabel(status)
                  : watchingLibrary(s)
                  ? 'Watching for changes'
                  : 'Not watching for changes',
            ),
            _Line(rescanScheduleText(s, offset), detail: true),
            if (s.libraryWatchEnabled && state.state == 'unavailable')
              _Attention(
                state.detail.isEmpty
                    ? "Watching isn't working"
                    : "Watching isn't working: ${state.detail}",
              ),
          ];
        }),
      ),
      _Row(
        area: 'backups',
        label: 'Backups',
        lines: _pending(backups, (list) {
          final latest = latestBackup(list.backups);
          final at = serverTime(latest?.createdAt);
          return [
            if (latest == null)
              const _Attention('No backups yet')
            else
              _Line('Last backup ${at == null ? latest.createdAt : timeAgo(at, DateTime.now())}'),
            _Line(
              [
                backupsKept(list.backups.length),
                // Left out, rather than guessed, while it loads or if it can't be read.
                if (backupSettings != null) backupScheduleText(backupSettings, offset),
              ].join(' · '),
              detail: true,
            ),
          ];
        }),
      ),
      _Row(
        area: 'sign-in',
        label: 'Sign-in',
        lines: _pending(
          settings,
          (s) => [
            _Line(signInMode(s)),
            _Line(s.guestAccessEnabled ? 'Guest codes allowed' : 'Guest codes off', detail: true),
            if (ssoIncomplete(s)) const _Attention("Single sign-on is on but isn't fully set up"),
          ],
        ),
      ),
      _Row(
        area: 'people',
        label: 'People',
        lines: _pending(
          users,
          (list) => [
            _Line(usersCount(list.length)),
            if (guests != null) _Line(guestsCount(guests.length), detail: true),
          ],
        ),
      ),
      _Row(
        area: 'addons',
        label: 'Add-ons',
        lines: _pending(addons, (list) {
          final updates = addonUpdates(list);
          return [
            _Line(addonsInstalled(list.installed.length)),
            if (updates > 0) _Attention(updatesAvailable(updates)),
          ];
        }),
      ),
      if (codex?.enabled ?? false)
        _Row(
          area: 'catalogue',
          label: 'Grimoire Codex DB',
          lines: [const _Line('Connected'), _Line(codex!.url, detail: true)],
        ),
    ];

    return Material(
      key: const Key('section-overview'),
      color: GrimoireColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: GrimoireColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(height: 1), rows[i]],
        ],
      ),
    );
  }
}

/// A line's text once its request answers: a spinner while it is out, a
/// quiet note if it failed.
List<Widget> _pending<T>(AsyncValue<T> value, List<Widget> Function(T data) lines) {
  if (value.hasValue) return lines(value.requireValue);
  if (value.hasError) return const [_Line("Couldn't load this.", detail: true)];
  return const [SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))];
}

/// One line of the overview: what it is, how it stands, and where to change it.
class _Row extends ConsumerWidget {
  const _Row({required this.area, required this.label, required this.lines});

  final String area;
  final String label;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    key: Key('overview-$area'),
    padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: isCompact(context) ? 92 : 170,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: lines),
        ),
        Tooltip(
          message: 'Open $label settings',
          child: TextButton(
            key: Key('overview-open-$area'),
            onPressed: () => openSettingsArea(context, ref, area),
            child: const Text('Open'),
          ),
        ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.detail = false});

  final String text;
  final bool detail;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: detail
        ? const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)
        : const TextStyle(color: GrimoireColors.textDim),
  );
}

/// A part of an overview line that wants the admin to do something.
class _Attention extends StatelessWidget {
  const _Attention(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.error_outline, size: 15, color: GrimoireColors.warning),
      const SizedBox(width: 6),
      Flexible(
        child: Text(text, style: const TextStyle(fontSize: 13, color: GrimoireColors.warning)),
      ),
    ],
  );
}

/// A whole-library rescan within reach of every server area: the mode first,
/// then the live phase in place of the label, with a stop beside it. Mirrors
/// the web's SettingsQuickActions (the file manager isn't in this app yet).
class QuickRescan extends ConsumerStatefulWidget {
  const QuickRescan({super.key});

  @override
  ConsumerState<QuickRescan> createState() => _QuickRescanState();
}

class _QuickRescanState extends ConsumerState<QuickRescan> {
  String? _error;

  Future<void> _start() async {
    final mode = await showDialog<String>(context: context, builder: (_) => const RescanDialog());
    if (mode == null || !mounted) return;
    setState(() => _error = null);
    final error = await ref.read(scanProvider.notifier).start(mode);
    if (mounted) setState(() => _error = error);
  }

  Future<void> _stop() async {
    setState(() => _error = null);
    final error = await ref.read(scanProvider.notifier).stop();
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final scan = ref.watch(scanProvider);
    final status = scan.status;
    final running = scan.running && status != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              key: const Key('quick-rescan'),
              onPressed: running || status == null ? null : _start,
              // Still, not spinning: the phase beside it already moves.
              icon: Icon(Icons.sync, size: 16, color: running ? GrimoireColors.accent : null),
              label: Text(running ? scanPhaseLabel(status) : 'Rescan library'),
            ),
            if (running) ...[
              const SizedBox(width: 6),
              OutlinedButton.icon(
                key: const Key('quick-rescan-stop'),
                style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
                onPressed: scan.stopping ? null : _stop,
                icon: const Icon(Icons.stop, size: 16),
                label: Text(scan.stopping ? 'Stopping…' : 'Stop'),
              ),
            ],
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _error!,
              key: const Key('quick-rescan-error'),
              style: const TextStyle(fontSize: 12, color: GrimoireColors.danger),
            ),
          ),
      ],
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'scan_status.dart';
import 'server_settings.dart';
import 'setting_field.dart';
import 'settings_common.dart';

/// Picks how a rescan treats metadata; pops the mode.
class RescanDialog extends StatefulWidget {
  const RescanDialog({super.key});

  @override
  State<RescanDialog> createState() => _RescanDialogState();
}

class _RescanDialogState extends State<RescanDialog> {
  String _mode = 'new';

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('rescan-dialog'),
    title: const Text('Rescan'),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This rescans the whole library.',
            style: TextStyle(color: GrimoireColors.textDim),
          ),
          const SizedBox(height: 12),
          RadioGroup<String>(
            groupValue: _mode,
            onChanged: (v) => setState(() => _mode = v ?? _mode),
            child: Column(
              children: [
                for (final MapEntry(key: id, value: m) in rescanModes.entries)
                  RadioListTile<String>(
                    key: Key('rescan-mode-$id'),
                    value: id,
                    contentPadding: EdgeInsets.zero,
                    title: Text(m.label),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.description),
                        if (m.warning != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              m.warning!,
                              style: const TextStyle(color: GrimoireColors.warning),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('rescan-start'),
        onPressed: () => Navigator.pop(context, _mode),
        child: const Text('Start rescan'),
      ),
    ],
  );
}

/// Rescanning the library by hand, with the scan's progress as it runs and
/// what it found once done.
class RescanSection extends ConsumerStatefulWidget {
  const RescanSection({super.key});

  @override
  ConsumerState<RescanSection> createState() => _RescanSectionState();
}

class _RescanSectionState extends ConsumerState<RescanSection> {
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
    final s = scan.status;
    final running = scan.running;
    final progress = s == null || !running ? null : phaseProgress(s);
    final detail = s == null || !running ? null : scanDetail(s);
    final current = s == null || !running ? null : scanCurrent(s);
    final found = scan.lastResult == null ? const <String>[] : scanFindings(scan.lastResult!);
    return SettingsSection(
      key: const Key('section-rescan'),
      title: 'Rescan library',
      description:
          'Look through the library folder for new or changed files and update the search '
          'index.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const Key('rescan'),
                onPressed: running || s == null ? null : _start,
                icon: const Icon(Icons.sync, size: 18),
                label: Text(running && s != null ? scanPhaseLabel(s) : 'Rescan library'),
              ),
              if (running)
                OutlinedButton.icon(
                  key: const Key('rescan-stop'),
                  style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
                  onPressed: scan.stopping ? null : _stop,
                  icon: const Icon(Icons.stop, size: 18),
                  label: Text(scan.stopping ? 'Stopping…' : 'Stop'),
                ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              key: const Key('rescan-progress'),
              value: progress,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
            ),
          ],
          if (detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                detail,
                key: const Key('rescan-detail'),
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ),
          if (current != null)
            Text(
              'Now: $current',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
          if (!running && scan.lastResult != null)
            Container(
              key: const Key('rescan-summary'),
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GrimoireColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: GrimoireColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_outline, size: 18, color: GrimoireColors.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Scan complete', style: TextStyle(fontWeight: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text(
                          found.isEmpty ? 'No new files found' : found.join(' · '),
                          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          SettingsError(_error),
        ],
      ),
    );
  }
}

/// A section reading the server's settings, retried as one.
Widget _settingsBody(WidgetRef ref, Widget Function(SettingsResponse s) data) => AsyncBody(
  value: ref.watch(serverSettingsProvider),
  onRetry: () => ref.invalidate(serverSettingsProvider),
  data: data,
);

/// Rescanning by itself when files change in the library folder.
class WatchSection extends ConsumerStatefulWidget {
  const WatchSection({super.key});

  @override
  ConsumerState<WatchSection> createState() => _WatchSectionState();
}

class _WatchSectionState extends ConsumerState<WatchSection> {
  Timer? _recheck;

  @override
  void initState() {
    super.initState();
    // The watcher takes a moment to act on a change; then show what it did.
    ref.listenManual(serverSettingsProvider, (before, next) {
      final a = before?.value;
      final b = next.value;
      if (a == null || b == null) return;
      if (a.libraryWatchEnabled == b.libraryWatchEnabled &&
          a.libraryWatchMode == b.libraryWatchMode) {
        return;
      }
      _recheck?.cancel();
      _recheck = Timer(const Duration(seconds: 2), () {
        if (mounted) ref.read(serverSettingsProvider.notifier).reload();
      });
    });
  }

  @override
  void dispose() {
    _recheck?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-watch'),
    title: 'Watch for changes',
    description:
        'Rescan by itself a few seconds after files are added, renamed, moved or deleted in the '
        'library folder. A change inside one folder rescans only that folder.',
    child: _settingsBody(ref, (s) {
      final seconds = s.libraryWatchPollInterval;
      final mode = watchModes.containsKey(s.libraryWatchMode) ? s.libraryWatchMode : 'auto';
      final state = s.libraryWatchState;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSwitch(
            setting: 'library_watch_enabled',
            title: 'Watch the library folder for changes',
            pinnedNote: (v) => 'Set by the LIBRARY_WATCH environment variable (now $v).',
          ),
          if (s.libraryWatchEnabled) ...[
            const SizedBox(height: 8),
            SettingMenu(
              setting: 'library_watch_mode',
              label: 'How changes are noticed',
              options: watchModes,
              fallback: 'auto',
              hint: watchModeHelp(mode, seconds),
            ),
          ],
          Row(
            key: const Key('watch-state'),
            children: [
              Icon(
                switch (state.state) {
                  'watching' || 'polling' => Icons.visibility_outlined,
                  'unavailable' => Icons.warning_amber_rounded,
                  _ => Icons.visibility_off_outlined,
                },
                size: 16,
                color: switch (state.state) {
                  'watching' || 'polling' => GrimoireColors.success,
                  'unavailable' => GrimoireColors.warning,
                  _ => GrimoireColors.textMuted,
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  watchStateText(state, seconds),
                  style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim),
                ),
              ),
            ],
          ),
        ],
      );
    }),
  );
}

/// This computer's offset from UTC now. Tests set one.
final utcOffsetProvider = Provider<Duration>((ref) => DateTime.now().timeZoneOffset);

/// Rescanning the whole library at a set time, shown in this computer's time.
class ScheduleSection extends ConsumerStatefulWidget {
  const ScheduleSection({super.key});

  @override
  ConsumerState<ScheduleSection> createState() => _ScheduleSectionState();
}

typedef _Schedule = ({String interval, int weekday, String time, bool cleanup});

class _ScheduleSectionState extends ConsumerState<ScheduleSection> {
  final _time = TextEditingController();
  _Schedule? _saved;
  String _interval = 'off';
  int _weekday = 0;
  bool _cleanup = false;
  bool _saving = false;
  String? _error;

  static const _dirtyId = 'scheduled-rescan';

  Duration get _offset => ref.read(utcOffsetProvider);

  @override
  void initState() {
    super.initState();
    _time.addListener(_mark);
    ref.listenManual(serverSettingsProvider, (_, next) {
      final s = next.value;
      if (s == null) return;
      final from = _fromServer(s);
      // Taken from the server only while nothing is being changed here.
      if (_saved == null || !_dirty) _show(from);
      _saved = from;
      if (mounted) _mark();
    }, fireImmediately: true);
  }

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  _Schedule _fromServer(SettingsResponse s) {
    final local = scheduleToLocal((
      weekday: s.rescanScheduleWeekday,
      hour: s.rescanScheduleHour,
      minute: s.rescanScheduleMinute,
    ), _offset);
    return (
      interval: s.rescanScheduleEnabled ? s.rescanScheduleInterval : 'off',
      weekday: local.weekday,
      time: formatClock(local.hour, local.minute),
      cleanup: s.cleanupOnRescan,
    );
  }

  void _show(_Schedule v) {
    _interval = scheduleIntervals.containsKey(v.interval) ? v.interval : 'daily';
    _weekday = v.weekday;
    _cleanup = v.cleanup;
    _time.text = v.time;
  }

  _Schedule get _current =>
      (interval: _interval, weekday: _weekday, time: _time.text.trim(), cleanup: _cleanup);

  bool get _dirty => _saved != null && _current != _saved;

  void _mark() {
    if (!mounted) return;
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, _dirty);
    setState(() {});
  }

  void _set(VoidCallback change) {
    change();
    _mark();
  }

  Future<void> _save() async {
    final clock = parseClock(_time.text.trim());
    if (clock == null) {
      setState(() => _error = 'Use a 24-hour time such as 02:00.');
      return;
    }
    // The weekday moves with the time when UTC falls on another day.
    final utc = scheduleToUtc((weekday: _weekday, hour: clock.hour, minute: clock.minute), _offset);
    setState(() {
      _saving = true;
      _error = null;
    });
    _time.text = formatClock(clock.hour, clock.minute);
    final error = await ref.read(serverSettingsProvider.notifier).save({
      'rescan_schedule_enabled': _interval != 'off',
      'rescan_schedule_interval': _interval == 'off' ? 'daily' : _interval,
      'rescan_schedule_hour': utc.hour,
      'rescan_schedule_minute': utc.minute,
      'rescan_schedule_weekday': utc.weekday,
      'cleanup_on_rescan': _cleanup,
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null) {
      final s = ref.read(serverSettingsProvider).value;
      if (s != null) _show(_saved = _fromServer(s));
      _mark();
      settingsTell(context, 'Schedule saved.');
    }
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-scheduled-rescan'),
    title: 'Scheduled rescan',
    description:
        'Rescan the whole library at a set time. With watching on this is optional - useful on '
        'a slower server, or to keep scans out of the hours your table plays.',
    child: _settingsBody(
      ref,
      (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
            key: const Key('schedule-interval'),
            showSelectedIcon: false,
            segments: [
              for (final e in scheduleIntervals.entries)
                ButtonSegment(value: e.key, label: Text(e.value)),
            ],
            selected: {_interval},
            onSelectionChanged: (v) => _set(() => _interval = v.single),
          ),
          if (_interval == 'weekly') ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (var i = 0; i < scheduleWeekdays.length; i++)
                  ChoiceChip(
                    key: Key('weekday-$i'),
                    label: Text(scheduleWeekdays[i]),
                    selected: _weekday == i,
                    onSelected: (_) => _set(() => _weekday = i),
                  ),
              ],
            ),
          ],
          if (_interval == 'daily' || _interval == 'weekly') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('At'),
                const SizedBox(width: 10),
                SizedBox(
                  width: 90,
                  child: TextField(
                    key: const Key('schedule-time'),
                    controller: _time,
                    decoration: const InputDecoration(isDense: true, hintText: '02:00'),
                    onSubmitted: (_) => _save(),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'your local time (24-hour)',
                  style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ],
          if (_interval != 'off')
            CheckboxListTile(
              key: const Key('schedule-cleanup'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Also run database cleanup after each rescan'),
              value: _cleanup,
              onChanged: (v) => _set(() => _cleanup = v ?? false),
            ),
          const SizedBox(height: 10),
          FilledButton(
            key: const Key('schedule-save'),
            onPressed: _dirty && !_saving ? _save : null,
            child: Text(_saving ? 'Saving…' : 'Save schedule'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Not saved - $_error',
                key: const Key('schedule-error'),
                style: const TextStyle(color: GrimoireColors.danger),
              ),
            ),
        ],
      ),
    ),
  );
}

/// How books' folders are read: categories from folder names, and maps,
/// tokens and audio from book folders.
class FolderReadingSection extends ConsumerWidget {
  const FolderReadingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    key: const Key('section-folder-reading'),
    title: 'Reading folders',
    description: 'What Grimoire takes from the folders books are filed in.',
    child: _settingsBody(
      ref,
      (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSwitch(
            setting: 'disable_folder_category_inference',
            title: 'Don\'t take categories from folder names',
            subtitle:
                'A book in a "Core" folder is filed as a core rulebook unless this is on; with '
                'it on, books are left uncategorized. To turn it off for one system only, put an '
                'empty file named .no-auto-category in that system\'s folder.',
            pinnedNote: (v) =>
                'Set by the DISABLE_FOLDER_CATEGORY_INFERENCE environment variable (now $v).',
          ),
          const SizedBox(height: 6),
          ServerSwitch(
            setting: 'book_folder_media_in_galleries',
            title: 'Show maps, tokens and audio from book folders in the galleries',
            subtitle:
                'Adventures often ship their maps, tokens and soundtrack beside the book. A '
                'folder counts when its name says so (Maps, Battlemaps, Tokens, Soundtrack, '
                'Music, Ambience…) or it holds an empty .maps-container, .tokens-container or '
                '.audio-container file. The files stay where they are, with their shelf\'s '
                'restrictions. Takes effect at the next scan.',
            pinnedNote: (v) =>
                'Set by the BOOK_FOLDER_MEDIA_IN_GALLERIES environment variable (now $v).',
          ),
        ],
      ),
    ),
  );
}

/// The way into duplicate detection: a page of its own, so reviewing copies
/// gets the whole window and no stray click here can remove a file.
class DuplicatesSection extends StatelessWidget {
  const DuplicatesSection({super.key});

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-duplicates'),
    title: 'Duplicate detection',
    description:
        'Find files that look like copies of each other, then decide what to do with them. '
        'Nothing is ever deleted automatically.',
    child: Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: const Key('open-duplicates'),
        onPressed: () => context.go('/duplicates'),
        icon: const Icon(Icons.copy_all_outlined, size: 18),
        label: const Text('Open duplicate detection'),
      ),
    ),
  );
}

/// Removing the records of files that are gone: it looks first, shows what
/// it found, and removes only once that is confirmed.
class CleanupSection extends ConsumerStatefulWidget {
  const CleanupSection({super.key});

  @override
  ConsumerState<CleanupSection> createState() => _CleanupSectionState();
}

class _CleanupSectionState extends ConsumerState<CleanupSection> {
  String? _busy;

  /// What was found or done, said under the button.
  ({IconData icon, Color color, String title, String? detail})? _outcome;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  String _failed(GrimoireException e) =>
      // 409: a scan runs, or the library went away; the server says which.
      e.statusCode == 409 || e.isNetwork ? refusal(e) : 'Cleanup failed - ${refusal(e)}';

  Future<void> _find() async {
    setState(() {
      _busy = 'checking';
      _outcome = null;
    });
    try {
      final p = await _client.cleanupPreview();
      if (!mounted) return;
      setState(() => _busy = null);
      if (p.libraryUnavailable) {
        setState(
          () => _outcome = (
            icon: Icons.warning_amber_rounded,
            color: GrimoireColors.warning,
            title: 'The library folder is missing or empty',
            detail:
                'It may not be mounted. Nothing was removed - check the library folder, then '
                'try again.',
          ),
        );
      } else if (countSum(p.missing) == 0) {
        setState(
          () => _outcome = (
            icon: Icons.check_circle_outline,
            color: GrimoireColors.success,
            title: 'Every record still has its file. Nothing to remove.',
            detail: null,
          ),
        );
      } else if (await _confirm(p) && mounted) {
        await _remove();
      }
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _busy = null;
          _outcome = (
            icon: Icons.error_outline,
            color: GrimoireColors.danger,
            title: _failed(e),
            detail: null,
          );
        });
      }
    }
  }

  Future<bool> _confirm(CleanupPreviewResponse p) async {
    final n = countSum(p.missing);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            key: const Key('cleanup-dialog'),
            title: const Text('Remove records for missing files?'),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'These records point to files no longer on disk. Removing them can\'t be '
                    'undone, and the tags, favorites and reading progress on them go too.',
                  ),
                  const SizedBox(height: 12),
                  for (final MapEntry(key: k, value: (one, many)) in cleanupKinds.entries)
                    if (countOf(p.missing, k) > 0)
                      Text(
                        '${countOf(p.missing, k) == 1 ? '1 $one' : '${countOf(p.missing, k)} $many'}'
                        ' (of ${countOf(p.total, k)})',
                        key: Key('cleanup-count-$k'),
                      ),
                  if (wholeKindMissing(p))
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Every record of at least one kind is missing its file. If part of the '
                        'library isn\'t mounted, cancel and check it first.',
                        key: Key('cleanup-whole-kind'),
                        style: TextStyle(color: GrimoireColors.warning),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('confirm'),
                style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
                onPressed: () => Navigator.pop(context, true),
                child: Text(n == 1 ? 'Remove 1 record' : 'Remove $n records'),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _remove() async {
    setState(() => _busy = 'removing');
    try {
      final removed = (await _client.cleanupMissing()).removed;
      if (!mounted) return;
      final counts = CollectionCounts.fromJson(removed.toJson());
      final n = countSum(counts);
      setState(
        () => _outcome = (
          icon: Icons.check_circle_outline,
          color: GrimoireColors.success,
          title: n == 0
              ? 'Nothing to remove - the database is clean.'
              : n == 1
              ? 'Removed 1 record.'
              : 'Removed $n records.',
          detail: n == 0 ? null : countLines(counts).join(' · '),
        ),
      );
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(
          () => _outcome = (
            icon: Icons.error_outline,
            color: GrimoireColors.danger,
            title: _failed(e),
            detail: null,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-cleanup'),
    danger: true,
    title: 'Database cleanup',
    description:
        'Finds books, maps, tokens, audio and 3D models whose files are no longer on disk and '
        'shows you what it found. Their records go only once you confirm, and that can\'t be '
        'undone: a rescan only adds back files that are on disk.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          key: const Key('cleanup-find'),
          style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
          onPressed: _busy != null ? null : _find,
          icon: const Icon(Icons.search, size: 18),
          label: Text(switch (_busy) {
            'checking' => 'Checking…',
            'removing' => 'Cleaning…',
            _ => 'Find missing files…',
          }),
        ),
        if (_outcome case final o?)
          Padding(
            key: const Key('cleanup-outcome'),
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(o.icon, size: 18, color: o.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(o.title, style: const TextStyle(fontWeight: FontWeight.w500)),
                      if (o.detail != null)
                        Text(
                          o.detail!,
                          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

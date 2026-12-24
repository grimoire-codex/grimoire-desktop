import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_format.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/save_file.dart';
import 'library_sections.dart' show utcOffsetProvider;
import 'server_settings.dart';
import 'settings_common.dart';
import '../app/app_host.dart';

final backupsProvider = FutureProvider.autoDispose<BackupListResponse>(
  (ref) => ref.watch(activeClientProvider)!.backups(),
);

final backupSettingsProvider = FutureProvider.autoDispose<BackupSettingsResponse>(
  (ref) => ref.watch(activeClientProvider)!.backupSettings(),
);

/// The backups on the server: made now, downloaded, deleted, and what a
/// backup does and doesn't hold.
class BackupListSection extends ConsumerStatefulWidget {
  const BackupListSection({super.key});

  @override
  ConsumerState<BackupListSection> createState() => _BackupListSectionState();
}

class _BackupListSectionState extends ConsumerState<BackupListSection> {
  bool _creating = false;
  String? _busy;
  String? _error;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  String _when(BackupItem b) {
    final at = serverTime(b.createdAt);
    return at == null ? b.createdAt : formatDateTime(at);
  }

  Future<void> _create() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      await _client.createBackup();
      ref.invalidate(backupsProvider);
      if (mounted) settingsTell(context, 'Backup made.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Backup failed - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _download(BackupItem b) async {
    setState(() {
      _busy = b.id;
      _error = null;
    });
    try {
      final path = await ref.read(saveStreamProvider)(b.filename, () => _client.streamBackup(b.id));
      if (path != null && mounted) settingsTell(context, 'Saved to $path');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Download failed - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _delete(BackupItem b) async {
    if (!await confirmAction(
      context,
      title: 'Delete backup',
      message: 'Delete the backup from ${_when(b)}? This can\'t be undone.',
      action: 'Delete backup',
    )) {
      return;
    }
    setState(() {
      _busy = b.id;
      _error = null;
    });
    try {
      await _client.deleteBackup(b.id);
      ref.invalidate(backupsProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not deleted - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _notice(bool includesDatabase) => Container(
    key: const Key('backup-notice'),
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.warning_amber_rounded, size: 18, color: GrimoireColors.accent),
        const SizedBox(width: 10),
        Expanded(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim, height: 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'What a backup covers',
                  style: TextStyle(fontWeight: FontWeight.w600, color: GrimoireColors.text),
                ),
                if (!includesDatabase)
                  const Text(
                    'Your database is PostgreSQL, so a backup holds the files uploaded through '
                    'Grimoire but not the database itself. Back the database up with pg_dump or '
                    'your database server\'s own backups.',
                    key: Key('backup-no-database'),
                  ),
                const Text(
                  'Your library files are never included: a backup holds only the database and '
                  'the files uploaded through Grimoire (campaign uploads, system and audio '
                  'covers). Back your library up separately.',
                ),
                const Text(
                  'These backups live on the same machine as Grimoire. Keep three copies, on two '
                  'kinds of media, with one off-site.',
                ),
                const Text(
                  'Restoring is done by hand, with the server stopped: see restore-from-backup.md '
                  'in the Grimoire repository.',
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _row(BackupItem b, DateTime now) {
    final at = serverTime(b.createdAt);
    return Container(
      key: Key('backup-${b.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_when(b), style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(
                  [
                    if (at != null) backupAge(at, now),
                    formatBytes(b.sizeBytes),
                    'v${b.version}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          TextButton.icon(
            key: Key('backup-download-${b.id}'),
            onPressed: _busy != null ? null : () => _download(b),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('Download'),
          ),
          TextButton.icon(
            key: Key('backup-delete-${b.id}'),
            style: TextButton.styleFrom(foregroundColor: GrimoireColors.danger),
            onPressed: _busy != null ? null : () => _delete(b),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-backup-list'),
    title: 'Backups',
    description:
        'Each backup is one timestamped .zip holding a consistent snapshot of the database and '
        'the files uploaded through Grimoire.',
    child: AsyncBody(
      value: ref.watch(backupsProvider),
      onRetry: () => ref.invalidate(backupsProvider),
      data: (list) {
        final now = DateTime.now();
        final n = list.backups.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _notice(list.includesDatabase),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('backup-create'),
                  onPressed: _creating ? null : _create,
                  icon: const Icon(Icons.backup_outlined, size: 18),
                  label: Text(_creating ? 'Backing up…' : 'Back up now'),
                ),
                if (_creating && list.includesDatabase)
                  const Text(
                    'Database writes are paused until this finishes.',
                    style: TextStyle(fontSize: 13, color: GrimoireColors.textMuted),
                  ),
              ],
            ),
            SettingsError(_error),
            const SizedBox(height: 14),
            if (n == 0)
              const Text('No backups yet.', style: TextStyle(color: GrimoireColors.textMuted)),
            for (final b in list.backups) _row(b, now),
            if (n > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${n == 1 ? '1 backup' : '$n backups'}, ${formatBytes(list.totalBytes)} total\n'
                  'Stored in ${list.directory}',
                  key: const Key('backup-summary'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: GrimoireColors.textMuted,
                    height: 1.5,
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

typedef _Schedule = ({
  String interval,
  int weekday,
  String time,
  String count,
  String gb,
  String dir,
});

/// Backing up by itself on a schedule shown in this computer's time, how
/// many backups to keep, and where.
class BackupScheduleSection extends ConsumerStatefulWidget {
  const BackupScheduleSection({super.key});

  @override
  ConsumerState<BackupScheduleSection> createState() => _BackupScheduleSectionState();
}

class _BackupScheduleSectionState extends ConsumerState<BackupScheduleSection> {
  final _time = TextEditingController();
  final _count = TextEditingController();
  final _gb = TextEditingController();
  final _dir = TextEditingController();
  BackupSettingsResponse? _config;
  _Schedule? _saved;
  String _interval = 'off';
  int _weekday = 0;
  bool _saving = false;
  String? _error;

  static const _dirtyId = 'backup-schedule';

  Duration get _offset => ref.read(utcOffsetProvider);

  @override
  void initState() {
    super.initState();
    for (final c in [_time, _count, _gb, _dir]) {
      c.addListener(_mark);
    }
    ref.listenManual(backupSettingsProvider, (_, next) {
      final c = next.value;
      if (c == null || identical(c, _config)) return;
      final first = _config == null;
      _config = c;
      final from = _fromServer(c);
      if (first || !_dirty) _show(from);
      _saved = from;
      if (!first) _mark();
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
    for (final c in [_time, _count, _gb, _dir]) {
      c.dispose();
    }
    super.dispose();
  }

  _Schedule _fromServer(BackupSettingsResponse c) {
    final local = scheduleToLocal((
      weekday: c.backupScheduleWeekday,
      hour: c.backupScheduleHour,
      minute: c.backupScheduleMinute,
    ), _offset);
    return (
      interval: scheduleIntervals.containsKey(c.backupSchedule) ? c.backupSchedule : 'off',
      weekday: local.weekday,
      time: formatClock(local.hour, local.minute),
      count: '${c.backupRetentionCount}',
      gb: '${c.backupRetentionGb}',
      // The box starts empty, the folder in use shown under it; anything typed
      // there moves the backups. A pinned folder shows as it is.
      dir: c.dirEnvLocked ? c.backupDir : '',
    );
  }

  void _show(_Schedule v) {
    _interval = v.interval;
    _weekday = v.weekday;
    _time.text = v.time;
    _count.text = v.count;
    _gb.text = v.gb;
    _dir.text = v.dir;
  }

  _Schedule get _current => (
    interval: _interval,
    weekday: _weekday,
    time: _time.text.trim(),
    count: _count.text.trim(),
    gb: _gb.text.trim(),
    dir: _dir.text.trim(),
  );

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
    final c = _config!;
    final clock = parseClock(_time.text.trim());
    if (clock == null) {
      setState(() => _error = 'Use a 24-hour time such as 03:00.');
      return;
    }
    final utc = scheduleToUtc((weekday: _weekday, hour: clock.hour, minute: clock.minute), _offset);
    // A pinned field is never sent: the server refuses it, and would refuse
    // the whole save with it.
    final changes = <String, Object?>{
      'backup_schedule_hour': utc.hour,
      'backup_schedule_minute': utc.minute,
      'backup_schedule_weekday': utc.weekday,
      if (!c.scheduleEnvLocked) 'backup_schedule': _interval,
      if (!c.retentionCountEnvLocked)
        'backup_retention_count': int.tryParse(_count.text.trim()) ?? 0,
      if (!c.retentionGbEnvLocked) 'backup_retention_gb': int.tryParse(_gb.text.trim()) ?? 0,
      if (!c.dirEnvLocked) 'backup_dir': _dir.text.trim(),
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final answer = await ref.read(activeClientProvider)!.saveBackupSettings(changes);
      if (!mounted) return;
      _config = answer;
      _show(_saved = _fromServer(answer));
      ref.invalidate(backupSettingsProvider);
      // A new folder holds other backups.
      ref.invalidate(backupsProvider);
      _mark();
      settingsTell(context, 'Backup settings saved.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = refusal(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _pin(String key) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.lock_outline, size: 12, color: GrimoireColors.textMuted),
        const SizedBox(width: 4),
        Text(
          'Set by ${backupPins[key]}',
          key: Key('backup-pin-$key'),
          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
      ],
    ),
  );

  Widget _number(String key, TextEditingController c, String label, bool pinned) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 200,
        child: TextField(
          key: Key(key),
          controller: c,
          enabled: !pinned,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(isDense: true, labelText: label),
        ),
      ),
      if (pinned) _pin(key),
    ],
  );

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-backup-schedule'),
    title: 'Automatic backups',
    description:
        "Back up on a schedule. Times are in this ${ref.read(appHostProvider).device}'s time.",
    child: AsyncBody(
      value: ref.watch(backupSettingsProvider),
      onRetry: () => ref.invalidate(backupSettingsProvider),
      data: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
            key: const Key('backup-interval'),
            showSelectedIcon: false,
            segments: [
              for (final e in scheduleIntervals.entries)
                ButtonSegment(value: e.key, label: Text(e.value)),
            ],
            selected: {_interval},
            onSelectionChanged: c.scheduleEnvLocked
                ? null
                : (v) => _set(() => _interval = v.single),
          ),
          if (c.scheduleEnvLocked) _pin('backup_schedule'),
          if (_interval == 'weekly') ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (var i = 0; i < scheduleWeekdays.length; i++)
                  ChoiceChip(
                    key: Key('backup-weekday-$i'),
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
                    key: const Key('backup-time'),
                    controller: _time,
                    decoration: const InputDecoration(isDense: true, hintText: '03:00'),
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
          const SizedBox(height: 20),
          const Text('Keeping', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Old backups are removed once either limit is passed; 0 means no limit. The newest '
            'is always kept, even if it alone is over the size limit.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _number(
                'backup_retention_count',
                _count,
                'Keep at most (backups)',
                c.retentionCountEnvLocked,
              ),
              _number('backup_retention_gb', _gb, 'Keep at most (GB)', c.retentionGbEnvLocked),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Where', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            key: const Key('backup_dir'),
            controller: _dir,
            enabled: !c.dirEnvLocked,
            decoration: InputDecoration(
              isDense: true,
              labelText: 'Folder on the server',
              hintText: c.backupDir,
            ),
          ),
          if (c.dirEnvLocked)
            _pin('backup_dir')
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Leave it empty for the default (${c.backupDir}). Point it at another mounted '
                'volume to keep backups off the main disk.',
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('backup-save'),
            onPressed: _dirty && !_saving ? _save : null,
            child: Text(_saving ? 'Saving…' : 'Save backup settings'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Not saved - $_error',
                key: const Key('backup-error'),
                style: const TextStyle(color: GrimoireColors.danger),
              ),
            ),
        ],
      ),
    ),
  );
}

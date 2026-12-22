import 'generated/models.g.dart';
import 'library_tools.dart';
import 'schedule.dart';

// The admin Overview's lines, worded from the server's settings. Mirrors the
// web's OverviewArea.

String _count(int n, String one, [String? many]) => n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// When a schedule stored in UTC runs, in a zone [offset] from UTC: "every
/// hour", "every day at 03:00", "every Monday at 03:00". Null for an interval
/// this app doesn't know. An hourly schedule runs an hour after the last, so
/// its stored time means nothing.
String? scheduleWhen(String interval, ScheduleTime utc, Duration offset) {
  final local = scheduleToLocal(utc, offset);
  final at = formatClock(local.hour, local.minute);
  return switch (interval) {
    'hourly' => 'every hour',
    'daily' => 'every day at $at',
    'weekly' => 'every ${_weekdayNames[local.weekday]} at $at',
    _ => null,
  };
}

/// The library's scheduled rescan, in this computer's time.
String rescanScheduleText(SettingsResponse s, Duration offset) {
  if (!s.rescanScheduleEnabled) return 'No scheduled rescan';
  final when = scheduleWhen(s.rescanScheduleInterval, (
    weekday: s.rescanScheduleWeekday,
    hour: s.rescanScheduleHour,
    minute: s.rescanScheduleMinute,
  ), offset);
  return when == null ? 'Scheduled rescan' : 'Rescanned $when';
}

/// Whether the library is watched for changes; a watcher that failed isn't.
bool watchingLibrary(SettingsResponse s) =>
    s.libraryWatchEnabled && s.libraryWatchState.state != 'unavailable';

/// Backups made on a schedule, in this computer's time, or by hand only.
String backupScheduleText(BackupSettingsResponse b, Duration offset) {
  if (b.backupSchedule == 'off') return 'Manual only';
  final when = scheduleWhen(b.backupSchedule, (
    weekday: b.backupScheduleWeekday,
    hour: b.backupScheduleHour,
    minute: b.backupScheduleMinute,
  ), offset);
  return when == null ? 'Automatic' : 'Automatic, $when';
}

/// The newest backup, or null when there are none. Times are ISO strings in
/// one zone, so they sort as text.
BackupItem? latestBackup(List<BackupItem> backups) {
  BackupItem? latest;
  for (final b in backups) {
    if (latest == null || b.createdAt.compareTo(latest.createdAt) > 0) latest = b;
  }
  return latest;
}

String backupsKept(int n) => '${_count(n, 'backup')} kept';

/// How people sign in. The server refuses to turn off both.
String signInMode(SettingsResponse s) => switch ((s.passwordAuthEnabled, s.oidcEnabled)) {
  (true, true) => 'Password and single sign-on',
  (false, true) => 'Single sign-on only',
  _ => 'Password only',
};

/// Single sign-on turned on without what it needs to work.
bool ssoIncomplete(SettingsResponse s) => s.oidcEnabled && !s.oidcConfigured;

String usersCount(int n) => _count(n, 'user');

String guestsCount(int n) => _count(n, 'guest');

String addonsInstalled(int n) => '${_count(n, 'add-on')} installed';

/// The installed add-ons a newer version is offered for.
int addonUpdates(AddonListResponse list) => list.installed.where((a) => a.updateAvailable).length;

String updatesAvailable(int n) => '${_count(n, 'update')} available';

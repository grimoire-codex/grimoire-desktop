import 'generated/models.g.dart';

// What the admin's Backups and Logs areas need beyond the models. Mirrors the
// web's backupFormat and LogsTab.

/// A size in bytes as people read it: "0 B", "512 KB", "1.4 GB".
String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  // Bytes and KB read oddly with decimals; larger units need one.
  return '${value.toStringAsFixed(unit <= 1 ? 0 : 1)} ${units[unit]}';
}

/// How long ago [at] was, coarsely: "just now", "5 minutes ago", "2 days ago".
String backupAge(DateTime at, DateTime now) {
  final seconds = now.difference(at).inSeconds;
  if (seconds < 60) return 'just now';
  String ago(int n, String unit) => n == 1 ? '1 $unit ago' : '$n ${unit}s ago';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return ago(minutes, 'minute');
  final hours = minutes ~/ 60;
  if (hours < 24) return ago(hours, 'hour');
  return ago(hours ~/ 24, 'day');
}

/// The environment variable pinning each backup setting.
const backupPins = {
  'backup_schedule': 'BACKUP_SCHEDULE',
  'backup_retention_count': 'BACKUP_RETENTION_COUNT',
  'backup_retention_gb': 'BACKUP_RETENTION_GB',
  'backup_dir': 'BACKUP_DIR',
};

/// Whether an environment variable pins backup setting [key].
bool backupPinned(BackupSettingsResponse s, String key) => switch (key) {
  'backup_schedule' => s.scheduleEnvLocked,
  'backup_retention_count' => s.retentionCountEnvLocked,
  'backup_retention_gb' => s.retentionGbEnvLocked,
  'backup_dir' => s.dirEnvLocked,
  _ => false,
};

/// The log levels, least severe first, as the server takes them.
const logLevels = ['debug', 'info', 'warning', 'error', 'critical'];

/// A log line's time of day, to the millisecond: "14:03:22.514".
String logTime(String timestamp) =>
    timestamp.length >= 23 ? timestamp.substring(11, 23) : timestamp;

/// Where [query] first falls in [message], ignoring case, or -1.
int matchAt(String message, String query) =>
    query.isEmpty ? -1 : message.toLowerCase().indexOf(query.toLowerCase());

/// [entries] whose message holds [query], ignoring case; all when it is empty.
List<LogEntry> matching(List<LogEntry> entries, String query) => query.isEmpty
    ? entries
    : [
        for (final e in entries)
          if (matchAt(e.message, query) >= 0) e,
      ];

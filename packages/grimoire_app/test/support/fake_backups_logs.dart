import 'dart:convert';

import 'package:http/http.dart' as http;

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(String detail, [int status = 400]) => _json({'detail': detail}, status);

const _rank = {'DEBUG': 10, 'INFO': 20, 'WARNING': 30, 'ERROR': 40, 'CRITICAL': 50};

/// The server's backups and its log, as an admin sees them.
class FakeBackupsLogs {
  /// Backups by id, newest first when listed.
  final backups = <Map<String, Object?>>[];
  bool includesDatabase = true;
  String directory = '/data/backups';
  var _seq = 0;

  Map<String, Object?> settings = {
    'backup_schedule': 'off',
    'backup_schedule_hour': 3,
    'backup_schedule_minute': 0,
    'backup_schedule_weekday': 0,
    'backup_retention_count': 7,
    'backup_retention_gb': 0,
    'backup_dir': '/data/backups',
  };

  /// The backup settings an environment variable pins.
  final pinned = <String>{};

  /// Folders a backup can be kept in.
  final folders = {'/data/backups', '/mnt/nas/backups'};

  /// Every log line, oldest first.
  final lines = <Map<String, Object?>>[];

  /// The log queries asked, as query maps.
  final asked = <Map<String, String>>[];

  void addBackup(
    String id, {
    required DateTime at,
    int size = 1024 * 1024,
    String version = '1.12.1',
  }) => backups.add({
    'id': id,
    'filename': 'grimoire-backup-$id.zip',
    'size_bytes': size,
    'created_at': at.toUtc().toIso8601String().replaceFirst('Z', ''),
    'version': version,
  });

  /// Adds a log line at [level] (INFO, ERROR...), from [user]'s request.
  void log(String level, String message, {String? user}) => lines.add({
    'seq': lines.length + 1,
    'timestamp': '2026-12-21T14:03:${(lines.length % 60).toString().padLeft(2, '0')}.514000',
    'level': level,
    'logger': 'grimoire',
    'message': message,
    'user': user,
  });

  Map<String, Object?> _settingsOut() => {
    ...settings,
    'schedule_env_locked': pinned.contains('backup_schedule'),
    'retention_count_env_locked': pinned.contains('backup_retention_count'),
    'retention_gb_env_locked': pinned.contains('backup_retention_gb'),
    'dir_env_locked': pinned.contains('backup_dir'),
  };

  http.Response? handle(http.Request r) {
    final path = r.url.path;
    if (path == '/api/logs') return _logs(r.url.queryParameters);
    if (!path.startsWith('/api/backups')) return null;
    switch ((r.method, path)) {
      case ('GET', '/api/backups'):
        final sorted = [...backups]
          ..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
        return _json({
          'backups': sorted,
          'directory': directory,
          'total_bytes': backups.fold<int>(0, (n, b) => n + (b['size_bytes']! as int)),
          'includes_database': includesDatabase,
        });
      case ('POST', '/api/backups'):
        addBackup('new${++_seq}', at: DateTime.now());
        return _json(backups.last);
      case ('GET', '/api/backups/settings'):
        return _json(_settingsOut());
      case ('PUT', '/api/backups/settings'):
        final body = (jsonDecode(r.body) as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in body.entries) {
          if (value == null) continue;
          if (pinned.contains(key)) return _refused('$key is set by the environment');
          if (key == 'backup_schedule' &&
              !const {'off', 'hourly', 'daily', 'weekly'}.contains(value)) {
            return _refused('backup_schedule must be off, hourly, daily or weekly');
          }
          if (key == 'backup_dir') {
            final dir = '$value'.isEmpty ? '/data/backups' : '$value';
            if (!folders.contains(dir)) return _refused('Backup folder $dir does not exist.');
            settings[key] = dir;
            directory = dir;
            continue;
          }
          settings[key] = value;
        }
        return _json(_settingsOut());
    }
    final download = RegExp(r'^/api/backups/([^/]+)/download$').firstMatch(path);
    if (download != null) {
      final b = backups.where((b) => b['id'] == download.group(1)).firstOrNull;
      if (b == null) return _refused('Backup not found', 404);
      return http.Response(
        'PK-zip-bytes',
        200,
        headers: {'content-disposition': 'attachment; filename="${b['filename']}"'},
      );
    }
    final one = RegExp(r'^/api/backups/([^/]+)$').firstMatch(path);
    if (one != null && r.method == 'DELETE') {
      final before = backups.length;
      backups.removeWhere((b) => b['id'] == one.group(1));
      if (backups.length == before) return _refused('Backup not found', 404);
      return _json({'status': 'ok'});
    }
    return null;
  }

  http.Response _logs(Map<String, String> q) {
    asked.add(q);
    final min = _rank[(q['level'] ?? 'info').toUpperCase()] ?? 20;
    final user = q['user'];
    final kept = [
      for (final l in lines)
        if ((_rank[l['level']] ?? 0) >= min && (user == null || l['user'] == user)) l,
    ];
    final limit = int.parse(q['limit'] ?? '1000');
    List<Map<String, Object?>> page;
    if (q['after_seq'] case final after?) {
      page = [
        for (final l in kept)
          if ((l['seq']! as int) > int.parse(after)) l,
      ];
    } else {
      final offset = int.parse(q['offset'] ?? '0');
      final end = kept.length - offset;
      page = end <= 0 ? [] : kept.sublist((end - limit).clamp(0, end), end);
    }
    return _json({
      'entries': page,
      'total': kept.length,
      'max_seq': lines.isEmpty ? 0 : lines.last['seq'],
      'level': q['level'] ?? 'info',
      'limit': limit,
      'offset': int.parse(q['offset'] ?? '0'),
      'user': user,
      'users': {
        for (final l in lines)
          if (l['user'] != null) l['user'],
      }.toList()..sort(),
    });
  }
}

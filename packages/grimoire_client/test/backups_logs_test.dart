import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('sizes and ages read as people say them', () {
    expect(formatBytes(null), '0 B');
    expect(formatBytes(0), '0 B');
    expect(formatBytes(900), '900 B');
    expect(formatBytes(2048), '2 KB');
    expect(formatBytes(5 * 1024 * 1024 + 300000), '5.3 MB');
    expect(formatBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
    final now = DateTime(2026, 12, 21, 12);
    expect(backupAge(now.subtract(const Duration(seconds: 20)), now), 'just now');
    expect(backupAge(now.subtract(const Duration(minutes: 1)), now), '1 minute ago');
    expect(backupAge(now.subtract(const Duration(minutes: 45)), now), '45 minutes ago');
    expect(backupAge(now.subtract(const Duration(hours: 3)), now), '3 hours ago');
    expect(backupAge(now.subtract(const Duration(days: 1, hours: 2)), now), '1 day ago');
  });

  test('backup pins, by setting', () {
    final s = BackupSettingsResponse.fromJson({
      'retention_gb_env_locked': true,
      'dir_env_locked': true,
    });
    expect(backupPinned(s, 'backup_retention_gb'), isTrue);
    expect(backupPinned(s, 'backup_dir'), isTrue);
    expect(backupPinned(s, 'backup_schedule'), isFalse);
    expect(backupPins['backup_dir'], 'BACKUP_DIR');
  });

  test('log lines: their time, and a search through them', () {
    expect(logTime('2026-12-21T14:03:22.514123'), '14:03:22.514');
    expect(logTime('odd'), 'odd');
    LogEntry line(String m) => LogEntry.fromJson({
      'seq': 1,
      'timestamp': '',
      'level': 'INFO',
      'logger': 'x',
      'message': m,
    });
    final lines = [line('Scan started'), line('GET /api/books'), line('scan done')];
    expect(matching(lines, 'SCAN').map((e) => e.message), ['Scan started', 'scan done']);
    expect(matching(lines, ''), lines);
    expect(matchAt('Hello World', 'world'), 6);
    expect(matchAt('Hello', ''), -1);
    expect(logLevels.first, 'debug');
  });

  test('client: backups and logs', () async {
    final sent = <(String, String, Object?)>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://grimoire.example'),
      httpClient: MockClient((r) async {
        sent.add((
          r.method,
          '${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}',
          r.body.isEmpty ? null : jsonDecode(r.body),
        ));
        final item = {
          'id': 'b1',
          'filename': 'grimoire-backup.zip',
          'size_bytes': 10,
          'created_at': '2026-12-21T03:00:00',
          'version': '1.12.1',
        };
        return switch ((r.method, r.url.path)) {
          ('GET', '/api/backups') => _json({
            'backups': [item],
            'directory': '/data/backups',
            'total_bytes': 10,
            'includes_database': true,
          }),
          ('POST', '/api/backups') => _json(item),
          ('GET' || 'PUT', '/api/backups/settings') => _json({'backup_schedule': 'daily'}),
          ('GET', '/api/backups/b1/download') => http.Response(
            'zip',
            200,
            headers: {'content-disposition': 'attachment; filename="grimoire-backup.zip"'},
          ),
          ('GET', '/api/logs') => _json({
            'entries': [
              {
                'seq': 7,
                'timestamp': 't',
                'level': 'INFO',
                'logger': 'g',
                'message': 'hi',
                'user': 'sam',
              },
            ],
            'total': 1,
            'max_seq': 7,
            'level': 'info',
            'limit': 1000,
            'offset': 0,
            'users': ['sam'],
          }),
          _ => _json({'status': 'ok'}),
        };
      }),
    );
    final list = await client.backups();
    expect(list.backups.single.version, '1.12.1');
    expect((await client.createBackup()).id, 'b1');
    expect((await client.backupSettings()).backupSchedule, 'daily');
    await client.saveBackupSettings({'backup_schedule': 'weekly', 'backup_dir': ''});
    final download = await client.streamBackup('b1');
    expect(download.filename, 'grimoire-backup.zip');
    expect(utf8.decode(await download.bytes.expand((c) => c).toList()), 'zip');
    await client.deleteBackup('b1');
    final logs = await client.logs(level: 'warning', user: 'sam');
    expect(logs.entries.single.user, 'sam');
    await client.logs(afterSeq: 7);
    await client.logs(limit: 500, offset: 1000, user: '');
    expect(sent.map((s) => '${s.$1} ${s.$2}'), [
      'GET /api/backups',
      'POST /api/backups',
      'GET /api/backups/settings',
      'PUT /api/backups/settings',
      'GET /api/backups/b1/download',
      'DELETE /api/backups/b1',
      'GET /api/logs?level=warning&limit=1000&offset=0&user=sam',
      'GET /api/logs?level=info&limit=1000&after_seq=7',
      'GET /api/logs?level=info&limit=500&offset=1000',
    ]);
    expect(sent[3].$3, {'backup_schedule': 'weekly', 'backup_dir': ''});
  });
}

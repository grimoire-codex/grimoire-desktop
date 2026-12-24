import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/settings_helpers.dart';

Finder nav(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_NavItem'),
  matching: find.text(label),
);

/// The log lines on screen, by message.
List<String> shownLines(WidgetTester tester) => [
  for (final t in tester.widgetList<SelectableText>(
    find.descendant(of: find.byKey(const Key('log-lines')), matching: find.byType(SelectableText)),
  ))
    t.textSpan!.toPlainText(),
];

void main() {
  testWidgets('Sidebar, Backups and Logs are the admin\'s alone', (tester) async {
    final player = server(role: 'player');
    await open(tester, player);
    for (final area in ['sidebar', 'backups', 'logs']) {
      expect(find.byKey(Key('area-$area')), findsNothing);
    }
    expect(player.requests.where((r) => r.url.path.startsWith('/api/backups')), isEmpty);
  });

  testWidgets('hiding a sidebar section hides it here too', (tester) async {
    final s = server();
    await open(tester, s, area: 'sidebar');
    expect(nav('Maps'), findsOneWidget);
    await tapKey(tester, 'switch-hide_maps');
    expectWrote(s, 'PATCH /api/settings', {'hide_maps': true});
    expect(nav('Maps'), findsNothing);
    await tapKey(tester, 'switch-hide_campaigns');
    expect(nav('Campaigns'), findsNothing);
    expect(nav('Characters'), findsNothing, reason: 'they go with campaigns, as on the web');
    await tapKey(tester, 'switch-hide_library');
    await tapKey(tester, 'switch-hide_armory');
    expect(nav('Library'), findsNothing);
    expect(nav('Armory'), findsNothing);
    expect(nav('Settings'), findsOneWidget);
    await tapKey(tester, 'switch-hide_maps');
    expect(nav('Maps'), findsOneWidget);
  });

  testWidgets('the default sidebar stats, chosen and saved', (tester) async {
    final s = server();
    await open(tester, s, area: 'sidebar');
    final save = find.byKey(const Key('default-stats-save'));
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.byKey(const Key('stat-chosen-maps')), findsOneWidget);
    await tapKey(tester, 'stat-maps');
    await tapKey(tester, 'stat-up-books');
    await tapKey(tester, 'area-backups');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'default-stats-save');
    expectWrote(s, 'PATCH /api/settings', {
      'sidebar_stats': ['books', 'game_systems'],
    });
    expect(find.text('Default stats saved.'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tapKey(tester, 'area-backups');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
  });

  testWidgets('backups: listed newest first, made, downloaded and deleted', (tester) async {
    final s = server();
    final now = DateTime.now();
    s.ops
      ..addBackup('old', at: now.subtract(const Duration(days: 3)), size: 3 * 1024 * 1024)
      ..addBackup('recent', at: now.subtract(const Duration(hours: 2)), size: 1024 * 1024);
    final saved = <String>[];
    await open(
      tester,
      s,
      area: 'backups',
      saveStream: (name, open) async {
        final download = await open();
        saved.add('$name ${utf8.decode(await download.bytes.expand((c) => c).toList())}');
        return '/Users/me/Downloads/$name';
      },
    );
    expect(find.byKey(const Key('backup-no-database')), findsNothing);
    final rows = [
      for (final id in ['recent', 'old']) tester.getTopLeft(find.byKey(Key('backup-$id'))).dy,
    ];
    expect(rows.first < rows.last, isTrue);
    expect(find.text('2 hours ago · 1.0 MB · v1.12.1'), findsOneWidget);
    expect(find.text('3 days ago · 3.0 MB · v1.12.1'), findsOneWidget);
    expect(find.text('2 backups, 4.0 MB total\nStored in /data/backups'), findsOneWidget);

    await tapKey(tester, 'backup-download-recent');
    expect(saved, ['grimoire-backup-recent.zip PK-zip-bytes']);
    expect(find.text('Saved to /Users/me/Downloads/grimoire-backup-recent.zip'), findsOneWidget);

    await tapKey(tester, 'backup-create');
    expect(writes(s).last.$1, 'POST /api/backups');
    expect(find.textContaining('3 backups'), findsOneWidget);

    await tapKey(tester, 'backup-delete-old');
    expect(find.textContaining('This can\'t be undone.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).last.$1, 'DELETE /api/backups/old');
    expect(find.byKey(const Key('backup-old')), findsNothing);
  });

  testWidgets('on PostgreSQL, a backup says it holds no database', (tester) async {
    final s = server();
    s.ops.includesDatabase = false;
    await open(tester, s, area: 'backups');
    expect(find.byKey(const Key('backup-no-database')), findsOneWidget);
    expect(find.text('No backups yet.'), findsOneWidget);
  });

  testWidgets('automatic backups: when, how many, and where', (tester) async {
    final s = server();
    await open(tester, s, area: 'backups');
    final save = find.byKey(const Key('backup-save'));
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(
      tester.widget<TextField>(find.byKey(const Key('backup_retention_count'))).controller!.text,
      '7',
    );

    await tester.ensureVisible(find.byKey(const Key('backup-interval')));
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('backup-interval')),
        matching: find.text('Every week'),
      ),
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'backup-weekday-0');
    await tester.enterText(find.byKey(const Key('backup-time')), '06:05');
    await tester.enterText(find.byKey(const Key('backup_retention_count')), '14');
    await tester.enterText(find.byKey(const Key('backup_dir')), '/mnt/nas/backups');
    await tester.pumpAndSettle();
    await tapKey(tester, 'area-logs');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'backup-save');
    // testApp's UTC+9: Monday 06:05 is Sunday 21:05 in UTC.
    expectWrote(s, 'PUT /api/backups/settings', {
      'backup_schedule_hour': 21,
      'backup_schedule_minute': 5,
      'backup_schedule_weekday': 6,
      'backup_schedule': 'weekly',
      'backup_retention_count': 14,
      'backup_retention_gb': 0,
      'backup_dir': '/mnt/nas/backups',
    });
    expect(find.text('Backup settings saved.'), findsOneWidget);
    // The list follows the backups to their new folder.
    expect(find.textContaining('/mnt/nas/backups'), findsWidgets);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(
      tester.widget<TextField>(find.byKey(const Key('backup-time'))).controller!.text,
      '06:05',
    );
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('backup-weekday-0'))).selected, isTrue);

    await tester.enterText(find.byKey(const Key('backup_dir')), '/nowhere');
    await tester.pumpAndSettle();
    await tapKey(tester, 'backup-save');
    expect(find.text('Not saved - Backup folder /nowhere does not exist.'), findsOneWidget);
  });

  testWidgets('pinned backup settings are shown, and never sent', (tester) async {
    final s = server();
    s.ops.pinned.addAll(['backup_schedule', 'backup_dir']);
    s.ops.settings['backup_schedule'] = 'daily';
    await open(tester, s, area: 'backups');
    await tester.ensureVisible(find.byKey(const Key('backup-pin-backup_schedule')));
    expect(find.text('Set by BACKUP_SCHEDULE'), findsOneWidget);
    expect(find.text('Set by BACKUP_DIR'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('backup_dir'))).enabled, isFalse);
    await tester.enterText(find.byKey(const Key('backup-time')), '04:30');
    await tester.pumpAndSettle();
    await tapKey(tester, 'backup-save');
    final body = writes(s).last.$2! as Map;
    expect(body.containsKey('backup_schedule'), isFalse);
    expect(body.containsKey('backup_dir'), isFalse);
    expect(body['backup_schedule_hour'], 19);
  });

  testWidgets('the log: by level, searched, followed live, paused, and read back', (tester) async {
    final s = server();
    s.ops
      ..log('DEBUG', 'cache warm')
      ..log('INFO', 'Scan started', user: 'gm')
      ..log('WARNING', 'Slow page render', user: 'sam')
      ..log('INFO', 'Scan done');
    await open(tester, s, area: 'logs');
    expect(s.ops.asked.first, {'level': 'info', 'limit': '1000', 'offset': '0'});
    expect(shownLines(tester), ['Scan started', 'Slow page render', 'Scan done']);
    expect(find.text('WARNING'), findsWidgets);

    // Searching keeps the lines that hold it.
    await tester.enterText(find.byKey(const Key('log-search')), 'scan');
    await tester.pumpAndSettle();
    expect(shownLines(tester), ['Scan started', 'Scan done']);
    await tester.enterText(find.byKey(const Key('log-search')), 'nothing like it');
    await tester.pumpAndSettle();
    expect(find.text('No lines matching "nothing like it"'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('log-search')), '');
    await tester.pumpAndSettle();

    // New lines arrive each second.
    s.ops.log('ERROR', 'Disk full');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(shownLines(tester).last, 'Disk full');
    expect(s.ops.asked.last['after_seq'], '4');

    // Paused, they wait.
    await tapKey(tester, 'log-live');
    expect(find.text('Paused'), findsOneWidget);
    s.ops.log('INFO', 'While paused');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(shownLines(tester).contains('While paused'), isFalse);
    await tapKey(tester, 'log-live');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(shownLines(tester).last, 'While paused');

    // A level up reads again.
    await tester.tap(
      find.descendant(of: find.byKey(const Key('log-level')), matching: find.text('WARNING')),
    );
    await tester.pumpAndSettle();
    expect(shownLines(tester), ['Slow page render', 'Disk full']);
    await tester.tap(
      find.descendant(of: find.byKey(const Key('log-level')), matching: find.text('DEBUG')),
    );
    await tester.pumpAndSettle();
    expect(shownLines(tester).first, 'cache warm');
  });

  testWidgets('the log narrowed to one user, and widened again', (tester) async {
    final s = server();
    s.ops
      ..log('INFO', 'gm opened a book', user: 'gm')
      ..log('INFO', 'sam signed in', user: 'sam');
    await open(tester, s, area: 'logs');
    await tapKey(tester, 'log-user-2');
    expect(s.ops.asked.last['user'], 'sam');
    expect(shownLines(tester), ['sam signed in']);
    expect(find.text('Showing only sam\'s lines.'), findsOneWidget);
    await tapKey(tester, 'log-all-users');
    expect(s.ops.asked.last.containsKey('user'), isFalse);
    expect(shownLines(tester), ['gm opened a book', 'sam signed in']);
  });

  testWidgets('older lines are read on request', (tester) async {
    final s = server();
    for (var i = 1; i <= 1200; i++) {
      s.ops.log('INFO', 'line $i');
    }
    await open(tester, s, area: 'logs');
    // The newest line is in view; the older ones are up at the top.
    await tester.scrollUntilVisible(
      find.byKey(const Key('log-older')),
      -2000,
      // The list's own; each selectable line holds one too.
      scrollable: find
          .descendant(of: find.byKey(const Key('log-lines')), matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('↑ 200 older lines - read more'), findsOneWidget);
    await tester.tap(find.byKey(const Key('log-older')));
    await tester.pumpAndSettle();
    // The read back, not a live poll that may have come after it.
    expect(s.ops.asked.where((q) => q['offset'] == '1000').single, {
      'level': 'info',
      'limit': '200',
      'offset': '1000',
    });
    expect(find.byKey(const Key('log-older')), findsNothing);
    final lines = tester.widget<ListView>(find.byKey(const Key('log-lines')));
    expect((lines.childrenDelegate as SliverChildBuilderDelegate).childCount, 1201);
  });

  testWidgets('a user\'s activity leads to their lines in the log', (tester) async {
    final s = server();
    s.ops
      ..log('INFO', 'gm opened a book', user: 'gm')
      ..log('INFO', 'sam signed in', user: 'sam');
    await open(tester, s, area: 'people');
    await tapKey(tester, 'user-row-u2');
    await tapKey(tester, 'user-logs-u2');
    expect(find.byKey(const Key('section-logs')), findsOneWidget);
    expect(s.ops.asked.last['user'], 'sam');
    expect(shownLines(tester), ['sam signed in']);
  });

  testWidgets('an empty log says so', (tester) async {
    final s = server();
    await open(tester, s, area: 'logs');
    expect(find.text('No lines at info or above.'), findsOneWidget);
  });
}

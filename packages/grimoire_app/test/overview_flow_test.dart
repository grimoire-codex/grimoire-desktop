import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_catalogue.dart';
import 'support/settings_helpers.dart';

/// The text of every line on overview row [area], in order.
List<String> row(WidgetTester tester, String area) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: find.byKey(Key('overview-$area')), matching: find.byType(Text)),
  ))
    t.data ?? '',
];

void main() {
  testWidgets('anyone but an admin lands on their account, with no Overview', (tester) async {
    final player = server(role: 'player');
    await open(tester, player, area: '');
    expect(find.byKey(const Key('section-profile')), findsOneWidget);
    expect(find.byKey(const Key('area-overview')), findsNothing);
    expect(find.byKey(const Key('quick-rescan')), findsNothing);
    expect(
      player.requests.where((r) => r.url.path == '/api/users' || r.url.path == '/api/addons'),
      isEmpty,
    );
  });

  testWidgets('an admin lands on the Overview', (tester) async {
    final s = server();
    await open(tester, s, area: '');
    expect(find.byKey(const Key('section-overview')), findsOneWidget);
    expect(find.byKey(const Key('section-profile')), findsNothing);
  });

  testWidgets('a quiet server, line by line', (tester) async {
    final s = server();
    s.people.addGuest('g1', 'Pip', campaign: 'Saltmarsh');
    await open(tester, s, area: 'overview');
    expect(row(tester, 'library'), [
      'Library',
      'Watching for changes',
      'No scheduled rescan',
      'Open',
    ]);
    // Nothing backed up yet is worth doing something about.
    expect(row(tester, 'backups'), [
      'Backups',
      'No backups yet',
      '0 backups kept · Manual only',
      'Open',
    ]);
    expect(row(tester, 'sign-in'), ['Sign-in', 'Password only', 'Guest codes off', 'Open']);
    expect(row(tester, 'people'), ['People', '3 users', '1 guest', 'Open']);
    expect(row(tester, 'addons'), ['Add-ons', '0 add-ons installed', 'Open']);
    expect(row(tester, 'catalogue'), [
      'Grimoire Codex DB',
      'Connected',
      'https://db.grimoirecodex.org',
      'Open',
    ]);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(writes(s), isEmpty, reason: 'looking changes nothing');
  });

  testWidgets('what wants attention, and schedules in this computer\'s time', (tester) async {
    final s = server();
    // Stored in UTC; the tests run nine hours ahead.
    s.settings.values
      ..['rescan_schedule_enabled'] = true
      ..['rescan_schedule_interval'] = 'weekly'
      ..['rescan_schedule_weekday'] = 6
      ..['rescan_schedule_hour'] = 20
      ..['rescan_schedule_minute'] = 30
      ..['library_watch_enabled'] = true
      ..['library_watch_state'] = {'state': 'unavailable', 'detail': 'inotify limit reached'}
      ..['oidc_enabled'] = true;
    s.guestAccess = true;
    s.ops.settings
      ..['backup_schedule'] = 'daily'
      ..['backup_schedule_hour'] = 18;
    s.ops.addBackup('old', at: DateTime.now().subtract(const Duration(days: 3)));
    s.ops.addBackup('new', at: DateTime.now().subtract(const Duration(hours: 2)));
    s.catalogue
      ..installed['isbn'] = {...FakeCatalogue.addon('isbn', 'ISBN lookup'), 'enabled': true}
      ..installed['wiki'] = {...FakeCatalogue.addon('wiki', 'Wiki scraper'), 'enabled': true}
      ..available.add(FakeCatalogue.addon('wiki', 'Wiki scraper', version: '1.1.0'))
      ..codexEnabled = false;
    await open(tester, s, area: 'overview');

    expect(row(tester, 'library'), [
      'Library',
      'Not watching for changes',
      'Rescanned every Monday at 05:30',
      "Watching isn't working: inotify limit reached",
      'Open',
    ]);
    expect(row(tester, 'backups'), [
      'Backups',
      'Last backup 2 hours ago',
      '2 backups kept · Automatic, every day at 03:00',
      'Open',
    ]);
    expect(row(tester, 'sign-in'), [
      'Sign-in',
      'Password and single sign-on',
      'Guest codes allowed',
      "Single sign-on is on but isn't fully set up",
      'Open',
    ]);
    expect(row(tester, 'addons'), ['Add-ons', '2 add-ons installed', '1 update available', 'Open']);
    // The Codex isn't turned on, so it has no line.
    expect(find.byKey(const Key('overview-catalogue')), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsNWidgets(3));
  });

  testWidgets('a line that cannot be read says so, and the others stand', (tester) async {
    final s = server();
    s.failing.addAll({'/api/addons', '/api/users/guests', '/api/backups/settings'});
    s.ops.addBackup('one', at: DateTime.now().subtract(const Duration(minutes: 5)));
    await open(tester, s, area: 'overview');
    expect(row(tester, 'addons'), ['Add-ons', "Couldn't load this.", 'Open']);
    // Without the guests, just the users; without the schedule, no guess at it.
    expect(row(tester, 'people'), ['People', '3 users', 'Open']);
    expect(row(tester, 'backups'), [
      'Backups',
      'Last backup 5 minutes ago',
      '1 backup kept',
      'Open',
    ]);
    expect(row(tester, 'sign-in'), ['Sign-in', 'Password only', 'Guest codes off', 'Open']);
  });

  testWidgets('each line opens the settings behind it', (tester) async {
    final s = server();
    await open(tester, s, area: 'overview');
    await tapKey(tester, 'overview-open-people');
    expect(find.byKey(const Key('user-u2')), findsOneWidget);

    await tapKey(tester, 'area-overview');
    await tapKey(tester, 'overview-open-sign-in');
    expect(find.byKey(const Key('section-password-sign-in')), findsOneWidget);
    await tapKey(tester, 'area-overview');
    await tapKey(tester, 'overview-open-catalogue');
    expect(find.byKey(const Key('section-codex')), findsOneWidget);
  });

  testWidgets('a rescan started from any server area, followed and stopped', (tester) async {
    final s = server();
    await open(tester, s, area: 'overview');
    String quick() => tester
        .widgetList<Text>(
          find.descendant(of: find.byKey(const Key('quick-rescan')), matching: find.byType(Text)),
        )
        .single
        .data!;
    expect(quick(), 'Rescan library');

    await tapKey(tester, 'quick-rescan');
    await tapKey(tester, 'rescan-mode-missing');
    await tapKey(tester, 'rescan-start');
    expect(s.tools.rescans, ['missing']);
    expect(quick(), 'Scanning… 0%');
    // The Library line shows it too, in place of the watcher.
    expect(row(tester, 'library')[1], 'Scanning… 0%');
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('quick-rescan'))).onPressed, isNull);

    // Still there in another server area, and stopped from it.
    await tapKey(tester, 'area-people');
    expect(quick(), 'Scanning… 0%');
    await tapKey(tester, 'quick-rescan-stop');
    expect(writes(s).last.$1, 'POST /api/cancel-scan');
  });

  testWidgets('a rescan the server refuses says why', (tester) async {
    final s = server();
    s.failing.add('/api/rescan');
    await open(tester, s, area: 'overview');
    await tapKey(tester, 'quick-rescan');
    await tapKey(tester, 'rescan-start');
    expect(find.byKey(const Key('quick-rescan-error')), findsOneWidget);
    expect(find.text('Something broke'), findsOneWidget);
    expect(find.byKey(const Key('quick-rescan-stop')), findsNothing);
  });

  testWidgets('the quick rescan waits for word on the scan', (tester) async {
    final s = server();
    s.failing.add('/api/scan-status');
    await open(tester, s, area: 'overview');
    // With no word on the scan yet, it can't be started.
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('quick-rescan'))).onPressed, isNull);
  });
}

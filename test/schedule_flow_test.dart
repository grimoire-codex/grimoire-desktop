import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/widgets/open_url.dart';
import 'package:grimoire_desktop/widgets/save_file.dart';

import 'support/fakes.dart';

/// Opens campaign [id] in a window tall enough to show the whole page.
Future<void> openCampaign(
  WidgetTester tester,
  FakeGrimoire s,
  String id, {
  SaveBytes? saveBytes,
  OpenUrl? openUrl,
  String? timeZone = 'America/Vancouver',
  bool archived = false,
}) async {
  tester.view.physicalSize = const Size(1400, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'home.example': s},
      saveBytes: saveBytes,
      openUrl: openUrl,
      timeZone: timeZone,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  if (archived) {
    await tester.tap(find.byKey(const Key('show-archived')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('campaign-$id')));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// The last campaign write: its method and path, and its JSON body.
void expectWrite(FakeGrimoire s, String call, [Map<String, Object?>? body]) {
  expect(s.campaignWrites.last.$1, call);
  if (body != null) expect(s.campaignWrites.last.$2, body);
}

/// A running weekly schedule on campaign [id]: Fridays, from Jan 1 2027.
void weekly(FakeGrimoire s, String id, {bool enabled = true, String zone = 'America/Vancouver'}) =>
    s.schedules[id] = {
      'definition': {
        'frequency': 'weekly',
        'days': [4],
        'time_local': '19:30',
        'timezone': zone,
        'time_model': 'local',
      },
      'enabled': enabled,
      'next_sessions': enabled ? ['2027-01-01', '2027-01-08', '2027-01-15'] : <String>[],
    };

FakeGrimoire table({bool archived = false, Map<String, Object?>? me}) {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign(
        'c1',
        name: 'Fridays',
        archived: archived,
        players: [
          FakeGrimoire.player('p1'),
          FakeGrimoire.player('p2', status: 'invited'),
        ],
      ),
    );
  if (me != null) s.me = me;
  return s;
}

const player1 = {'id': 'p1', 'username': 'p1', 'role': 'player', 'campaign_access': true};

void main() {
  testWidgets('a GM sets up a weekly schedule and the page shows it', (tester) async {
    final s = table();
    await openCampaign(tester, s, 'c1');
    expect(find.textContaining('No schedule yet'), findsOneWidget);

    await tapKey(tester, 'schedule-edit');
    expect(find.text('Set up a schedule'), findsWidgets);
    expect(find.text('Days and times are in America/Vancouver.'), findsOneWidget);

    // Nothing picked yet: saving says why and sends nothing.
    final writes = s.campaignWrites.length;
    await tapKey(tester, 'schedule-save');
    expect(find.text('Select at least one day.'), findsOneWidget);
    expect(s.campaignWrites.length, writes);

    await tapKey(tester, 'day-4');
    await tapKey(tester, 'day-5');
    expect(find.byKey(const Key('schedule-preview')), findsOneWidget);
    await tapKey(tester, 'schedule-time');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('7:00 PM'), findsOneWidget);

    await tapKey(tester, 'schedule-save');
    expectWrite(s, 'PUT /api/campaigns/c1/schedule', {
      'days': [4, 5],
      'enabled': true,
      'frequency': 'weekly',
      'time_local': '19:00',
      'timezone': 'America/Vancouver',
    });

    const line = 'Weekly - Friday & Saturday · 7:00 PM (America/Vancouver)';
    expect(find.byKey(const Key('schedule-summary')), findsOneWidget);
    expect(find.text(line), findsOneWidget);
    expect(find.textContaining(line, findRichText: true), findsWidgets, reason: 'header line');
    expect(find.textContaining('Fri, Jan 1', findRichText: true), findsWidgets);
    // The chart: the GM and the joined player, not the invitee.
    expect(find.byKey(const Key('cell-u1-2027-01-01')), findsOneWidget);
    expect(find.byKey(const Key('cell-p1-2027-01-09')), findsOneWidget);
    expect(find.byKey(const Key('cell-p2-2027-01-01')), findsNothing);
  });

  testWidgets('monthly, rotating and custom schedules send their own fields', (tester) async {
    final s = table();
    weekly(s, 'c1');
    await openCampaign(tester, s, 'c1');

    await tapKey(tester, 'schedule-edit');
    await tapKey(tester, 'frequency-monthly');
    await tapKey(tester, 'day-6');
    await tapKey(tester, 'week--1');
    expect(find.text('Monthly'), findsWidgets);
    await tapKey(tester, 'schedule-save');
    expectWrite(s, 'PUT /api/campaigns/c1/schedule', {
      'days': [6],
      'enabled': true,
      'frequency': 'monthly',
      'monthly_week': -1,
      'time_local': '19:30',
      'timezone': 'America/Vancouver',
    });
    expect(find.textContaining('Last Sunday of the month'), findsWidgets);

    await tapKey(tester, 'schedule-edit');
    await tapKey(tester, 'frequency-rotation');
    await tapKey(tester, 'rotation-length-3');
    expect(find.text('Week 3 - off'), findsOneWidget);
    await tapKey(tester, 'rotation-1-3');
    await tapKey(tester, 'clear-time');
    await tapKey(tester, 'schedule-save');
    final rotation = s.campaignWrites.last.$2! as Map<String, Object?>;
    expect(rotation['frequency'], 'rotation');
    // Week 1 keeps the Sunday from before; week 2 gets Thursday; week 3 is off.
    expect(rotation['rotation'], [
      [6],
      [3],
      <int>[],
    ]);
    expect(rotation['days'], [3, 6]);
    expect(rotation['rotation_reference'], isoDate(DateTime.now()));
    expect(rotation.containsKey('time_local'), isFalse, reason: 'no set time');

    await tapKey(tester, 'schedule-edit');
    await tapKey(tester, 'frequency-custom');
    await tapKey(tester, 'schedule-save');
    expect(find.text('Add at least one date.'), findsOneWidget);
    await tapKey(tester, 'add-date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final today = isoDate(DateTime.now());
    expect(find.byKey(Key('remove-date-$today')), findsOneWidget);
    await tapKey(tester, 'schedule-save');
    final custom = s.campaignWrites.last.$2! as Map<String, Object?>;
    expect(custom['custom_dates'], [today]);
    expect(custom['days'], isEmpty);
    expect(custom.containsKey('rotation'), isFalse);
  });

  testWidgets('an edit keeps the zone the schedule was saved in, or moves it here', (tester) async {
    final s = table();
    weekly(s, 'c1', zone: 'Europe/Berlin');
    await openCampaign(tester, s, 'c1');
    expect(find.text('Weekly - Friday · 7:30 PM (Europe/Berlin)'), findsOneWidget);

    await tapKey(tester, 'schedule-edit');
    expect(find.text('Europe/Berlin (as saved)'), findsOneWidget);
    await tapKey(tester, 'schedule-save');
    expect((s.campaignWrites.last.$2! as Map)['timezone'], 'Europe/Berlin');

    await tapKey(tester, 'schedule-edit');
    await tapKey(tester, 'schedule-zone');
    await tester.tap(find.text('America/Vancouver (this computer)').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'schedule-save');
    expect((s.campaignWrites.last.$2! as Map)['timezone'], 'America/Vancouver');
  });

  testWidgets('pausing hides the sessions; removing clears the schedule', (tester) async {
    final s = table();
    weekly(s, 'c1');
    await openCampaign(tester, s, 'c1');
    expect(find.byKey(const Key('header-schedule')), findsOneWidget);

    await tapKey(tester, 'schedule-enabled');
    final paused = s.campaignWrites.last.$2! as Map<String, Object?>;
    expect(paused['enabled'], isFalse);
    expect(paused['days'], [4], reason: 'the definition is kept');
    expect(find.textContaining('The schedule is paused'), findsOneWidget);
    expect(find.byKey(const Key('header-schedule')), findsNothing);
    expect(find.byKey(const Key('cell-u1-2027-01-01')), findsNothing);

    await tapKey(tester, 'schedule-enabled');
    expect((s.campaignWrites.last.$2! as Map)['enabled'], isTrue);
    expect(find.byKey(const Key('cell-u1-2027-01-01')), findsOneWidget);

    await tapKey(tester, 'schedule-edit');
    await tapKey(tester, 'schedule-remove');
    await tapKey(tester, 'confirm');
    expectWrite(s, 'DELETE /api/campaigns/c1/schedule');
    expect(find.textContaining('No schedule yet'), findsOneWidget);
    expect(find.text('Set up a schedule'), findsOneWidget);
  });

  testWidgets('a player answers for themselves only', (tester) async {
    final s = table(me: player1);
    weekly(s, 'c1');
    s.answers['c1'] = {
      '2027-01-01': {'u1': 'available'},
    };
    await openCampaign(tester, s, 'c1');
    expect(find.byKey(const Key('schedule-edit')), findsNothing);
    expect(find.byKey(const Key('schedule-enabled')), findsNothing);
    expect(find.byKey(const Key('date-2027-01-01')), findsNothing, reason: 'no cancelling');
    expect(
      find.descendant(of: find.byKey(const Key('campaign-schedule')), matching: find.text('(you)')),
      findsOneWidget,
    );

    // The GM's cell is shown, not offered.
    final gmCell = find.byKey(const Key('cell-u1-2027-01-01'));
    expect(
      find.descendant(of: gmCell, matching: find.byType(PopupMenuButton<String>)),
      findsNothing,
    );

    await tapKey(tester, 'cell-p1-2027-01-08');
    await tapKey(tester, 'status-unavailable');
    expectWrite(s, 'PUT /api/campaigns/c1/availability/2027-01-08', {'status': 'unavailable'});
    expect(s.answers['c1']!['2027-01-08'], {'p1': 'unavailable'});
  });

  testWidgets('the GM answers for a player and calls a session off and on', (tester) async {
    final s = table();
    weekly(s, 'c1');
    // The server keeps naming a called-off date as the next session.
    s.campaigns.first['next_session'] = '2027-01-08';
    await openCampaign(tester, s, 'c1');

    await tapKey(tester, 'cell-p1-2027-01-01');
    await tapKey(tester, 'status-tentative');
    expectWrite(s, 'PUT /api/campaigns/c1/availability/2027-01-01', {
      'status': 'tentative',
      'user_id': 'p1',
    });
    await tapKey(tester, 'cell-u1-2027-01-01');
    await tapKey(tester, 'status-available');
    expectWrite(s, 'PUT /api/campaigns/c1/availability/2027-01-01', {'status': 'available'});
    expect(
      find.byTooltip('1 available, 1 tentative, 0 unavailable, 0 not answered'),
      findsOneWidget,
    );

    await tapKey(tester, 'date-2027-01-08');
    await tapKey(tester, 'toggle-cancelled');
    expectWrite(s, 'PUT /api/campaigns/c1/availability/2027-01-08/cancel');
    expect(find.text('Cancelled'), findsWidgets);
    expect(find.textContaining('Jan 8 (cancelled)', findRichText: true), findsOneWidget);
    final cell = find.byKey(const Key('cell-p1-2027-01-08'));
    expect(
      find.descendant(of: cell, matching: find.byType(PopupMenuButton<String>)),
      findsNothing,
      reason: 'a cancelled session takes no answers',
    );

    await tapKey(tester, 'date-2027-01-08');
    expect(find.text('Restore this session'), findsOneWidget);
    await tapKey(tester, 'toggle-cancelled');
    expect(s.cancelled['c1'], isEmpty);
    expect(find.textContaining('(cancelled)', findRichText: true), findsNothing);
  });

  testWidgets('an archived campaign shows its schedule read-only', (tester) async {
    final s = table(archived: true);
    weekly(s, 'c1');
    await openCampaign(tester, s, 'c1', archived: true);
    expect(find.byKey(const Key('schedule-summary')), findsOneWidget);
    expect(find.byKey(const Key('schedule-edit')), findsNothing);
    expect(find.byKey(const Key('schedule-enabled')), findsNothing);
    expect(find.byKey(const Key('date-2027-01-01')), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsOneWidget, reason: 'only the calendar menu');
  });

  testWidgets('players see nothing of a paused or missing schedule; personal campaigns have none', (
    tester,
  ) async {
    final s = table(me: player1)
      ..campaigns.add(FakeGrimoire.campaign('solo', name: 'Solo', owner: 'p1', group: false));
    weekly(s, 'c1', enabled: false);
    await openCampaign(tester, s, 'c1');
    expect(find.byKey(const Key('campaign-schedule')), findsNothing);

    s.schedules.remove('c1');
    await tester.tap(find.text('Campaigns').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'campaign-c1');
    expect(find.byKey(const Key('campaign-schedule')), findsNothing);

    await tester.tap(find.text('Campaigns').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'campaign-solo');
    expect(find.byKey(const Key('campaign-schedule')), findsNothing);
  });

  testWidgets('the calendar menu saves an .ics file and manages feed links', (tester) async {
    final s = table();
    weekly(s, 'c1');
    final saved = <String, Uint8List>{};
    final opened = <Uri>[];
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await openCampaign(
      tester,
      s,
      'c1',
      saveBytes: (name, bytes) async {
        saved[name] = bytes;
        return '/tmp/$name';
      },
      openUrl: (url) async {
        opened.add(url);
        return true;
      },
    );

    await tapKey(tester, 'calendar-menu');
    await tapKey(tester, 'calendar-download');
    expect(String.fromCharCodes(saved['Fridays.ics']!), startsWith('BEGIN:VCALENDAR'));
    expect(find.text('Saved to /tmp/Fridays.ics'), findsOneWidget);

    await tapKey(tester, 'calendar-menu');
    await tapKey(tester, 'calendar-subscribe');
    expect(find.byKey(const Key('url-all')), findsNothing);
    await tapKey(tester, 'calendar-create');
    expectWrite(s, 'POST /api/campaigns/calendar/subscription');
    final token = s.calendarToken!;
    expect(
      find.text('https://grimoire.example/api/campaigns/calendar/$token/c1.ics'),
      findsOneWidget,
    );
    expect(
      find.text('https://grimoire.example/api/campaigns/calendar/$token/all.ics'),
      findsOneWidget,
    );

    await tapKey(tester, 'copy-campaign');
    expect(copied, 'https://grimoire.example/api/campaigns/calendar/$token/c1.ics');
    await tapKey(tester, 'add-all');
    expect(
      opened.single.toString(),
      'webcal://grimoire.example/api/campaigns/calendar/$token/all.ics',
    );

    await tapKey(tester, 'calendar-create');
    expect(find.text('Make a new link?'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(s.calendarToken, isNot(token));

    await tapKey(tester, 'calendar-revoke');
    await tapKey(tester, 'confirm');
    expectWrite(s, 'DELETE /api/campaigns/calendar/subscription');
    expect(find.byKey(const Key('url-all')), findsNothing);
    expect(find.text('Get a link'), findsOneWidget);
  });

  testWidgets('the campaigns list offers the all-campaigns feed, and says when BASE_URL is unset', (
    tester,
  ) async {
    final s = table()..calendarBaseUrl = false;
    useDesktopWindow(tester);
    final store = MemorySourceStore([remoteSource('a', 'home.example')], 'a');
    await tester.pumpWidget(testApp(store: store, servers: {'home.example': s}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Campaigns'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'calendar-menu');
    expect(find.byKey(const Key('calendar-download')), findsNothing);
    await tapKey(tester, 'calendar-subscribe');
    expect(find.byKey(const Key('calendar-base-url')), findsOneWidget);
    expect(find.byKey(const Key('calendar-create')), findsNothing);
  });

  testWidgets('without a readable time zone the schedule says so', (tester) async {
    final s = table();
    await openCampaign(tester, s, 'c1', timeZone: null);
    await tapKey(tester, 'schedule-edit');
    expect(find.textContaining('could not be read'), findsOneWidget);
    await tapKey(tester, 'day-1');
    await tapKey(tester, 'schedule-save');
    expect((s.campaignWrites.last.$2! as Map).containsKey('timezone'), isFalse);
  });
}

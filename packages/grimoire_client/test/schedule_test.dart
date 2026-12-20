import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

/// Saturday. The expected dates below come from the server's own
/// `compute_next_sessions`, run with today fixed to this day.
final today = DateTime(2026, 12, 19);

ScheduleDraft draft(Map<String, Object?> json) => ScheduleDraft.fromDefinition(json);

void main() {
  group('nextDates matches the server', () {
    final cases = <String, (Map<String, Object?>, List<String>)>{
      'weekly, from today on': (
        {
          'frequency': 'weekly',
          'days': [4, 5],
        },
        ['2026-12-19', '2026-12-25', '2026-12-26', '2027-01-01', '2027-01-02', '2027-01-08'],
      ),
      'every other week, anchored ahead': (
        {
          'frequency': 'biweekly',
          'days': [2],
          'biweekly_reference': '2026-12-30',
        },
        ['2026-12-30', '2027-01-13', '2027-01-27', '2027-02-10', '2027-02-24', '2027-03-10'],
      ),
      'every other week, anchored long ago': (
        {
          'frequency': 'biweekly',
          'days': [6],
          'biweekly_reference': '2025-01-08',
        },
        ['2026-12-27', '2027-01-10', '2027-01-24', '2027-02-07', '2027-02-21', '2027-03-07'],
      ),
      'the last Friday of the month': (
        {
          'frequency': 'monthly',
          'days': [4],
          'monthly_week': -1,
        },
        ['2026-12-25', '2027-01-29', '2027-02-26', '2027-03-26', '2027-04-30', '2027-05-28'],
      ),
      'the 2nd Monday of the month': (
        {
          'frequency': 'monthly',
          'days': [0],
          'monthly_week': 2,
        },
        ['2027-01-11', '2027-02-08', '2027-03-08', '2027-04-12', '2027-05-10', '2027-06-14'],
      ),
      'a three-week rotation with a week off': (
        {
          'frequency': 'rotation',
          'days': [4, 5],
          'rotation': [
            [4],
            [5],
            <int>[],
          ],
          'rotation_reference': '2026-12-14',
        },
        ['2026-12-26', '2027-01-08', '2027-01-16', '2027-01-29', '2027-02-06', '2027-02-19'],
      ),
      'custom dates, from yesterday on': (
        {
          'frequency': 'custom',
          'custom_dates': ['2027-02-01', '2026-12-17', '2026-12-18', '2027-01-05'],
        },
        ['2026-12-18', '2027-01-05', '2027-02-01'],
      ),
    };
    for (final MapEntry(key: name, value: (json, expected)) in cases.entries) {
      test(name, () => expect(draft(json).nextDates(today: today, count: 6), expected));
    }

    test('no days, no dates', () {
      expect(const ScheduleDraft().nextDates(today: today), isEmpty);
      expect(const ScheduleDraft(frequency: 'monthly').nextDates(today: today), isEmpty);
      expect(const ScheduleDraft(frequency: 'rotation').nextDates(today: today), isEmpty);
    });
  });

  group('reading a saved definition', () {
    test('keeps every kind and fills what the kind leaves out', () {
      final d = draft({
        'frequency': 'weekly',
        'days': [5, 4, 4],
        'time_local': '19:30',
        'timezone': 'America/Vancouver',
        'time_model': 'local',
      });
      expect(d.frequency, 'weekly');
      expect(d.days, [5, 4, 4]);
      expect(d.monthlyWeek, 1);
      expect(d.rotation, [
        [4, 5],
        <int>[],
      ]);
      expect(d.timeLocal, '19:30');
      expect(d.timezone, 'America/Vancouver');
    });

    test('an unmigrated row reads its UTC clock; an unknown kind reads as weekly', () {
      final d = draft({
        'frequency': 'fortnightly',
        'days': [1],
        'time_utc': '02:30',
      });
      expect(d.frequency, 'weekly');
      expect(d.timeLocal, '02:30');
    });

    test('no definition, no draft', () {
      expect(scheduleDraftOf(const ScheduleOut()), isNull);
      expect(
        scheduleDraftOf(
          const ScheduleOut(
            definition: {
              'days': [2],
            },
          ),
        )?.days,
        [2],
      );
    });
  });

  group('editing', () {
    test('days toggle, sorted; a monthly schedule keeps one day', () {
      var d = const ScheduleDraft().toggleDay(5).toggleDay(1).toggleDay(3).toggleDay(5);
      expect(d.days, [1, 3]);
      d = d.copyWith(frequency: 'monthly').toggleDay(6);
      expect(d.days, [6]);
    });

    test('a rotation grows with weeks off and shrinks from the end', () {
      var d = const ScheduleDraft(frequency: 'rotation')
          .toggleRotationDay(1, 5)
          .toggleRotationDay(1, 2);
      expect(d.rotation, [
        <int>[],
        [2, 5],
      ]);
      d = d.withRotationLength(4);
      expect(d.rotation, [
        <int>[],
        [2, 5],
        <int>[],
        <int>[],
      ]);
      expect(d.withRotationLength(2).rotation.length, 2);
      expect(d.toggleRotationDay(1, 5).rotation[1], [2]);
    });

    test('custom dates stay sorted and unique', () {
      final d = const ScheduleDraft(frequency: 'custom')
          .addCustomDate('2027-03-01')
          .addCustomDate('2027-01-01')
          .addCustomDate('2027-03-01');
      expect(d.customDates, ['2027-01-01', '2027-03-01']);
      expect(d.removeCustomDate('2027-01-01').customDates, ['2027-03-01']);
    });

    test('the time and zone can be cleared', () {
      const d = ScheduleDraft(timeLocal: '19:00', timezone: 'Europe/Berlin');
      final cleared = d.copyWith(timeLocal: () => null);
      expect(cleared.timeLocal, isNull);
      expect(cleared.timezone, 'Europe/Berlin');
    });

    test('problems are named in the web\'s words', () {
      expect(const ScheduleDraft().problem, 'Select at least one day.');
      expect(const ScheduleDraft(frequency: 'rotation').problem, 'Select at least one day.');
      expect(const ScheduleDraft(frequency: 'custom').problem, 'Add at least one date.');
      expect(const ScheduleDraft(days: [4]).problem, isNull);
      // Days chosen under another kind do not make a rotation savable.
      expect(const ScheduleDraft(frequency: 'rotation', days: [4]).problem, isNotNull);
    });
  });

  group('saving', () {
    const all = ScheduleDraft(
      days: [4, 5],
      monthlyWeek: 3,
      rotation: [
        [1],
        [1, 4],
      ],
      customDates: ['2027-01-01'],
      timeLocal: '18:00',
      timezone: 'Europe/Berlin',
    );

    test('sends only the chosen kind\'s fields', () {
      final weekly = all.toUpsert(enabled: true, today: '2026-12-19');
      expect(weekly.frequency, 'weekly');
      expect(weekly.days, [4, 5]);
      expect(weekly.timeLocal, '18:00');
      expect(weekly.timezone, 'Europe/Berlin');
      expect(weekly.monthlyWeek, isNull);
      expect(weekly.rotation, isNull);
      expect(weekly.customDates, isNull);
      expect(weekly.biweeklyReference, isNull);

      final monthly = all.copyWith(frequency: 'monthly').toUpsert(enabled: true, today: 'x');
      expect(monthly.days, [4]);
      expect(monthly.monthlyWeek, 3);

      final rotation = all.copyWith(frequency: 'rotation').toUpsert(enabled: false, today: 'x');
      expect(rotation.days, [1, 4]);
      expect(rotation.rotation, all.rotation);
      expect(rotation.enabled, isFalse);

      final custom = all.copyWith(frequency: 'custom').toUpsert(enabled: true, today: 'x');
      expect(custom.days, isEmpty);
      expect(custom.customDates, ['2027-01-01']);
    });

    test('an unset reference date is today', () {
      expect(
        all
            .copyWith(frequency: 'biweekly')
            .toUpsert(enabled: true, today: '2026-12-19')
            .biweeklyReference,
        '2026-12-19',
      );
      expect(
        all
            .copyWith(frequency: 'rotation', rotationReference: '2026-12-07')
            .toUpsert(enabled: true, today: '2026-12-19')
            .rotationReference,
        '2026-12-07',
      );
    });
  });

  test('descriptions', () {
    expect(const ScheduleDraft(days: [4, 5]).description, 'Weekly - Friday & Saturday');
    expect(
      const ScheduleDraft(frequency: 'biweekly', days: [2]).description,
      'Every other week - Wednesday',
    );
    expect(
      const ScheduleDraft(frequency: 'monthly', days: [4], monthlyWeek: -1).description,
      'Monthly - Last Friday of the month',
    );
    expect(
      const ScheduleDraft(
        frequency: 'rotation',
        rotation: [
          [4],
          [],
        ],
      ).description,
      'Rotating - Week 1: Friday / Week 2: off',
    );
    expect(
      const ScheduleDraft(frequency: 'custom', customDates: ['2027-01-01']).description,
      'Custom dates - 1 date',
    );
    expect(const ScheduleDraft().description, 'Weekly');
  });

  test('clocks and dates', () {
    expect(parseClock('19:30'), (hour: 19, minute: 30));
    expect(parseClock('7:05:00'), (hour: 7, minute: 5));
    expect(parseClock('24:00'), isNull);
    expect(parseClock(null), isNull);
    expect(formatClock(7, 5), '07:05');
    expect(isoDate(DateTime(2027, 3, 4, 23, 59)), '2027-03-04');
    expect(parseIsoDate('2027-02-30'), isNull);
    expect(parseIsoDate('2027-02-28'), DateTime.utc(2027, 2, 28));
    expect(nthWeekdayOfMonth(2027, 2, 0, 5), isNull);
  });

  group('availability', () {
    const chart = AvailabilityOut(
      nextSessions: ['2027-01-01', '2027-01-08'],
      cancelledDates: ['2027-01-08'],
      rows: [
        AvailabilityRow(
          userId: 'gm',
          username: 'gm',
          displayName: 'Game Master',
          isOwner: true,
          dates: {'2027-01-01': AvailabilityCell(status: 'available')},
        ),
        AvailabilityRow(
          userId: 'p1',
          username: 'sam',
          displayName: ' ',
          dates: {'2027-01-01': AvailabilityCell(status: 'tentative')},
        ),
        AvailabilityRow(userId: 'p2', username: 'kim', dates: {}),
      ],
    );

    test('tallies each date', () {
      expect(availabilityTally(chart, '2027-01-01'), (
        available: 1,
        tentative: 1,
        unavailable: 0,
        unanswered: 1,
      ));
      expect(availabilityTally(chart, '2027-01-08').unanswered, 3);
    });

    test('names rows by display name, else username', () {
      expect(chart.rows.map(availabilityName), ['Game Master', 'sam', 'kim']);
    });

    test('a date is cancelled by the list or a row\'s mark', () {
      expect(isCancelledDate(chart, '2027-01-08'), isTrue);
      expect(isCancelledDate(chart, '2027-01-01'), isFalse);
      const marked = AvailabilityOut(
        rows: [
          AvailabilityRow(dates: {'2027-01-01': AvailabilityCell(isCancelled: true)}),
        ],
      );
      expect(isCancelledDate(marked, '2027-01-01'), isTrue);
    });
  });

  group('rights', () {
    CampaignOut campaign({bool locked = false, bool archived = false, bool group = true}) =>
        CampaignOut(
          id: 'c1',
          name: 'C',
          ownerId: 'gm',
          isGmCampaign: group,
          locked: locked || archived,
          archivedAt: archived ? '2026-01-01' : null,
          members: const [CampaignMemberOut(userId: 'p1', status: 'accepted')],
        );

    test('the GM edits the schedule, cancels and answers for anyone', () {
      final r = CampaignRights(campaign(), userId: 'gm', role: 'gm', campaignAccess: true);
      expect(r.canEditSchedule, isTrue);
      expect(r.canCancelSessions, isTrue);
      expect(r.canAnswerFor('gm'), isTrue);
      expect(r.canAnswerFor('p1'), isTrue);
    });

    test('a player answers only for themselves, an admin player too', () {
      for (final role in ['player', 'admin']) {
        final r = CampaignRights(campaign(), userId: 'p1', role: role, campaignAccess: true);
        expect(r.canEditSchedule, isFalse);
        expect(r.canCancelSessions, isFalse);
        expect(r.canAnswerFor('p1'), isTrue);
        expect(r.canAnswerFor('gm'), isFalse);
      }
    });

    test('a locked or archived campaign takes no answers', () {
      for (final c in [campaign(locked: true), campaign(archived: true)]) {
        final gm = CampaignRights(c, userId: 'gm', role: 'gm', campaignAccess: true);
        final player = CampaignRights(c, userId: 'p1', role: 'player', campaignAccess: true);
        expect(gm.canEditSchedule, isFalse);
        expect(gm.canAnswerFor('gm'), isFalse);
        expect(player.canAnswerFor('p1'), isFalse);
      }
    });

    test('a personal campaign keeps no schedule', () {
      final r = CampaignRights(
        campaign(group: false),
        userId: 'gm',
        role: 'gm',
        campaignAccess: true,
      );
      expect(r.canEditSchedule, isFalse);
    });
  });
}

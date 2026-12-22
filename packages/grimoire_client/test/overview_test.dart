import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

void main() {
  const tokyo = Duration(hours: 9);
  const newYork = Duration(hours: -5);

  test('a schedule is worded in local time, its day moving with it', () {
    // Monday 22:30 in UTC is Tuesday 07:30 in Tokyo and Monday 17:30 in New York.
    const utc = (weekday: 0, hour: 22, minute: 30);
    expect(scheduleWhen('daily', utc, tokyo), 'every day at 07:30');
    expect(scheduleWhen('weekly', utc, tokyo), 'every Tuesday at 07:30');
    expect(scheduleWhen('weekly', utc, newYork), 'every Monday at 17:30');
    // Sunday wraps round to Monday.
    expect(
      scheduleWhen('weekly', (weekday: 6, hour: 20, minute: 0), tokyo),
      'every Monday at 05:00',
    );
    // An hourly one has no time of its own.
    expect(scheduleWhen('hourly', utc, tokyo), 'every hour');
    expect(scheduleWhen('fortnightly', utc, tokyo), isNull);
  });

  test('the library line: the rescan schedule and the watcher', () {
    SettingsResponse s(Map<String, Object?> j) => SettingsResponse.fromJson(j);
    expect(rescanScheduleText(s({'rescan_schedule_enabled': false}), tokyo), 'No scheduled rescan');
    expect(
      rescanScheduleText(
        s({
          'rescan_schedule_enabled': true,
          'rescan_schedule_interval': 'weekly',
          'rescan_schedule_weekday': 2,
          'rescan_schedule_hour': 1,
          'rescan_schedule_minute': 15,
        }),
        tokyo,
      ),
      'Rescanned every Wednesday at 10:15',
    );
    expect(
      rescanScheduleText(
        s({'rescan_schedule_enabled': true, 'rescan_schedule_interval': 'monthly'}),
        tokyo,
      ),
      'Scheduled rescan',
    );

    Map<String, Object?> watch(bool on, String state) => {
      'library_watch_enabled': on,
      'library_watch_state': {'state': state, 'detail': ''},
    };
    expect(watchingLibrary(s(watch(true, 'watching'))), isTrue);
    expect(watchingLibrary(s(watch(true, 'polling'))), isTrue);
    expect(watchingLibrary(s(watch(true, 'unavailable'))), isFalse);
    expect(watchingLibrary(s(watch(false, 'watching'))), isFalse);
  });

  test('the backups line: the newest, how many, and how they are made', () {
    BackupItem b(String at) => BackupItem.fromJson({'id': at, 'created_at': at});
    expect(latestBackup(const []), isNull);
    expect(
      latestBackup([b('2026-12-19T03:00:00'), b('2026-12-21T03:00:00'), b('2026-12-20T03:00:00')])!
          .createdAt,
      '2026-12-21T03:00:00',
    );
    expect(backupsKept(1), '1 backup kept');
    expect(backupsKept(0), '0 backups kept');

    BackupSettingsResponse c(String schedule) => BackupSettingsResponse.fromJson({
      'backup_schedule': schedule,
      'backup_schedule_hour': 18,
      'backup_schedule_minute': 0,
      'backup_schedule_weekday': 4,
    });
    expect(backupScheduleText(c('off'), tokyo), 'Manual only');
    expect(backupScheduleText(c('daily'), tokyo), 'Automatic, every day at 03:00');
    expect(backupScheduleText(c('weekly'), tokyo), 'Automatic, every Saturday at 03:00');
    expect(backupScheduleText(c('hourly'), tokyo), 'Automatic, every hour');
    expect(backupScheduleText(c('sometimes'), tokyo), 'Automatic');
  });

  test('the sign-in line', () {
    SettingsResponse s(bool password, bool sso, {bool configured = true}) =>
        SettingsResponse.fromJson({
          'password_auth_enabled': password,
          'oidc_enabled': sso,
          'oidc_configured': configured,
        });
    expect(signInMode(s(true, true)), 'Password and single sign-on');
    expect(signInMode(s(false, true)), 'Single sign-on only');
    expect(signInMode(s(true, false)), 'Password only');
    expect(ssoIncomplete(s(true, true, configured: false)), isTrue);
    expect(ssoIncomplete(s(true, true)), isFalse);
    // Not set up, but not on either, so nothing is wrong.
    expect(ssoIncomplete(s(true, false, configured: false)), isFalse);
  });

  test('people and add-on counts', () {
    expect(usersCount(1), '1 user');
    expect(usersCount(3), '3 users');
    expect(guestsCount(0), '0 guests');
    expect(addonsInstalled(1), '1 add-on installed');
    expect(updatesAvailable(2), '2 updates available');
    final list = AddonListResponse.fromJson({
      'installed': [
        {'id': 'a', 'update_available': true},
        {'id': 'b', 'update_available': false},
        {'id': 'c', 'update_available': true},
      ],
    });
    expect(addonUpdates(list), 2);
  });
}

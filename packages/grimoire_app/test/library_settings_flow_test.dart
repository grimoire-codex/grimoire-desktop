import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'support/fakes.dart';
import 'support/settings_helpers.dart';

Future<void> pickMenu(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

/// Lets the scan poll come round once.
Future<void> poll(WidgetTester tester, [Duration by = const Duration(seconds: 1)]) async {
  await tester.pump(by);
  await tester.pumpAndSettle();
}

String buttonText(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)))
    .map((t) => t.data)
    .join();

Map<String, Object?> previewRow(
  String id,
  String filename, {
  String? title,
  String titleStatus = 'change',
  Map<String, Object?>? read,
  String renameStatus = 'ok',
  String? proposed,
  List<String> missing = const [],
}) => {
  'id': id,
  'filename': filename,
  'title': title,
  'title_status': titleStatus,
  'read': read,
  'rename_status': renameStatus,
  'proposed': proposed,
  'missing': missing,
};

/// The body of the one [call] made.
Object? sent(FakeGrimoire s, String call) => writes(s).where((w) => w.$1 == call).single.$2;

void main() {
  testWidgets('Library is the admin\'s alone', (tester) async {
    final player = server(role: 'player');
    await open(tester, player);
    expect(find.byKey(const Key('area-library')), findsNothing);
    expect(player.requests.where((r) => r.url.path == '/api/scan-status'), isEmpty);
  });

  testWidgets('a rescan: its mode asked, its progress followed, what it found said', (
    tester,
  ) async {
    final s = server();
    await open(tester, s, area: 'library');
    expect(buttonText(tester, 'rescan'), 'Rescan library');
    expect(find.byKey(const Key('rescan-summary')), findsNothing);

    await tapKey(tester, 'rescan');
    expect(find.text('This overwrites fields edited in Grimoire.'), findsOneWidget);
    await tapKey(tester, 'rescan-mode-missing');
    await tapKey(tester, 'rescan-start');
    expect(s.tools.rescans, ['missing']);
    expect(buttonText(tester, 'rescan'), 'Scanning… 0%');
    expect(find.text('0% (0/14) · 0/10 books · 0/4 maps'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('rescan'))).onPressed, isNull);

    // The walk goes on, then indexing.
    s.tools.scan = {...s.tools.scan, 'scanned_books': 5};
    await poll(tester);
    expect(buttonText(tester, 'rescan'), 'Scanning… 36%');
    expect(
      tester.widget<LinearProgressIndicator>(find.byKey(const Key('rescan-progress'))).value,
      closeTo(5 / 14, 0.001),
    );
    s.tools.scan = {'running': true, 'phase': 'indexing', 'indexed': 1, 'to_index': 4};
    await poll(tester);
    expect(buttonText(tester, 'rescan'), 'Indexing PDFs… 1 / 4');
    expect(find.text('25% - 1 of 4 PDFs indexed'), findsOneWidget);

    s.tools.scan = {'running': false, 'new_books': 2, 'new_maps': 1, 'indexed': 4};
    await poll(tester);
    expect(find.text('Scan complete'), findsOneWidget);
    expect(find.text('+2 books · +1 map · 4 PDFs indexed'), findsOneWidget);
    expect(buttonText(tester, 'rescan'), 'Rescan library');
    expect(find.byKey(const Key('rescan-progress')), findsNothing);

    // Idle, it asks only now and then.
    final asked = s.requests.where((r) => r.url.path == '/api/scan-status').length;
    await poll(tester, const Duration(seconds: 10));
    expect(s.requests.where((r) => r.url.path == '/api/scan-status').length, asked);
    await poll(tester, const Duration(seconds: 25));
    expect(s.requests.where((r) => r.url.path == '/api/scan-status').length, asked + 1);
  });

  testWidgets('a scan can be stopped, and a dead one is cleared at once', (tester) async {
    final s = server();
    s.tools.scan = {
      'running': true,
      'phase': 'ocr',
      'ocr_done': 1,
      'total_ocr': 3,
      'ocr_current': 'Old.pdf',
    };
    await open(tester, s, area: 'library');
    expect(buttonText(tester, 'rescan'), 'OCR… 1 / 3');
    expect(find.text('Now: Old.pdf'), findsOneWidget);
    await tapKey(tester, 'rescan-stop');
    expect(buttonText(tester, 'rescan-stop'), 'Stopping…');
    s.tools.scan = {'running': false};
    await poll(tester);
    expect(find.byKey(const Key('rescan-stop')), findsNothing);

    // A scan whose process died.
    s.tools.scan = {'running': true, 'phase': 'scanning'};
    s.tools.staleScan = true;
    await poll(tester, const Duration(seconds: 30));
    expect(buttonText(tester, 'rescan'), 'Scanning…');
    // Cleared at once, without waiting for the next look at the scan.
    await tester.tap(find.byKey(const Key('rescan-stop')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('rescan-stop')), findsNothing);
    expect(buttonText(tester, 'rescan'), 'Rescan library');
  });

  testWidgets('watching: switched, its mode chosen, and what the watcher did shown', (
    tester,
  ) async {
    final s = server();
    await open(tester, s, area: 'library');
    expect(find.text('Watching for changes.'), findsOneWidget);
    await pickMenu(tester, 'setting-library_watch_mode', 'Check regularly');
    expectWrote(s, 'PATCH /api/settings', {'library_watch_mode': 'poll'});
    expect(
      find.textContaining('Looks through the whole library every 120 seconds'),
      findsOneWidget,
    );
    // A moment later, what the watcher is doing.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Checking for changes every 120 seconds.'), findsOneWidget);

    await tapKey(tester, 'switch-library_watch_enabled');
    expectWrote(s, 'PATCH /api/settings', {'library_watch_enabled': false});
    expect(find.byKey(const Key('setting-library_watch_mode')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not watching.'), findsOneWidget);
  });

  testWidgets('a watcher pinned by the environment says so', (tester) async {
    final s = server();
    s.settings.pinned.addAll(['library_watch_enabled', 'library_watch_mode']);
    s.settings.values['library_watch_state'] = {'state': 'unavailable', 'detail': 'no inotify'};
    await open(tester, s, area: 'library');
    expect(find.text('Set by the LIBRARY_WATCH environment variable (now true).'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('switch-library_watch_enabled')))
          .onChanged,
      isNull,
    );
    expect(find.text("Can't watch the library: no inotify"), findsOneWidget);
  });

  testWidgets('the rescan schedule, set in local time and kept in UTC', (tester) async {
    final s = server();
    // testApp's: UTC+9.
    const offset = Duration(hours: 9);
    final stored = scheduleToUtc((weekday: 4, hour: 23, minute: 15), offset);
    s.settings.values
      ..['rescan_schedule_enabled'] = true
      ..['rescan_schedule_interval'] = 'weekly'
      ..['rescan_schedule_weekday'] = stored.weekday
      ..['rescan_schedule_hour'] = stored.hour
      ..['rescan_schedule_minute'] = stored.minute;
    await open(tester, s, area: 'library');
    final time = find.byKey(const Key('schedule-time'));
    await tester.ensureVisible(time);
    expect(tester.widget<TextField>(time).controller!.text, '23:15');
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('weekday-4'))).selected, isTrue);
    final save = find.byKey(const Key('schedule-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tapKey(tester, 'weekday-0');
    await tester.enterText(time, '6:05');
    await tapKey(tester, 'schedule-cleanup');
    // Unsaved, it holds Settings open.
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'schedule-save');
    final utc = scheduleToUtc((weekday: 0, hour: 6, minute: 5), offset);
    expect(utc, (weekday: 6, hour: 21, minute: 5), reason: 'Monday 06:05 is Sunday in UTC');
    expectWrote(s, 'PATCH /api/settings', {
      'rescan_schedule_enabled': true,
      'rescan_schedule_interval': 'weekly',
      'rescan_schedule_hour': utc.hour,
      'rescan_schedule_minute': utc.minute,
      'rescan_schedule_weekday': utc.weekday,
      'cleanup_on_rescan': true,
    });
    expect(tester.widget<TextField>(time).controller!.text, '06:05');
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('weekday-0'))).selected, isTrue);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
  });

  testWidgets('a schedule turned off, and a time that isn\'t one', (tester) async {
    final s = server();
    await open(tester, s, area: 'library');
    expect(find.byKey(const Key('schedule-time')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('schedule-interval')));
    await tester.tap(find.text('Every day'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('schedule-time')), '25:00');
    await tapKey(tester, 'schedule-save');
    expect(find.text('Not saved - Use a 24-hour time such as 02:00.'), findsOneWidget);
    expect(writes(s), isEmpty);
    await tester.enterText(find.byKey(const Key('schedule-time')), '02:00');
    await tapKey(tester, 'schedule-save');
    expect((writes(s).last.$2! as Map)['rescan_schedule_enabled'], isTrue);
    expect((writes(s).last.$2! as Map)['rescan_schedule_interval'], 'daily');

    await tester.ensureVisible(find.byKey(const Key('schedule-interval')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byKey(const Key('schedule-interval')), matching: find.text('Off')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('schedule-cleanup')), findsNothing);
    await tapKey(tester, 'schedule-save');
    expect((writes(s).last.$2! as Map)['rescan_schedule_enabled'], isFalse);
  });

  testWidgets('how folders are read: two switches', (tester) async {
    final s = server();
    s.settings.pinned.add('book_folder_media_in_galleries');
    await open(tester, s, area: 'library');
    await tapKey(tester, 'switch-disable_folder_category_inference');
    expectWrote(s, 'PATCH /api/settings', {'disable_folder_category_inference': true});
    expect(
      find.text('Set by the BOOK_FOLDER_MEDIA_IN_GALLERIES environment variable (now false).'),
      findsOneWidget,
    );
  });

  testWidgets('cleanup looks first, asks, then removes', (tester) async {
    final s = server();
    await open(tester, s, area: 'library');
    await tapKey(tester, 'cleanup-find');
    expect(find.text('Every record still has its file. Nothing to remove.'), findsOneWidget);
    expect(writes(s), isEmpty);

    s.tools.missing = {'books': 2, 'maps': 4, 'tokens': 0, 'audio': 0, 'models': 0};
    await tapKey(tester, 'cleanup-find');
    expect(find.text('2 books (of 10)'), findsOneWidget);
    expect(find.text('4 maps (of 4)'), findsOneWidget);
    expect(find.byKey(const Key('cleanup-whole-kind')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(writes(s), isEmpty);

    await tapKey(tester, 'cleanup-find');
    expect(find.text('Remove 6 records'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).single.$1, 'POST /api/maintenance/cleanup-missing');
    expect(find.text('Removed 6 records.'), findsOneWidget);
    expect(find.text('2 books · 4 maps'), findsOneWidget);
  });

  testWidgets('cleanup won\'t touch an unmounted library, and says a refusal', (tester) async {
    final s = server();
    s.tools.libraryUnavailable = true;
    await open(tester, s, area: 'library');
    await tapKey(tester, 'cleanup-find');
    expect(find.text('The library folder is missing or empty'), findsOneWidget);
    expect(find.byKey(const Key('cleanup-dialog')), findsNothing);

    s.tools.libraryUnavailable = false;
    s.tools.missing = {'books': 1, 'maps': 0, 'tokens': 0, 'audio': 0, 'models': 0};
    s.tools.scan = {'running': true, 'phase': 'scanning'};
    await tapKey(tester, 'cleanup-find');
    expect(find.text('Remove 1 record'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(find.text('A library scan is running.'), findsOneWidget);
  });

  testWidgets('naming patterns: listed with what is wrong with them, removed', (tester) async {
    final s = server();
    s.tools.patterns
      ..['books/Mothership'] = '{*} - {title}'
      ..['books/Gone'] = '{title}'
      ..['books/Alien RPG'] = '{bad} {title}';
    await open(tester, s, area: 'library');
    Finder inRule(String path, String text) =>
        find.descendant(of: find.byKey(Key('naming-rule-$path')), matching: find.text(text));
    expect(inRule('books/Mothership', 'Reads only'), findsOneWidget);
    expect(inRule('books/Gone', 'Folder not found'), findsOneWidget);
    expect(inRule('books/Alien RPG', 'Pattern error: unknown field {bad}'), findsOneWidget);

    await tapKey(tester, 'naming-remove-books/Gone');
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).last.$1, 'DELETE /api/naming/folders');
    expect(find.byKey(const Key('naming-rule-books/Gone')), findsNothing);
  });

  testWidgets('a new pattern: picked, previewed, saved, then titles and files changed', (
    tester,
  ) async {
    final s = server();
    s.tools.books['books/Alien RPG'] = [
      previewRow(
        'b1',
        'alien core.pdf',
        title: 'alien core',
        read: {'title': 'Alien Core'},
        proposed: 'Alien Core (2019).pdf',
      ),
      previewRow(
        'b2',
        'notes.pdf',
        title: 'notes',
        titleStatus: 'no_match',
        renameStatus: 'missing',
        missing: ['year'],
      ),
    ];
    await open(tester, s, area: 'library');
    await tapKey(tester, 'naming-add');
    expect(find.text('New folder pattern'), findsOneWidget);
    await tester.tap(find.byKey(const Key('folder-books/Alien RPG')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('naming-pattern')), '{title} (');
    await tester.tap(find.byKey(const Key('naming-field-year')));
    await tester.pumpAndSettle();
    final before = s.tools.previewed.length;
    await tester.enterText(
      find.byKey(const Key('naming-pattern')),
      '${tester.widget<TextField>(find.byKey(const Key('naming-pattern'))).controller!.text})',
    );
    // The preview waits for the typing to stop.
    await tester.pump(const Duration(milliseconds: 200));
    expect(s.tools.previewed.length, before);
    expect(
      tester.widget<TextField>(find.byKey(const Key('naming-pattern'))).controller!.text,
      '{title} ({year})',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(s.tools.previewed.skip(before), ['{title} ({year})']);
    expect(find.text('2 books this pattern covers.'), findsOneWidget);
    expect(find.text('Alien Core'), findsOneWidget);
    expect(find.text("Doesn't fit the pattern"), findsOneWidget);
    expect(find.text('Missing {year}'), findsOneWidget);
    // Only a row something can be done to is picked, and can be.
    expect(tester.widget<Checkbox>(find.byKey(const Key('naming-select-b1'))).value, isTrue);
    expect(tester.widget<Checkbox>(find.byKey(const Key('naming-select-b2'))).onChanged, isNull);
    expect(tester.widget<Checkbox>(find.byKey(const Key('naming-select-b2'))).value, isFalse);
    // Nothing applies until the pattern is saved.
    expect(find.byKey(const Key('naming-unsaved')), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('naming-apply-titles'))).onPressed,
      isNull,
    );

    await tapKey(tester, 'naming-save');
    expectWrote(s, 'PUT /api/naming/folders', {
      'path': 'books/Alien RPG',
      'pattern': '{title} ({year})',
    });
    expect(find.byKey(const Key('naming-unsaved')), findsNothing);
    expect(buttonText(tester, 'naming-apply-titles'), 'Update titles (1)');
    await tapKey(tester, 'naming-apply-titles');
    // The preview is read again after, so look for the change itself.
    expect(sent(s, 'POST /api/naming/apply-titles'), {
      'path': 'books/Alien RPG',
      'ids': ['b1'],
    });
    expect(find.text('Updated 1 title.'), findsOneWidget);

    await tapKey(tester, 'naming-rename');
    expect(find.textContaining('Rename 1 file on disk?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    // The preview is read again after, so look for the change itself.
    expect(sent(s, 'POST /api/naming/rename'), {
      'path': 'books/Alien RPG',
      'ids': ['b1'],
    });
    expect(find.text('Renamed 1 file.'), findsOneWidget);
    expect(find.text('Already named'), findsOneWidget);

    await tapKey(tester, 'naming-close');
    expect(find.byKey(const Key('naming-rule-books/Alien RPG')), findsOneWidget);
  });

  testWidgets('editing a pattern: a wildcard reads only, a bad one says why', (tester) async {
    final s = server();
    s.tools.patterns['books/Mothership'] = '{title}';
    s.tools.books['books/Mothership'] = [
      previewRow(
        'm1',
        'core.pdf',
        title: 'Core',
        titleStatus: 'same',
        proposed: 'Core.pdf',
        renameStatus: 'same',
      ),
    ];
    await open(tester, s, area: 'library');
    await tapKey(tester, 'naming-edit-books/Mothership');
    expect(find.text('Naming pattern for books/Mothership'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Unchanged'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('naming-save'))).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('naming-pattern')), '{*} - {title}');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('it can read titles from filenames but can\'t rename'),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const Key('naming-pattern')), '{bad} {title}');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Unknown field {bad} in the pattern.'), findsOneWidget);
    await tapKey(tester, 'naming-save');
    expect(find.text('Unknown field {bad} in the pattern.'), findsWidgets);
  });

  testWidgets('variant rules: edited as a list and saved whole', (tester) async {
    final s = server();
    s.tools.variants = [
      {
        'match': 'token',
        'value': 'pf',
        'kind': 'printer-friendly',
        'label': '',
        'collection': 'book',
      },
    ];
    await open(tester, s, area: 'library');
    final save = find.byKey(const Key('variant-save'));
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tapKey(tester, 'variant-add');
    await pickMenu(tester, 'variant-match-1', 'Starts with');
    await tester.enterText(find.byKey(const Key('variant-value-1')), 'GL_');
    await pickMenu(tester, 'variant-collection-1', 'Maps');
    await pickMenu(tester, 'variant-kind-1', 'Gridless');
    await tester.enterText(find.byKey(const Key('variant-label-1')), 'Night');
    await tapKey(tester, 'variant-up-1');
    // Unsaved, it holds Settings open.
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'variant-save');
    expectWrote(s, 'PUT /api/naming/variant-rules', {
      'rules': [
        {
          'collection': 'map',
          'kind': 'gridless',
          'label': 'Night',
          'match': 'prefix',
          'value': 'GL_',
        },
        {
          'collection': 'book',
          'kind': 'printer-friendly',
          'label': '',
          'match': 'token',
          'value': 'pf',
        },
      ],
    });
    expect(find.text('Rules saved.'), findsOneWidget);
    // The moved row took its boxes with it.
    expect(
      tester.widget<TextField>(find.byKey(const Key('variant-value-0'))).controller!.text,
      'GL_',
    );
    Finder inRule(int i, String text) =>
        find.descendant(of: find.byKey(Key('variant-rule-$i')), matching: find.text(text));
    expect(inRule(0, 'Starts with'), findsOneWidget);
    expect(inRule(0, 'Gridless'), findsOneWidget);
    expect(inRule(1, 'Whole word'), findsOneWidget);

    // Kept to tokens, a gridless rule loses the kind tokens don't have.
    await pickMenu(tester, 'variant-collection-0', 'Tokens');
    await tapKey(tester, 'variant-save');
    expect(((writes(s).last.$2! as Map)['rules'] as List).first, containsPair('kind', null));

    // A refusal leaves the list as it was edited.
    await tester.enterText(find.byKey(const Key('variant-value-1')), '');
    await tapKey(tester, 'variant-remove-0');
    await tapKey(tester, 'variant-save');
    expect(find.text('Not saved - A rule needs text to match.'), findsOneWidget);
    expect(find.byKey(const Key('variant-rule-0')), findsOneWidget);
    expect(find.byKey(const Key('variant-rule-1')), findsNothing);
  });
}

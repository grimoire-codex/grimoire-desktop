import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_app/shell/app_shell.dart';

import 'support/fakes.dart';
import 'support/settings_helpers.dart' as settings;

/// Two groups: g1 three copies of a guide (b the biggest), g2 two identical maps.
FakeGrimoire library({String role = 'admin'}) {
  final s = settings.server(role: role);
  final d = s.duplicates;
  d
    ..copy('a', title: 'Guide', size: 500, pages: 10, refs: {'bookmarks': 2})
    ..copy('b', title: 'Guide (1)', size: 900, pages: 10, publisher: 'Tuesday Knight')
    ..copy('c', title: 'Guide printable', size: 100, pages: 8, missing: true)
    ..copy('m1', title: 'Keep', hash: 'h')
    ..copy('m2', title: 'Keep copy', hash: 'h')
    ..group('g1', ['a', 'b', 'c'], reasons: ['title', 'text'], reason: 'Similar titles and text')
    ..group(
      'g2',
      ['m1', 'm2'],
      type: 'map',
      reasons: ['hash'],
      reason: 'Identical files',
      confidence: 1,
    );
  d.status = {'running': false, 'finished_at': '2026-12-01T00:00:00'};
  return s;
}

Future<void> openPage(WidgetTester tester, FakeGrimoire s) async {
  await settings.open(tester, s, area: 'library');
  await settings.tapKey(tester, 'open-duplicates');
}

Future<void> tapKey(WidgetTester tester, String key) => settings.tapKey(tester, key);

Finder inKey(String key, Finder f) =>
    find.descendant(of: find.byKey(Key(key)), matching: f, matchRoot: true);

Future<void> pick(WidgetTester tester, String key, String option) async {
  await tapKey(tester, key);
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Taps [key] while something animates for good (a running scan's spinner).
Future<void> tapRunning(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await tester.pump();
}

List<String> calls(FakeGrimoire s, String what) => [
  for (final c in s.duplicates.calls)
    if (c.contains(what)) c,
];

void main() {
  group('the list', () {
    testWidgets('groups with every copy named, the one kept marked, filtered', (tester) async {
      final s = library();
      await openPage(tester, s);
      expect(find.byKey(const Key('duplicates-view')), findsOneWidget);
      expect(find.text('2 groups found'), findsOneWidget);
      // b keeps: on disk, as many pages as a, and bigger.
      expect(inKey('dupe-member-b', find.textContaining('Kept')), findsOneWidget);
      expect(inKey('dupe-member-a', find.textContaining('Kept')), findsNothing);
      expect(inKey('dupe-member-c', find.textContaining('File missing')), findsOneWidget);
      expect(inKey('dupe-member-c', find.textContaining('8p')), findsOneWidget);
      expect(inKey('dupe-group-g2', find.text('Identical files')), findsOneWidget);
      expect(inKey('dupe-group-g1', find.text('Similar titles and text')), findsOneWidget);
      expect(inKey('dupe-group-g2', find.textContaining('Confidence: 100%')), findsOneWidget);

      await pick(tester, 'dupes-filter-type', 'Maps');
      expect(find.byKey(const Key('dupe-group-g1')), findsNothing);
      expect(find.text('1 group found'), findsOneWidget);
      await pick(tester, 'dupes-filter-match', 'Overlapping text');
      expect(find.text('No groups match these filters.'), findsOneWidget);
      await pick(tester, 'dupes-filter-type', 'All types');
      expect(find.byKey(const Key('dupe-group-g1')), findsOneWidget);
      expect(find.byKey(const Key('dupe-group-g2')), findsNothing);
    });

    testWidgets('before any scan, and after one that found nothing', (tester) async {
      final s = settings.server();
      s.duplicates.status = {'running': false};
      await openPage(tester, s);
      expect(find.text('No scan has been run yet.'), findsOneWidget);
      expect(find.byKey(const Key('dupes-start-review')), findsNothing);
      s.duplicates.status = {'running': false, 'finished_at': 'x'};
      await tapKey(tester, 'dupes-back');
      await settings.tapKey(tester, 'open-duplicates');
      expect(find.text('No duplicates found.'), findsOneWidget);
    });

    testWidgets('a scan: accuracy and collections chosen, progress, then its groups', (
      tester,
    ) async {
      final s = settings.server();
      final d = s.duplicates;
      d.copy('x');
      d.copy('y');
      await openPage(tester, s);
      expect(find.text('Nothing ticked: every collection is scanned.'), findsOneWidget);
      expect(find.textContaining('very close titles'), findsOneWidget);
      await pick(tester, 'dupes-accuracy', 'Exact');
      expect(find.textContaining('Byte-identical files only'), findsOneWidget);
      await tapKey(tester, 'dupes-type-book');
      await tapKey(tester, 'dupes-type-map');
      await tapKey(tester, 'dupes-type-audio');
      await tapKey(tester, 'dupes-type-audio');
      expect(find.text('Scanning 2 of 4 collections.'), findsOneWidget);
      await tapRunning(tester, 'dupes-scan');
      expect(calls(s, '/scan '), [
        'POST /api/duplicates/scan {"resource_types":["book","map"],"accuracy":"exact"}',
      ]);
      expect(find.text('Scanning…'), findsOneWidget);
      // The choices hold still while it runs.
      expect(
        tester.widget<FilterChip>(find.byKey(const Key('dupes-type-book'))).onSelected,
        isNull,
      );

      d.status = {
        'running': true,
        'resource_type': 'book',
        'phase': 'hashing',
        'scanned': 1,
        'total': 4,
      };
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('book · hashing · 25%'), findsOneWidget);

      d.group('g9', ['x', 'y']);
      d.status = {'running': false, 'finished_at': 'now', 'groups_found': 1};
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dupes-progress')), findsNothing);
      expect(find.text('1 group found'), findsOneWidget);
      expect(find.byKey(const Key('dupe-group-g9')), findsOneWidget);
    });

    testWidgets('a scan can be stopped, and a failed one says why', (tester) async {
      final s = settings.server();
      s.duplicates.status = {'running': true, 'phase': 'grouping', 'scanned': 0, 'total': 0};
      await settings.open(tester, s, area: 'library');
      await tester.ensureVisible(find.byKey(const Key('open-duplicates')));
      await tester.pumpAndSettle();
      await tapRunning(tester, 'open-duplicates');
      expect(find.text('grouping'), findsOneWidget);
      await tapRunning(tester, 'dupes-stop');
      // Cleared at once, not at the next question to the server...
      expect(find.byKey(const Key('dupes-stop')), findsNothing);
      // ...and a worker still claiming the dead scan runs is not believed.
      s.duplicates.status = {'running': true, 'phase': 'grouping', 'scanned': 0, 'total': 0};
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(find.byKey(const Key('dupes-stop')), findsNothing);
      await tester.pumpAndSettle();
      expect(calls(s, 'cancel-scan'), hasLength(1));
      expect(find.byKey(const Key('dupes-stop')), findsNothing);
      expect(find.text('Scan for duplicates'), findsOneWidget);

      s.duplicates.status = {'running': false, 'error': 'Disk unreadable'};
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Disk unreadable'), findsOneWidget);
    });

    testWidgets('a scan that will not start, and groups that will not load, say so', (
      tester,
    ) async {
      final s = library();
      s.duplicates.refuse.addAll({'POST /api/duplicates/scan', 'GET /api/duplicates/groups'});
      await openPage(tester, s);
      expect(find.textContaining("Couldn't load duplicate groups: Not now"), findsOneWidget);
      expect(find.text('No duplicates found.'), findsOneWidget);
      await tapKey(tester, 'dupes-scan');
      expect(find.text('The scan could not be started: Not now'), findsOneWidget);
    });

    testWidgets('dismissed sets are listed when asked, and restored', (tester) async {
      final s = library();
      s.duplicates.dismissals.add({
        'id': 'd1',
        'resource_type': 'map',
        'member_ids': ['p', 'q'],
        'member_names': ['Cave', ''],
        'note': 'Different floors',
      });
      await openPage(tester, s);
      expect(find.byKey(const Key('dismissal-d1')), findsNothing);
      await tapKey(tester, 'dupes-dismissed-toggle');
      expect(inKey('dismissal-d1', find.text('Cave')), findsOneWidget);
      // A name gone with its file leaves the id, never a shorter list.
      expect(inKey('dismissal-d1', find.text('q')), findsOneWidget);
      expect(inKey('dismissal-d1', find.text('Maps · Different floors')), findsOneWidget);
      await tapKey(tester, 'dismissal-restore-d1');
      expect(calls(s, 'dismissals/d1'), ['DELETE /api/duplicates/dismissals/d1']);
      expect(find.text('Nothing has been dismissed.'), findsOneWidget);
      await tapKey(tester, 'dupes-dismissed-toggle');
      expect(find.text('Nothing has been dismissed.'), findsNothing);
    });

    testWidgets('only admins', (tester) async {
      final s = library(role: 'gm');
      await settings.open(tester, s, area: '');
      GoRouter.of(tester.element(find.byType(AppShell))).go('/duplicates');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dupes-admin-only')), findsOneWidget);
      expect(s.duplicates.statusPolls, 0);
    });
  });

  group('merging', () {
    testWidgets("a row's merge: the dry run first, another keeper, then the merge", (tester) async {
      final s = library();
      await openPage(tester, s);
      await tapKey(tester, 'dupe-merge-g1');
      expect(find.byKey(const Key('merge-dialog')), findsOneWidget);
      expect(calls(s, '"dry_run":true'), [
        'POST /api/duplicates/merge {"resource_type":"book","keep_id":"b","merge_ids":["a","c"],"delete_files":false,"dry_run":true}',
      ]);
      expect(inKey('merge-item-b', find.text('Suggested')), findsOneWidget);
      expect(inKey('merge-item-c', find.text('File missing')), findsOneWidget);
      expect(find.text('Moves to the kept copy:'), findsOneWidget);
      expect(find.text('• 2 bookmarks'), findsOneWidget);
      expect(find.text('Merge 2 copies into this one'), findsOneWidget);

      await tapKey(tester, 'merge-item-a');
      expect(calls(s, '"dry_run":true').last, contains('"keep_id":"a","merge_ids":["b","c"]'));
      expect(find.text('Fills in Publisher from the other copies.'), findsOneWidget);
      await tapKey(tester, 'merge-delete-files');
      expect(calls(s, '"dry_run":true').last, contains('"delete_files":true'));
      expect(find.text('Deletes 2 files from disk:'), findsOneWidget);
      expect(find.text('• books/Test/b.pdf'), findsOneWidget);

      await tapKey(tester, 'merge-confirm');
      expect(calls(s, '"dry_run":false'), [
        'POST /api/duplicates/merge {"resource_type":"book","keep_id":"a","merge_ids":["b","c"],"delete_files":true,"dry_run":false}',
      ]);
      expect(find.byKey(const Key('merge-dialog')), findsNothing);
      expect(find.byKey(const Key('dupe-group-g1')), findsNothing);
      expect(find.text('1 group found'), findsOneWidget);
    });

    testWidgets('linked as versions instead, and a refusal keeps the dialog open', (tester) async {
      final s = library();
      s.duplicates.linkRefuse['c'] = 'c is already a version of something else.';
      await openPage(tester, s);
      await tapKey(tester, 'dupe-merge-g1');
      await tapKey(tester, 'merge-link');
      expect(calls(s, '/link'), [
        'POST /api/duplicates/link {"resource_type":"book","parent_id":"b","children":[{"id":"a","kind":"version","label":""},{"id":"c","kind":"version","label":""}]}',
      ]);
      expect(find.text('c is already a version of something else.'), findsOneWidget);
      expect(find.byKey(const Key('merge-dialog')), findsOneWidget);
      await tapKey(tester, 'merge-cancel');
      expect(find.byKey(const Key('merge-dialog')), findsNothing);
    });

    testWidgets('a failed dry run or merge is said in the dialog', (tester) async {
      final s = library();
      s.duplicates.refuse.add('POST /api/duplicates/merge');
      await openPage(tester, s);
      await tapKey(tester, 'dupe-merge-g2');
      expect(find.text('Not now'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('merge-confirm'))).onPressed, isNull);
    });

    testWidgets('every exact match at once, with what is skipped', (tester) async {
      final s = library();
      s.duplicates
        ..copy('t1', hash: 'k')
        ..copy('t2', hash: 'k')
        ..group('g3', ['t1', 't2'], type: 'token', reasons: ['hash'])
        ..batchRefuse['t1'] = 'One of these is already gone.';
      await openPage(tester, s);
      await tapKey(tester, 'dupes-merge-exact');
      expect(find.text('Merge 2 groups of identical files'), findsOneWidget);
      expect(find.textContaining('2 copies in all'), findsOneWidget);
      expect(find.text('1 group cannot be merged and will be skipped:'), findsOneWidget);
      expect(find.text('• One of these is already gone.'), findsOneWidget);
      expect(calls(s, 'merge-batch').single, contains('"dry_run":true'));
      expect(calls(s, 'merge-batch').single, contains('"keep_id":"m1","merge_ids":["m2"]'));
      await tapKey(tester, 'merge-delete-files');
      expect(calls(s, 'merge-batch').last, contains('"delete_files":true,"dry_run":true'));
      await tapKey(tester, 'merge-exact-confirm');
      expect(calls(s, 'merge-batch').last, contains('"delete_files":true,"dry_run":false'));
      expect(find.text('Merged 1 group (1 skipped).'), findsOneWidget);
      expect(find.byKey(const Key('dupe-group-g2')), findsNothing);
      expect(find.byKey(const Key('dupe-group-g3')), findsOneWidget);
    });
  });

  group('the review queue', () {
    Future<void> startReview(WidgetTester tester, FakeGrimoire s) async {
      await openPage(tester, s);
      await tapKey(tester, 'dupes-start-review');
    }

    testWidgets('copies side by side; the keeper picked by key; merged, then the next', (
      tester,
    ) async {
      final s = library();
      await startReview(tester, s);
      expect(find.byKey(const Key('duplicate-review')), findsOneWidget);
      expect(find.text('Review 3 copies'), findsOneWidget);
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.text('Keeping this copy'), findsOneWidget);
      expect(inKey('review-column-b', find.text('Keeping this copy')), findsOneWidget);
      expect(inKey('review-column-a', find.text('2 bookmarks')), findsOneWidget);
      expect(inKey('review-facts-c', find.textContaining('File missing')), findsOneWidget);
      // The fields that differ come first.
      final table = tester.widget<Table>(
        find.descendant(of: find.byKey(const Key('review-diff')), matching: find.byType(Table)),
      );
      expect((table.children.first.key! as ValueKey).value, 'diff-title');
      expect(find.text('Merge 2 copies into the keeper   M'), findsOneWidget);
      expect(find.text('• 2 bookmarks'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pumpAndSettle();
      expect(inKey('review-column-b', find.text('Keeping this copy')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pumpAndSettle();
      expect(inKey('review-column-a', find.text('Keeping this copy')), findsOneWidget);
      expect(calls(s, '"dry_run":true').last, contains('"keep_id":"a","merge_ids":["b","c"]'));

      // A copy that doesn't belong is left out.
      await tapKey(tester, 'review-include-c');
      expect(calls(s, '"dry_run":true').last, contains('"merge_ids":["b"]'));
      expect(find.text('Merge 1 copy into the keeper   M'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(calls(s, '"dry_run":false'), [
        'POST /api/duplicates/merge {"resource_type":"book","keep_id":"a","merge_ids":["b"],"delete_files":false,"dry_run":false}',
      ]);
      // Straight on to the next group.
      expect(find.text('Review 2 copies'), findsOneWidget);
      expect(find.text('1 of 1'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pumpAndSettle();
      expect(calls(s, '/dismiss'), [
        'POST /api/duplicates/dismiss {"resource_type":"map","member_ids":["m1","m2"],"note":""}',
      ]);
      expect(find.byKey(const Key('review-finished')), findsOneWidget);
      await tapKey(tester, 'review-back-to-list');
      expect(find.byKey(const Key('duplicates-view')), findsOneWidget);
    });

    testWidgets('nothing left to merge when every other copy is left out', (tester) async {
      final s = library();
      await startReview(tester, s);
      await tapKey(tester, 'review-include-a');
      await tapKey(tester, 'review-include-c');
      expect(find.byKey(const Key('review-nothing-included')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('review-merge'))).onPressed, isNull);
      // Not duplicates still applies to the whole group.
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('review-dismiss'))).onPressed,
        isNotNull,
      );
    });

    testWidgets('skip, back, and the shortcut list', (tester) async {
      final s = library();
      await startReview(tester, s);
      await tapKey(tester, 'review-skip');
      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.text('Review 2 copies'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
      await tapKey(tester, 'review-prev');
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.byKey(const Key('review-shortcut-help')), findsNothing);
      await tapKey(tester, 'review-shortcuts');
      expect(find.text('Link as versions'), findsOneWidget);
      await tapKey(tester, 'review-shortcuts');
      expect(find.byKey(const Key('review-shortcut-help')), findsNothing);
      expect(calls(s, '"dry_run":false'), isEmpty);
    });

    testWidgets('linked as versions, each with its own kind and label', (tester) async {
      final s = library();
      await startReview(tester, s);
      await pick(tester, 'review-kind-a', 'Printer friendly');
      await tester.enterText(find.byKey(const Key('review-label-a')), 'v2');
      await pick(tester, 'review-parent-kind-b', 'Version');
      await tapKey(tester, 'review-include-c');
      await tapKey(tester, 'review-link');
      expect(calls(s, '/link'), [
        'POST /api/duplicates/link {"resource_type":"book","parent_id":"b","children":[{"id":"a","kind":"printer-friendly","label":"v2"}],"parent_kind":"version","parent_label":""}',
      ]);
      expect(find.text('Review 2 copies'), findsOneWidget);
    });

    testWidgets('a copy heading its own family moves across whole', (tester) async {
      final s = library();
      s.duplicates.items['a']!['variants'] = [
        {'id': 'av', 'kind': 'version', 'label': ''},
      ];
      s.duplicates.items['c']!['variant_main'] = {
        'id': 'z',
        'title': 'Old Guide',
        'filename': 'z.pdf',
        'relative_path': 'z.pdf',
        'variant_count': 3,
      };
      await startReview(tester, s);
      expect(
        inKey('review-family-c', find.textContaining('a variant of Old Guide')),
        findsOneWidget,
      );
      expect(
        inKey(
          'review-family-c',
          find.textContaining('Promoting moves Old Guide and its 3 version(s) under Guide (1)'),
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'review-include-c');
      await tapKey(tester, 'review-link');
      // a leads its own family: promoted under the keeper, not linked.
      expect(calls(s, '/link'), isEmpty);
      expect(s.shelf.versionJobs, ['promote b a other']);
    });

    testWidgets("the family notice moves that family, or compares with its main first", (
      tester,
    ) async {
      final s = library();
      s.duplicates.copy('z', title: 'Old Guide');
      s.duplicates.items['c']!['variant_main'] = {
        'id': 'z',
        'title': 'Old Guide',
        'filename': 'z.pdf',
        'relative_path': 'z.pdf',
        'variant_count': 1,
      };
      await startReview(tester, s);
      await tapKey(tester, 'review-compare-main-c');
      expect(find.text('Review 2 copies'), findsOneWidget);
      expect(find.byKey(const Key('review-counter')), findsNothing);
      expect(find.byKey(const Key('review-column-z')), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      await tapKey(tester, 'review-back-to-list');
      await tapKey(tester, 'review-promote-c');
      expect(s.shelf.versionJobs, ['promote b z other']);
      expect(find.text('1 of 1'), findsOneWidget);
    });

    testWidgets('metadata copied from another copy onto the keeper', (tester) async {
      final s = library();
      s.duplicates.items['c']!['publisher'] = 'Printer Press';
      await startReview(tester, s);
      await tapKey(tester, 'review-keep-a');
      expect(find.byKey(const Key('review-copy-panel')), findsOneWidget);
      expect(find.byKey(const Key('review-copy-field-year')), findsNothing);
      await pick(tester, 'review-copy-source', 'Guide printable');
      await tapKey(tester, 'review-copy-field-publisher');
      await tapKey(tester, 'review-copy');
      expect(calls(s, 'merge-metadata'), [
        'POST /api/duplicates/merge-metadata {"resource_type":"book","source_id":"c","target_id":"a","fields":["publisher"],"overwrite":true}',
      ]);
      expect(s.duplicates.items['a']!['publisher'], 'Printer Press');
    });

    testWidgets('more than four copies: the keeper stays, the others page', (tester) async {
      final s = settings.server();
      final d = s.duplicates;
      for (final id in ['p1', 'p2', 'p3', 'p4', 'p5']) {
        d.copy(id, size: id == 'p1' ? 9999 : 10);
      }
      d.group('big', ['p1', 'p2', 'p3', 'p4', 'p5']);
      await startReview(tester, s);
      expect(find.byKey(const Key('review-column-p5')), findsNothing);
      expect(find.text('Copies 1–3 of 4 besides the keeper'), findsOneWidget);
      await tapKey(tester, 'review-copies-next');
      expect(find.text('Copies 4–4 of 4 besides the keeper'), findsOneWidget);
      expect(find.byKey(const Key('review-column-p1')), findsOneWidget);
      expect(find.byKey(const Key('review-column-p5')), findsOneWidget);
      expect(find.byKey(const Key('review-column-p2')), findsNothing);
      // A merge still takes every copy, not just those on screen.
      expect(find.text('Merge 4 copies into the keeper   M'), findsOneWidget);
    });

    testWidgets('books flip their pages together, up to the shorter', (tester) async {
      final s = library();
      await startReview(tester, s);
      expect(find.text('Page 1 of 8'), findsOneWidget);
      await tapKey(tester, 'review-page-next');
      expect(find.text('Page 2 of 8'), findsOneWidget);
      await tapKey(tester, 'review-page-prev');
      expect(
        tester.widget<IconButton>(find.byKey(const Key('review-page-prev'))).onPressed,
        isNull,
      );
      for (var i = 0; i < 7; i++) {
        await tapKey(tester, 'review-page-next');
      }
      expect(find.text('Page 8 of 8'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('review-page-next'))).onPressed,
        isNull,
      );
    });

    testWidgets('a refused merge stays on the group and says why', (tester) async {
      final s = library();
      await startReview(tester, s);
      s.duplicates.refuse.add('POST /api/duplicates/merge');
      await tapKey(tester, 'review-merge');
      expect(find.byKey(const Key('review-error')), findsOneWidget);
      expect(find.text('1 of 2'), findsOneWidget);
    });
  });

  group('from a selection', () {
    final system = {
      'id': 'mo',
      'name': 'Mothership',
      'book_count': 3,
      'child_count': 0,
      'collection_book_count': 0,
      'collection_page_count': 0,
      'container_kind': '',
      'game_type': 'ttrpg',
    };
    Map<String, Object?> book(String id) => {
      'id': id,
      'title': 'Book $id',
      'filename': '$id.pdf',
      'mime_type': 'application/pdf',
      'category': 'core',
      'page_count': 10,
      'game_system_id': 'mo',
    };

    Future<FakeGrimoire> openSystem(WidgetTester tester, {String role = 'admin'}) async {
      useDesktopWindow(tester);
      tester.view.physicalSize = const Size(1400, 1600);
      final s = FakeGrimoire(systems: [system], books: [book('a'), book('b'), book('c')]);
      s.me = {...s.me, 'role': role};
      for (final id in ['a', 'b', 'c']) {
        s.duplicates.copy(id, title: 'Book $id');
      }
      await tester.pumpWidget(
        testApp(
          store: MemorySourceStore([remoteSource('a', 'home.example')], 'a'),
          servers: {'home.example': s},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mothership'));
      await tester.pumpAndSettle();
      return s;
    }

    testWidgets('books picked on a system page merge into one', (tester) async {
      final s = await openSystem(tester);
      await tapKey(tester, 'select-books');
      await tester.tap(find.text('Book a'));
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('bulk-merge'))).onPressed, isNull);
      expect(
        find.byTooltip('Select two or more copies of the same item to merge them.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Book b'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'bulk-merge');
      expect(find.byKey(const Key('merge-dialog')), findsOneWidget);
      // Left to the server: its pick comes back as the keeper.
      expect(calls(s, '"dry_run":true').first, contains('"merge_ids":["a","b"]'));
      expect(calls(s, '"dry_run":true').first, isNot(contains('keep_id')));
      await tapKey(tester, 'merge-confirm');
      expect(calls(s, '"dry_run":false').single, contains('"keep_id":"a","merge_ids":["b"]'));
      expect(find.text('Merged 1 copy into the one kept.'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('no merge for anyone but an admin', (tester) async {
      await openSystem(tester, role: 'gm');
      await tapKey(tester, 'select-books');
      await tester.tap(find.text('Book a'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bulk-merge')), findsNothing);
    });
  });
}

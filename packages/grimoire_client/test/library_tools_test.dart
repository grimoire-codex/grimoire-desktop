import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

ScanStatusResponse scan(Map<String, Object?> json) =>
    ScanStatusResponse.fromJson({'running': true, ...json});

void main() {
  test('a running scan is described by its phase', () {
    final walk = scan({
      'phase': 'scanning',
      'total_books': 80,
      'scanned_books': 40,
      'total_maps': 20,
      'scanned_maps': 10,
    });
    expect(scanPhaseLabel(walk), 'Scanning… 50%');
    expect(phaseProgress(walk), 0.5);
    expect(scanDetail(walk), '50% (50/100) · 40/80 books · 10/20 maps');
    // Rounded, not cut: 5 of 14 is 36%.
    expect(
      scanPhaseLabel(scan({'phase': 'scanning', 'total_books': 14, 'scanned_books': 5})),
      'Scanning… 36%',
    );
    // Before any totals: no percentage, no bar.
    expect(scanPhaseLabel(scan({'phase': 'scanning'})), 'Scanning…');
    expect(phaseProgress(scan({'phase': 'scanning'})), isNull);
    expect(scanDetail(scan({'phase': 'scanning'})), isNull);
    expect(scanPhaseLabel(scan({})), 'Scanning…');

    final indexing = scan({'phase': 'indexing', 'indexed': 3, 'to_index': 12});
    expect(scanPhaseLabel(indexing), 'Indexing PDFs… 3 / 12');
    expect(phaseProgress(indexing), 0.25);
    expect(scanDetail(indexing), '25% - 3 of 12 PDFs indexed');
    final ocr = scan({'phase': 'ocr', 'ocr_done': 1, 'total_ocr': 4, 'ocr_current': 'Old.pdf'});
    expect(scanPhaseLabel(ocr), 'OCR… 1 / 4');
    expect(scanCurrent(ocr), 'Old.pdf');
    expect(
      scanPhaseLabel(scan({'phase': 'reconciling', 'step_done': 1, 'step_total': 3})),
      'Checking for missing files… 33%',
    );
    expect(
      scanPhaseLabel(scan({'phase': 'pruning', 'step_done': 2, 'step_total': 5})),
      'Removing vanished systems… 2 / 5',
    );
    expect(
      scanPhaseLabel(scan({'phase': 'thumbnails', 'thumbs_done': 1, 'total_thumbs': 2})),
      'Rendering model previews (1/2)…',
    );
    expect(
      scanCurrent(scan({'phase': 'thumbnails', 'thumbs_current': 'dragon.stl'})),
      'dragon.stl',
    );
  });

  test('a finished scan lists what it found', () {
    expect(
      scanFindings(
        scan({
          'running': false,
          'new_books': 1,
          'new_maps': 3,
          'new_audio': 1,
          'new_models': 2,
          'indexed': 4,
          'updated_books': 2,
        }),
      ),
      ['+1 book', '+3 maps', '+1 audio track', '+2 3D models', '4 PDFs indexed', '2 updated'],
    );
    expect(scanFindings(scan({'running': false})), isEmpty);
    expect(rescanModes.keys, ['new', 'missing', 'replace']);
    expect(rescanModes['replace']!.warning, isNotNull);
  });

  test('the schedule is shown in local time, the day moving with it', () {
    const tokyo = Duration(hours: 9);
    // 20:00 Sunday UTC is 05:00 Monday in Tokyo, and back again.
    final local = scheduleToLocal((weekday: 6, hour: 20, minute: 0), tokyo);
    expect(local, (weekday: 0, hour: 5, minute: 0));
    expect(scheduleToUtc(local, tokyo), (weekday: 6, hour: 20, minute: 0));
    const newfoundland = Duration(hours: -3, minutes: -30);
    final utc = scheduleToUtc((weekday: 0, hour: 22, minute: 45), newfoundland);
    expect(utc, (weekday: 1, hour: 2, minute: 15));
    expect(scheduleToLocal(utc, newfoundland), (weekday: 0, hour: 22, minute: 45));
    expect(scheduleIntervals.keys, ['off', 'hourly', 'daily', 'weekly']);
  });

  test('watching: each mode and state in words', () {
    expect(watchModeHelp('poll', 120), contains('every 120 seconds'));
    expect(watchModeHelp('events', 120), contains('only hears about changes made on this machine'));
    expect(watchModeHelp('auto', 120), contains('network'));
    expect(
      watchStateText(LibraryWatchState.fromJson({'state': 'polling'}), 60),
      'Checking for changes every 60 seconds.',
    );
    expect(
      watchStateText(
        LibraryWatchState.fromJson({'state': 'unavailable', 'detail': 'no inotify'}),
        60,
      ),
      "Can't watch the library: no inotify",
    );
    expect(
      watchStateText(LibraryWatchState.fromJson({'state': 'off'}), 60),
      startsWith('Not watching'),
    );
  });

  test('cleanup counts, and a whole kind gone looks like an unmounted folder', () {
    final p = CleanupPreviewResponse.fromJson({
      'missing': {'books': 2, 'maps': 1, 'tokens': 0, 'audio': 1, 'models': 0},
      'total': {'books': 90, 'maps': 1, 'tokens': 5, 'audio': 40, 'models': 0},
      'library_unavailable': false,
    });
    expect(countSum(p.missing), 4);
    expect(countLines(p.missing), ['2 books', '1 map', '1 audio file']);
    expect(wholeKindMissing(p), isTrue);
    final partial = CleanupPreviewResponse.fromJson({
      'missing': {'books': 2},
      'total': {'books': 90},
    });
    expect(wholeKindMissing(partial), isFalse);
  });

  test('naming: what each preview row can have done', () {
    PreviewRow row(String title, String rename, [List<String> missing = const []]) =>
        PreviewRow.fromJson({
          'id': 'b',
          'filename': 'x.pdf',
          'title_status': title,
          'rename_status': rename,
          'missing': missing,
        });
    expect(isActionable(row('change', 'same')), isTrue);
    expect(isActionable(row('same', 'ok')), isTrue);
    expect(isActionable(row('no_match', 'missing')), isFalse);
    expect(
      renameProblem(row('same', 'missing', ['year', 'publisher'])),
      'Missing {year}, {publisher}',
    );
    expect(renameProblem(row('same', 'conflict')), 'Name already taken');
    expect(renameProblem(row('same', 'ok')), isNull);
    expect(namingFolder('books'), isTrue);
    expect(namingFolder('books/Alien'), isTrue);
    expect(namingFolder('booksy'), isFalse);
    expect(namingFolder('maps/x'), isFalse);
  });

  test('variant rules: kinds follow the collection', () {
    expect(variantKindsFor('token'), [
      'version',
      'color-variation',
      'black-and-white',
      'video',
      'image',
      'other',
    ]);
    final all = variantKindsFor(null);
    expect(all.last, 'other');
    expect(all.toSet().length, all.length);
    expect(all, containsAll(['gridless', 'presupported', 'remix']));
    for (final k in all) {
      expect(variantKindNames.containsKey(k), isTrue, reason: '$k has a name');
    }
    const gridless = VariantRule(match: 'prefix', value: 'GL_', kind: 'gridless', label: '');
    expect(withCollection(gridless, 'map').kind, 'gridless');
    expect(withCollection(gridless, 'token').kind, isNull);
    expect(withCollection(gridless, 'token').value, 'GL_');
  });

  test('client: scans, cleanup, naming and variant rules', () async {
    final sent = <(String, String, Object?)>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://grimoire.example'),
      httpClient: MockClient((r) async {
        sent.add((
          r.method,
          '${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}',
          r.body.isEmpty ? null : jsonDecode(r.body),
        ));
        return switch (r.url.path) {
          '/api/scan-status' => _json({'running': true, 'phase': 'indexing'}),
          '/api/rescan' => _json({'status': 'scan_started'}),
          '/api/cancel-scan' => _json({'status': 'stop_requested'}),
          '/api/maintenance/cleanup-missing/preview' => _json({
            'missing': {'books': 1},
            'total': {'books': 2},
            'library_unavailable': false,
          }),
          '/api/maintenance/cleanup-missing' => _json({
            'removed': {'books': 1, 'systems': 0},
          }),
          '/api/naming/folders' when r.method == 'GET' => _json({
            'rules': [
              {'path': 'books/A', 'pattern': '{title}', 'exists': true, 'renderable': true},
            ],
            'fields': ['title', 'year'],
            'read_fields': ['title'],
          }),
          '/api/naming/folders' when r.method == 'PUT' => _json({
            'path': 'books/A',
            'pattern': '{title} ({year})',
            'exists': true,
            'renderable': true,
          }),
          '/api/naming/folders' => _json({'status': 'ok'}),
          '/api/naming/preview' => _json({
            'path': 'books/A',
            'pattern': '{title}',
            'renderable': true,
            'writable': true,
            'total': 0,
            'truncated': false,
            'rows': <Object?>[],
          }),
          '/api/naming/apply-titles' => _json({
            'updated': ['b1'],
            'skipped': <Object?>[],
          }),
          '/api/naming/rename' => _json({
            'renamed': [
              {'id': 'b1', 'from': 'a.pdf', 'to': 'A.pdf'},
            ],
            'skipped': <Object?>[],
          }),
          _ => _json({
            'rules': [
              {
                'match': 'prefix',
                'value': 'GL_',
                'kind': 'gridless',
                'label': '',
                'collection': 'map',
              },
            ],
          }),
        };
      }),
    );
    expect((await client.scanStatus()).phase, 'indexing');
    expect(await client.rescan(metadataMode: 'missing'), 'scan_started');
    expect(await client.cancelScan(), 'stop_requested');
    expect((await client.cleanupPreview()).missing.books, 1);
    expect((await client.cleanupMissing()).removed.books, 1);
    expect((await client.namingRules()).fields, ['title', 'year']);
    expect(
      (await client.saveNamingRule('books/A', '{title} ({year})')).pattern,
      '{title} ({year})',
    );
    await client.removeNamingRule('books/A');
    await client.namingPreview('books/A');
    await client.namingPreview('books/A', pattern: '{title}');
    expect((await client.applyNamingTitles('books/A', ['b1'])).updated, ['b1']);
    expect((await client.renameToPattern('books/A', ['b1'])).renamed.single.from, 'a.pdf');
    final rules = await client.variantRules();
    await client.saveVariantRules(rules);
    expect(sent.map((s) => '${s.$1} ${s.$2}'), [
      'GET /api/scan-status',
      'POST /api/rescan',
      'POST /api/cancel-scan',
      'GET /api/maintenance/cleanup-missing/preview',
      'POST /api/maintenance/cleanup-missing',
      'GET /api/naming/folders',
      'PUT /api/naming/folders',
      'DELETE /api/naming/folders?path=books%2FA',
      'POST /api/naming/preview',
      'POST /api/naming/preview',
      'POST /api/naming/apply-titles',
      'POST /api/naming/rename',
      'GET /api/naming/variant-rules',
      'PUT /api/naming/variant-rules',
    ]);
    expect(sent[1].$3, {'metadata_mode': 'missing', 'scope': null});
    expect(sent[6].$3, {'path': 'books/A', 'pattern': '{title} ({year})'});
    expect(sent[8].$3, {'path': 'books/A'});
    expect(sent[9].$3, {'path': 'books/A', 'pattern': '{title}'});
    expect(sent[10].$3, {
      'path': 'books/A',
      'ids': ['b1'],
    });
    expect(sent[13].$3, {
      'rules': [
        {'collection': 'map', 'kind': 'gridless', 'label': '', 'match': 'prefix', 'value': 'GL_'},
      ],
    });
  });
}

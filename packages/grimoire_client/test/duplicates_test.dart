import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_client/src/json.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Map<String, Object?> member(
  String id, {
  int size = 100,
  int? pages,
  bool missing = false,
  String? hash,
}) => {
  'id': id,
  'filename': '$id.pdf',
  'relative_path': 'books/$id.pdf',
  'file_size': size,
  'page_count': pages,
  'is_missing': missing,
  'content_hash': hash,
};

DuplicateGroupOut group(
  List<Map<String, Object?>> members, {
  String type = 'book',
  String? suggested,
  List<String> reasons = const [],
  String id = 'g',
}) => DuplicateGroupOut.fromJson({
  'id': id,
  'resource_type': type,
  'confidence': 0.9,
  'members': members,
  'suggested_parent_id': suggested,
  'reasons': reasons,
});

MergeResult result(Map<String, Object?> json) =>
    MergeResult.fromJson({'keep_id': 'a', 'resource_type': 'book', 'merge_ids': [], ...json});

void main() {
  test('duplicates calls send what the server expects', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add(
          '${r.method} ${Uri.decodeFull(r.url.toString().replaceFirst('https://g.example', ''))} ${r.body}'
              .trim(),
        );
        final Object body = switch (r.url.path) {
          '/api/duplicates/scan-status' => {'running': true, 'scanned': 2, 'total': 4},
          '/api/duplicates/groups' => {
            'groups': [
              {'id': 'g1', 'resource_type': 'book', 'confidence': 1, 'members': []},
            ],
          },
          '/api/duplicates/compare' => {
            'items': [
              {
                'id': 'a',
                'filename': 'a.pdf',
                'variant_main': {'id': 'm', 'variant_count': 2},
              },
            ],
            'differences': [
              {
                'field': 'title',
                'same': false,
                'values': ['A', null],
              },
            ],
            'page_count_min': 3,
          },
          '/api/duplicates/merge' => {
            'keep_id': 'a',
            'resource_type': 'book',
            'merge_ids': ['b'],
          },
          '/api/duplicates/merge-batch' => {'merged': 2, 'failed': 1},
          '/api/duplicates/link' => {
            'linked': ['b'],
            'parent_id': 'a',
            'errors': [
              {'id': 'c', 'detail': 'Already a version'},
            ],
          },
          '/api/duplicates/dismissals' => {
            'dismissals': [
              {
                'id': 'd1',
                'resource_type': 'map',
                'member_ids': ['x', 'y'],
                'member_names': ['X'],
              },
            ],
          },
          '/api/duplicates/dismiss' => {'id': 'd2', 'resource_type': 'book'},
          _ => {'status': 'ok'},
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    expect((await client.duplicateScanStatus()).running, isTrue);
    await client.startDuplicateScan(['book', 'map'], 'high');
    expect((await client.cancelDuplicateScan()).status, 'ok');
    expect((await client.duplicateGroups()).groups.single.id, 'g1');
    final c = await client.compareDuplicates('book', ['a', 'b']);
    expect(c.items.single.variantMain?.variantCount, 2);
    expect(c.differences.single.values, ['A', null]);
    expect(c.pageCountMin, 3);
    await client.mergeDuplicates('book', mergeIds: ['a', 'b'], dryRun: true);
    await client.mergeDuplicates('book', keepId: 'a', mergeIds: ['b'], deleteFiles: true);
    expect(
      (await client.mergeDuplicatesBatch([
        {
          'resource_type': 'book',
          'keep_id': 'a',
          'merge_ids': ['b'],
        },
      ], dryRun: true)).failed,
      1,
    );
    final link = await client.linkVersions('book', 'a', [
      {'id': 'b', 'kind': 'version', 'label': ''},
    ], parentKind: '');
    expect(link.errors.single['detail'], 'Already a version');
    await client.linkVersions('map', 'a', [
      {'id': 'b', 'kind': 'gridless', 'label': 'v2'},
    ]);
    await client.copyDuplicateMetadata('book', sourceId: 'b', targetId: 'a', fields: ['title']);
    expect((await client.dismissDuplicates('book', ['a', 'b'])).id, 'd2');
    expect((await client.duplicateDismissals()).single.memberNames, ['X']);
    await client.undismissDuplicates('d1');
    expect(sent, [
      'GET /api/duplicates/scan-status',
      'POST /api/duplicates/scan {"resource_types":["book","map"],"accuracy":"high"}',
      'POST /api/duplicates/cancel-scan',
      'GET /api/duplicates/groups?limit=200',
      'GET /api/duplicates/compare?resource_type=book&ids=a&ids=b',
      'POST /api/duplicates/merge {"resource_type":"book","merge_ids":["a","b"],"delete_files":false,"dry_run":true}',
      'POST /api/duplicates/merge {"resource_type":"book","keep_id":"a","merge_ids":["b"],"delete_files":true,"dry_run":false}',
      'POST /api/duplicates/merge-batch {"merges":[{"resource_type":"book","keep_id":"a","merge_ids":["b"]}],"delete_files":false,"dry_run":true}',
      'POST /api/duplicates/link {"resource_type":"book","parent_id":"a","children":[{"id":"b","kind":"version","label":""}],"parent_kind":""}',
      'POST /api/duplicates/link {"resource_type":"map","parent_id":"a","children":[{"id":"b","kind":"gridless","label":"v2"}]}',
      'POST /api/duplicates/merge-metadata {"resource_type":"book","source_id":"b","target_id":"a","fields":["title"],"overwrite":true}',
      'POST /api/duplicates/dismiss {"resource_type":"book","member_ids":["a","b"],"note":""}',
      'GET /api/duplicates/dismissals',
      'DELETE /api/duplicates/dismissals/d1',
    ]);
  });

  test(
    'the keeper: a file on disk, then more pages, then more bytes; the suggestion breaks a tie',
    () {
      expect(
        pickKeeper(group([member('a', size: 900, missing: true), member('b', size: 10)]))?.id,
        'b',
      );
      expect(
        pickKeeper(group([member('a', pages: 10, size: 900), member('b', pages: 12)]))?.id,
        'b',
      );
      expect(pickKeeper(group([member('a', size: 5), member('b', size: 9)]))?.id, 'b');
      expect(pickKeeper(group([member('a'), member('b')]))?.id, 'a');
      expect(pickKeeper(group([member('a'), member('b')], suggested: 'b'))?.id, 'b');
      expect(pickKeeper(group([member('a', size: 900), member('b')], suggested: 'b'))?.id, 'a');
      expect(pickKeeper(group([])), isNull);
      expect(keeperScore(null), -1);
    },
  );

  test('match strength and filters', () {
    final exact = group([member('a', hash: 'h'), member('b', hash: 'h')], id: 'e');
    final mixed = group(
      [member('a', hash: 'h'), member('b', hash: 'x')],
      reasons: ['text'],
      id: 't',
    );
    final named = group([member('a'), member('b')], type: 'map', id: 'n');
    final lone = group([member('a', hash: 'h')], id: 'l');
    final blank = group([member('a', hash: ''), member('b', hash: '')], id: 'b');
    expect(isExactGroup(exact), isTrue);
    expect(isExactGroup(lone), isFalse);
    expect(isExactGroup(blank), isFalse);
    expect(isExactGroup(named), isFalse);
    expect(matchStrength(exact), 'exact');
    expect(matchStrength(mixed), 'text');
    expect(matchStrength(named), 'metadata');
    final all = [exact, mixed, named];
    expect(filterGroups(all).map((g) => g.id), ['e', 't', 'n']);
    expect(filterGroups(all, type: 'map').map((g) => g.id), ['n']);
    expect(filterGroups(all, match: 'text').map((g) => g.id), ['t']);
    expect(filterGroups(all, type: 'book', match: 'metadata'), isEmpty);
    expect(groupMerge(group([member('a', size: 1), member('b', size: 5), member('c', size: 2)])), {
      'resource_type': 'book',
      'keep_id': 'b',
      'merge_ids': ['a', 'c'],
    });
  });

  test('a merge summary says what moves, fills, and leaves the disk', () {
    final one = result({
      'fields': [
        {'field': 'publisher', 'from_id': 'b', 'value': 'X'},
        {'field': 'weird', 'from_id': 'b', 'value': 1},
      ],
      'tags_added': ['sci-fi'],
      'references': {
        'bookmarks': {'moved': 2, 'deduplicated': 1},
        'favorites': {'moved': 1},
        'unknown': {'moved': 4},
      },
      'variants_reparented': 1,
      'keeper_promoted': true,
      'files': [
        {'id': 'b', 'path': 'books/b.pdf', 'delete': true},
        {'id': 'c', 'path': 'books/c.pdf'},
      ],
      'warnings': [
        {'code': 'page_mismatch', 'count': 2, 'pages': 10, 'keep_pages': 8, 'out_of_range': 1},
        {'code': 'keep_missing'},
        {'code': 'something_new'},
      ],
    });
    final lines = mergeSummary([one]);
    expect(
      [for (final l in lines) l.text],
      [
        'Fills in Publisher, weird from the other copies.',
        'Adds tags: sci-fi.',
        'Moves to the kept copy:',
        '1 version moves under the kept copy.',
        'The kept copy becomes the main version of its family.',
        'Deletes 1 file from disk:',
        'Leaves 1 file on disk - only its library entry is removed.',
        'Not 2 bookmarks'.isEmpty ? '' : lines[7].text,
        'The copy you are keeping has no file on disk.',
        'something_new',
      ],
    );
    expect(lines[2].items, ['3 bookmarks (1 already there, so merged into it)', '1 favorite']);
    expect(lines[5].tone, 'danger');
    expect(lines[5].items, ['books/b.pdf']);
    expect(
      lines[7].text,
      "2 bookmarks move from a 10-page copy to a 8-page one, so they may not land on the same "
      "content. 1 point past the kept copy's last page.",
    );
    expect(lines[7].tone, 'warning');

    expect(
      [
        for (final l in mergeSummary([result({})])) l.text,
      ],
      ['Nothing points at the other copies, so nothing needs moving.'],
    );
    expect(mergeSummary([]), isEmpty);

    // A batch is summed, and doesn't list each file.
    final batch = mergeSummary([
      result({
        'fields': [
          {'field': 'year', 'from_id': 'b', 'value': 1},
        ],
        'references': {
          'tags': {'moved': 1},
        },
        'files': [
          {'id': 'b', 'path': 'b', 'delete': true},
        ],
        'variants_reparented': 2,
      }),
      result({
        'fields': [
          {'field': 'isbn', 'from_id': 'c', 'value': 1},
        ],
        'references': {
          'tags': {'moved': 2},
        },
        'files': [
          {'id': 'c', 'path': 'c', 'delete': true},
          {'id': 'd', 'path': 'd'},
          {'id': 'e', 'path': 'e'},
        ],
        'keeper_promoted': true,
      }),
    ]);
    expect(
      [for (final l in batch) l.text],
      [
        'Fills in 2 blank fields from the other copies.',
        'Moves to the kept copy:',
        '2 versions move under the kept copy.',
        'Deletes 2 files from disk:',
        'Leaves 2 files on disk - only their library entries are removed.',
      ],
    );
    expect(batch[1].items, ['3 tags']);
    expect(batch[3].items, isEmpty);
    expect(
      mergeSummary([
        result({
          'fields': [
            {'field': 'year', 'from_id': 'b', 'value': 1},
          ],
        }),
        result({}),
      ]).first.text,
      'Fills in 1 blank field from the other copies.',
    );
    expect(
      mergeWarningText(
        MergeWarning.fromJson({'code': 'page_mismatch', 'count': 1, 'pages': 3, 'keep_pages': 2}),
      ),
      startsWith('1 bookmark moves from a 3-page copy'),
    );
    expect(
      mergeWarningText(MergeWarning.fromJson({'code': 'read_only'})),
      'The library is mounted read-only, so the other files cannot be deleted.',
    );
  });

  test('a list whose items may be null keeps each in its place', () {
    expect(readNullableList(['a', null, 3, 'b'], readString), ['a', null, null, 'b']);
    expect(readNullableList('no', readString), isNull);
    expect(
      CompareDifference.fromJson({
        'field': 'year',
        'values': [null, '1999'],
      }).values,
      [null, '1999'],
    );
  });

  test('facts, progress, counts and kinds', () {
    expect(
      copyFacts(fileSize: 2048, pageCount: 12, system: 'Mothership', missing: true),
      '2.0 KB · 12p · Mothership · File missing',
    );
    expect(copyFacts(fileSize: 10, pageCount: 0, system: ''), '10 B');
    expect(
      scanProgressText(
        ScanStatus.fromJson({
          'resource_type': 'book',
          'phase': 'hashing',
          'scanned': 1,
          'total': 3,
        }),
      ),
      'book · hashing · 33%',
    );
    expect(
      scanProgressText(ScanStatus.fromJson({'phase': 'grouping', 'scanned': 9, 'total': 3})),
      'grouping · 100%',
    );
    expect(scanProgressText(const ScanStatus()), '');
    expect(
      referenceCountsText({'bookmarks': 2, 'favorites': 1, 'tags': 0, 'odd': 3}),
      '2 bookmarks, 1 favorite, 3 odd',
    );
    expect(referenceCountsText({}), '');
    expect(versionKindsFor('token'), contains('color-variation'));
    expect(versionKindsFor('token', 'printer-friendly').last, 'printer-friendly');
    expect(versionKindsFor('book', 'version').where((k) => k == 'version'), hasLength(1));
    expect(duplicateFieldName('isbn'), 'ISBN');
    expect(duplicateFieldName('odd'), 'odd');
  });
}

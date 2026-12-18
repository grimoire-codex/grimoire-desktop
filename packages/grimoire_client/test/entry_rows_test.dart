import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

void main() {
  const spells = {
    'type': 'content_list',
    'per_entry_fields': {
      'prepared': {'type': 'checkbox', 'default': false},
      'uses': {'type': 'number', 'default': 0, 'default_from': 'row.level * 2'},
      'note': {'type': 'text', 'default_from': 'no_such_function(1)'},
      'attuned': {'type': 'checkbox', 'visible_if': 'row.attunement'},
      'locked': {'type': 'text', 'disabled_if': 'row.level > 2'},
    },
    'row_computed': {'dc': '8 + row.level', 'double_dc': 'row.dc * 2'},
  };

  group('entryRow', () {
    test('is the entry with the per-entry values on top, and its id', () {
      final row = entryRow(
        spells,
        {
          '_ref': 'fireball',
          '_per': {'uses': 1},
        },
        {
          '_entries': {
            'fireball': {'level': 3, 'uses': 9},
          },
        },
      );
      expect(row, {'level': 3, 'uses': 1, '_ref': 'fireball', 'dc': 11, 'double_dc': 22});
    });

    test('reads a freeform entry as written, and an unresolved one as its notes', () {
      expect(entryRow(null, {'_inline': true, 'name': 'Mine'}, null), {
        '_inline': true,
        'name': 'Mine',
      });
      expect(
        entryRow(null, {
          '_ref': 'x',
          '_per': {'a': 1},
        }, const {}),
        {'a': 1, '_ref': 'x'},
      );
      expect(entryRow(null, 'not a row', null), isNull);
    });
  });

  test('perEntryState reads the row, and a broken condition keeps access', () {
    final fields = spells['per_entry_fields']! as Json;
    expect(perEntryState(fields['attuned'] as Json, {'attunement': true}, null).shown, isTrue);
    expect(perEntryState(fields['attuned'] as Json, {'attunement': false}, null).shown, isFalse);
    expect(perEntryState(fields['locked'] as Json, {'level': 3}, null).locked, isTrue);
    expect(perEntryState(fields['locked'] as Json, {'level': 1}, null).locked, isFalse);
    expect(perEntryState({'visible_if': '(('}, const {}, null), (shown: true, locked: false));
  });

  group('startEntryRow', () {
    test('starts each per-entry field from its default, then its default_from', () {
      var read = 0;
      final row = startEntryRow(spells, {'_ref': 'fireball', '_source': 'srd'}, {'level': 3}, () {
        read++;
        return const {};
      });
      expect(row, {
        '_ref': 'fireball',
        '_source': 'srd',
        '_per': {'prepared': false, 'uses': 6},
      });
      expect(read, 1, reason: 'the sheet is read once, for the default_from');
    });

    test('keeps what the row sets already, and skips the sheet when nothing derives', () {
      final row = startEntryRow(
        {
          'per_entry_fields': {
            'prepared': {'type': 'checkbox', 'default': false},
          },
        },
        {
          '_ref': 'a',
          '_per': {'prepared': true},
        },
        null,
        () => fail('no default_from to work out'),
      );
      expect(row, {
        '_ref': 'a',
        '_per': {'prepared': true},
      });
    });

    test('a per-entry content_ref takes a text result as the id to pick', () {
      final row = startEntryRow(
        {
          'per_entry_fields': {
            'focus': {'type': 'content_ref', 'default_from': 'row.focus_id'},
            'count': {'type': 'number', 'default_from': "'4'"},
            'flag': {'type': 'checkbox', 'default_from': '1'},
          },
        },
        {'_inline': true, 'name': 'Mine', 'focus_id': ' wand '},
        null,
        () => const {},
      );
      expect(row['_per'], {
        'focus': {'_ref': 'wand'},
        'count': 4,
        'flag': true,
      });
    });

    test('a field-less list adds the row unchanged', () {
      final item = {'_ref': 'a'};
      expect(identical(startEntryRow(const {}, item, null, () => const {}), item), isTrue);
    });
  });

  test('entryNoteText works out the note with the candidate as entry', () {
    final entry = noteEntry(
      entryId: 'fireball',
      source: 'srd',
      name: 'Fireball',
      data: {'level': 3},
    );
    expect(entry, {'level': 3, 'name': 'Fireball', '_ref': 'fireball', '_source': 'srd'});
    expect(entryNoteText("concat('Lv ', entry.level)", entry, null), 'Lv 3');
    expect(entryNoteText('entry.level + bonus', entry, {'bonus': 2}), '5');
    expect(entryNoteText('((', entry, null), '');
    expect(entryNoteText('entry', entry, null), '');
    expect(entryNoteText(null, entry, null), '');
  });
}

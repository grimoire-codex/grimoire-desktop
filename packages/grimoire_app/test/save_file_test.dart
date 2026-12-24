import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/widgets/save_file.dart';
import 'package:path/path.dart' as p;

void main() {
  test('a name is made safe to give a file', () {
    for (final (name, safe) in [
      ('Map: one/two.png', 'Map- one-two.png'),
      (r'..\..\Startup\x.bat', r'-..-Startup-x.bat'),
      ('..', 'file'),
      (' . ', 'file'),
      ('a\nb\u0000.pdf', 'ab.pdf'),
      ('NUL.pdf', '_NUL.pdf'),
      ('com1', '_com1'),
      ('Console.pdf', 'Console.pdf'),
      ('v1.2 notes.txt', 'v1.2 notes.txt'),
    ]) {
      expect(safeFileName(name), safe);
    }
  });

  test('writes what arrives, and says why it stopped', () async {
    final dir = await Directory.systemTemp.createTemp('save');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'a.txt'));
    await writeStream(file, Stream.fromIterable(['ab'.codeUnits, 'cd'.codeUnits]));
    expect(file.readAsStringSync(), 'abcd');
    Stream<List<int>> breaks() async* {
      yield 'ef'.codeUnits;
      throw const FormatException('cut off');
    }

    await expectLater(writeStream(file, breaks()), throwsFormatException);
  });
}

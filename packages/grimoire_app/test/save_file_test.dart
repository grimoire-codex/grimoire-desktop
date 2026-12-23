import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/widgets/save_file.dart';
import 'package:path/path.dart' as p;

void main() {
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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_desktop/local/pdf_reader.dart';
import 'package:pdfrx/pdfrx.dart';

/// The real PDFium reader on a real PDF (test/fixtures/sample.pdf: three
/// letter-size pages, "Page N: roll a panic check…", outline Introduction→1,
/// Panic→2), so a pdfrx upgrade that changes behaviour shows up here.
void main() {
  setUpAll(() => Pdfrx.cacheDirectoryPath = Directory.systemTemp.path);

  test('reads pages, size, outline, text and a cover', () async {
    final facts = await PdfrxReader().read('test/fixtures/sample.pdf', thumbnailWidth: 200);
    expect(facts.pageCount, 3);
    expect((facts.pageWidth, facts.pageHeight), (612.0, 792.0));
    expect(facts.outline.map((e) => (e.title, e.page, e.level)), [
      ('Introduction', 1, 1),
      ('Panic', 2, 1),
    ]);
    expect(facts.pageTexts[1], contains('Page 2: roll a panic check'));
    final png = facts.thumbnailPng!;
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
  });

  test('counts pages without a full read', () async {
    expect(await PdfrxReader().pageCount('test/fixtures/sample.pdf'), 3);
  });

  test('a file that is not a PDF fails to read', () async {
    final bogus = File('${Directory.systemTemp.path}/not-a-pdf-$pid.pdf')
      ..writeAsStringSync('hello');
    addTearDown(bogus.deleteSync);
    await expectLater(PdfrxReader().read(bogus.path, thumbnailWidth: 100), throwsA(anything));
  });
}

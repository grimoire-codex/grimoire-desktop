import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_desktop/campaigns/sheet_form.dart';
import 'package:pdfrx/pdfrx.dart';

/// The real PDFium form engine on test/fixtures/sheet_form.pdf: two letter
/// pages with Name (on both), Notes (multiline), Inspired (check box), Class
/// (combo: Fighter, Wizard, Rogue), Alignment (radio: Good, Evil), Level
/// (read-only) and Ring (check box, on, page 2). Made by
/// test/fixtures/make_sheet_form.py with PyMuPDF, so the fields are as another
/// app writes them.
void main() {
  setUpAll(() => Pdfrx.cacheDirectoryPath = Directory.systemTemp.path);
  final pdf = File('test/fixtures/sheet_form.pdf').readAsBytesSync();
  final engine = PdfiumSheetFormEngine();

  SheetField field(SheetForm form, String name, {int page = 0}) =>
      form.fields.firstWhere((f) => f.name == name && f.page == page);

  test('reads every field, where it sits and what it holds', () async {
    final form = await engine.read(pdf);
    expect(form.pages, [const Size(612, 792), const Size(612, 792)]);
    expect(form.fillable, isTrue);
    expect(
      [for (final f in form.fields) '${f.page}:${f.name}:${f.kind.name}'],
      [
        '0:Name:text',
        '0:Notes:text',
        '0:Inspired:checkbox',
        '0:Class:choice',
        '0:Alignment:radio',
        '0:Alignment:radio',
        '0:Level:text',
        '1:Name:text',
        '1:Ring:checkbox',
      ],
    );
    // PyMuPDF placed Name at (120, 82)-(400, 100) from the top-left.
    final name = field(form, 'Name');
    expect(name.rect.left, closeTo(120, 0.1));
    expect(name.rect.top, closeTo(82, 0.1));
    expect(name.rect.right, closeTo(400, 0.1));
    expect(name.rect.bottom, closeTo(100, 0.1));
    expect(name.value, 'Ash');
    expect(field(form, 'Notes').multiline, isTrue);
    expect(field(form, 'Level').readOnly, isTrue);
    expect(field(form, 'Class').options, ['Fighter', 'Wizard', 'Rogue']);
    expect(field(form, 'Class').value, 'Fighter');
    final radios = form.fields.where((f) => f.name == 'Alignment').toList();
    expect([for (final r in radios) (r.exportValue, r.checked)], [('Good', true), ('Evil', false)]);
    expect(form.values(), {
      'Name': 'Ash',
      'Notes': '',
      'Inspired': false,
      'Class': 'Fighter',
      'Alignment': 'Good',
      'Level': '3',
      'Ring': true,
    });
  });

  test('fills a copy that reads back with the new values', () async {
    final form = await engine.read(pdf);
    final edited = {
      ...form.values(),
      'Name': 'Wren Ashdown',
      'Notes': 'Owes the ferryman.\nHates rats.',
      'Inspired': true,
      'Class': 'Rogue',
      'Alignment': 'Evil',
      'Ring': false,
      'Level': '20',
    };
    final filled = await engine.fill(pdf, changedValues(form.values(), edited));
    expect(String.fromCharCodes(filled.sublist(0, 5)), '%PDF-');

    final again = await engine.read(filled);
    expect(again.values(), {
      ...edited,
      // A read-only field keeps its value.
      'Level': '3',
    });
    // The name repeated on page 2 is the same field.
    expect(field(again, 'Name', page: 1).value, 'Wren Ashdown');
    // The original is untouched.
    expect((await engine.read(pdf)).values()['Name'], 'Ash');
  });

  test('a page draws without its fields, at the asked width', () async {
    final image = await engine.renderPage(pdf, 1, pixelWidth: 306);
    expect((image.width, image.height), (306, 396));
    image.dispose();
  });

  test('a PDF without a form has nothing to fill', () async {
    final form = await engine.read(File('test/fixtures/sample.pdf').readAsBytesSync());
    expect(form.fields, isEmpty);
    expect(form.fillable, isFalse);
    expect(form.pages, hasLength(3));
  });

  test('something that is not a PDF fails to open', () async {
    await expectLater(engine.read(Uint8List.fromList('hello'.codeUnits)), throwsA(anything));
  });

  test('changedValues keeps only what changed', () {
    expect(changedValues({'a': '1', 'b': false}, {'a': '1', 'b': true, 'c': ''}), {
      'b': true,
      'c': '',
    });
  });
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/campaigns/sheet_form.dart';

import 'support/fakes.dart';

/// A sheet engine answering from [form], recording what it is asked to fill.
class FakeSheetEngine implements SheetFormEngine {
  FakeSheetEngine(this.form, {this.failFill = false});

  final SheetForm form;
  final bool failFill;
  final reads = <List<int>>[];
  final fills = <Map<String, Object>>[];

  @override
  Future<SheetForm> read(Uint8List pdf) async {
    reads.add(pdf);
    return form;
  }

  @override
  Future<ui.Image> renderPage(Uint8List pdf, int page, {required int pixelWidth}) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xffffffff), BlendMode.src);
    return recorder.endRecording().toImageSync(4, 4);
  }

  @override
  Future<Uint8List> fill(Uint8List pdf, Map<String, Object> values) async {
    if (failFill) throw StateError('PDFium said no');
    fills.add(values);
    return Uint8List.fromList('%PDF-filled'.codeUnits);
  }
}

SheetField f(
  String name,
  SheetFieldKind kind, {
  int page = 0,
  double top = 80,
  String value = '',
  bool checked = false,
  String exportValue = '',
  List<String> options = const [],
  bool readOnly = false,
}) => SheetField(
  name: name,
  kind: kind,
  page: page,
  rect: Rect.fromLTWH(100, top, 200, 18),
  value: value,
  checked: checked,
  exportValue: exportValue,
  options: options,
  readOnly: readOnly,
);

/// Name on both pages, Inspired, Alignment (Good/Evil), Class and a read-only Level.
final sheetForm = SheetForm(
  pages: const [Size(612, 792), Size(612, 792)],
  fields: [
    f('Name', SheetFieldKind.text, value: 'Vex'),
    f('Inspired', SheetFieldKind.checkbox, top: 120),
    f('Alignment', SheetFieldKind.radio, top: 160, exportValue: 'Good', checked: true),
    f('Alignment', SheetFieldKind.radio, top: 200, exportValue: 'Evil'),
    f('Class', SheetFieldKind.choice, top: 240, value: 'Fighter', options: ['Fighter', 'Rogue']),
    f('Level', SheetFieldKind.text, top: 280, value: '3', readOnly: true),
    f('Name', SheetFieldKind.text, page: 1, value: 'Vex'),
  ],
);

/// A group campaign c1 run by u1, with player p1 (Vex, membership m-p1) and p2.
FakeGrimoire table({bool group = true}) => FakeGrimoire()
  ..campaigns.add(
    FakeGrimoire.campaign(
      'c1',
      name: 'Fridays',
      group: group,
      players: [
        if (group) FakeGrimoire.player('p1', character: 'Vex'),
        if (group) FakeGrimoire.player('p2'),
      ],
    ),
  );

const pdf = Upload([37, 80, 68, 70], filename: 'Vex.pdf', contentType: 'application/octet-stream');

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> menu(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

class Recorder {
  final saved = <(String, Uint8List)>[];
  final opened = <(String, Uint8List)>[];
  final urls = <Uri>[];
  Upload? sheet;
  Upload? image;
}

Future<Recorder> open(
  WidgetTester tester,
  FakeGrimoire s, {
  SheetFormEngine? engine,
  Upload? sheet,
  Upload? image,
}) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rec = Recorder()
    ..sheet = sheet
    ..image = image;
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      sheetEngine: engine ?? FakeSheetEngine(sheetForm),
      pickSheet: () async => rec.sheet,
      pickImage: () async => rec.image,
      saveBytes: (name, bytes) async {
        rec.saved.add((name, bytes));
        return '/saved/$name';
      },
      openFile: (name, bytes) async {
        rec.opened.add((name, bytes));
        return true;
      },
      openUrl: (url) async {
        rec.urls.add(url);
        return true;
      },
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('campaign-c1')));
  await tester.pumpAndSettle();
  return rec;
}

void expectWrite(FakeGrimoire s, String call) => expect(s.campaignWrites.last.$1, call);

void main() {
  testWidgets('the GM uploads a player sheet, opens it, replaces it and removes it', (
    tester,
  ) async {
    final s = table();
    final rec = await open(tester, s, sheet: pdf);

    await menu(tester, 'sheet-add-p1', 'Upload a sheet…');
    expectWrite(s, 'POST /api/campaigns/c1/members/m-p1/sheet');
    expect(s.memberSheets['m-p1']!.$2, 'application/pdf');
    expect(find.text('Vex.pdf'), findsOneWidget);
    expect(find.byKey(const Key('sheet-fill-p1')), findsOneWidget);

    await tapKey(tester, 'sheet-open-p1');
    expect(rec.opened.single.$1, 'Vex.pdf');
    expect(rec.opened.single.$2, [37, 80, 68, 70]);

    // Replacing asks first, and offers to save the one there.
    rec.sheet = const Upload([1, 2], filename: 'vex-v2.png', contentType: '');
    await menu(tester, 'sheet-menu-p1', 'Replace with a file…');
    expect(find.textContaining("can't be got back"), findsOneWidget);
    await tapKey(tester, 'replace-save-first');
    expect(rec.saved.single.$1, 'Vex.pdf');
    await tapKey(tester, 'confirm');
    expect(s.memberSheets['m-p1']!.$1, 'vex-v2.png');
    expect(s.memberSheets['m-p1']!.$2, 'image/png');
    // A picture can't be filled in.
    expect(find.byKey(const Key('sheet-fill-p1')), findsNothing);

    await menu(tester, 'sheet-menu-p1', 'Remove sheet');
    await tapKey(tester, 'confirm');
    expectWrite(s, 'DELETE /api/campaigns/c1/members/m-p1/sheet');
    expect(find.byKey(const Key('sheet-add-p1')), findsOneWidget);
  });

  testWidgets('only a PDF or a picture under 15 MB is taken as a sheet', (tester) async {
    final s = table();
    await open(
      tester,
      s,
      sheet: const Upload([1], filename: 'notes.docx', contentType: ''),
    );
    await menu(tester, 'sheet-add-p1', 'Upload a sheet…');
    expect(find.text('notes.docx is not a PDF or a picture.'), findsOneWidget);
    expect(s.campaignWrites, isEmpty);
  });

  testWidgets('a sheet can be a link instead, opened in the browser', (tester) async {
    final s = table();
    final rec = await open(tester, s);

    await menu(tester, 'sheet-add-p1', 'Link to a sheet…');
    await tester.enterText(find.byKey(const Key('sheet-link')), 'javascript:alert(1)');
    await tapKey(tester, 'sheet-link-save');
    expect(find.text('Enter a web address starting with https://'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sheet-link')), ' https://dndbeyond.com/c/7 ');
    await tapKey(tester, 'sheet-link-save');
    expectWrite(s, 'PATCH /api/campaigns/c1/members/p1');
    expect(s.campaignWrites.last.$2, {'character_sheet_url': 'https://dndbeyond.com/c/7'});

    await tapKey(tester, 'sheet-open-p1');
    expect(rec.urls.single, Uri.parse('https://dndbeyond.com/c/7'));
    expect(find.byKey(const Key('sheet-fill-p1')), findsNothing);

    await menu(tester, 'sheet-menu-p1', 'Remove the link');
    expect(find.textContaining('stays where it is'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(s.campaignWrites.last.$2, {'character_sheet_url': ''});
    expect(find.byKey(const Key('sheet-add-p1')), findsOneWidget);
  });

  testWidgets('a blank sheet from the library is copied in and opened to fill', (tester) async {
    final s = table()
      ..sheetSources = {
        'books': [
          {'id': 'b1', 'name': 'Cairn character sheet'},
        ],
        'files': [
          {'id': 'f1', 'name': 'house-rules-sheet.pdf'},
        ],
      };
    final engine = FakeSheetEngine(sheetForm);
    await open(tester, s, engine: engine);

    await menu(tester, 'sheet-add-p1', 'Start from a blank sheet…');
    expect(find.text('FROM THE LIBRARY'), findsOneWidget);
    expect(find.text("FROM THE CAMPAIGN'S FILES"), findsOneWidget);
    await tapKey(tester, 'blank-book-b1');
    expectWrite(s, 'POST /api/campaigns/c1/members/m-p1/sheet/duplicate');
    expect(s.campaignWrites.last.$2, {'source_type': 'book', 'source_id': 'b1'});

    // Straight into the editor, on the copy.
    expect(find.byKey(const Key('sheet-editor')), findsOneWidget);
    expect(engine.reads.single, '%PDF-blank'.codeUnits);
    await tester.enterText(find.byKey(const Key('field-0')), 'Vex the Bold');
    await tapKey(tester, 'sheet-save');
    expect(s.memberSheets['m-p1']!.$1, 'Cairn character sheet.pdf');
    expect(s.memberSheets['m-p1']!.$3, '%PDF-filled'.codeUnits);
  });

  testWidgets('filling in a sheet writes only what changed', (tester) async {
    final s = table();
    s.memberSheets['m-p1'] = ('Vex.pdf', 'application/pdf', [37, 80, 68, 70]);
    final row = (s.campaigns.single['members'] as List).cast<Map<String, Object?>>()[1];
    row
      ..['has_sheet'] = true
      ..['character_sheet_filename'] = 'Vex.pdf';
    final engine = FakeSheetEngine(sheetForm);
    await open(tester, s, engine: engine);

    await tapKey(tester, 'sheet-fill-p1');
    expect(find.text('Vex’s sheet'), findsOneWidget);
    expect(find.byKey(const Key('sheet-page-1')), findsOneWidget);

    // The name typed on page 1 shows on page 2 too.
    await tester.enterText(find.byKey(const Key('field-0')), 'Vex Ashdown');
    await tester.pump();
    expect(find.text('Vex Ashdown'), findsNWidgets(2));
    // Read-only fields take no typing.
    expect(find.byKey(const Key('field-5')), findsNothing);
    expect(find.text('3'), findsOneWidget);

    await tapKey(tester, 'field-1');
    await tapKey(tester, 'field-3');
    await tapKey(tester, 'field-4');
    await tester.tap(find.text('Rogue').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'sheet-save');

    expect(engine.fills.single, {
      'Name': 'Vex Ashdown',
      'Inspired': true,
      'Alignment': 'Evil',
      'Class': 'Rogue',
    });
    expectWrite(s, 'POST /api/campaigns/c1/members/m-p1/sheet');
    final saved = s.memberSheets['m-p1']!;
    expect((saved.$1, saved.$2), ('Vex.pdf', 'application/pdf'));
    expect(saved.$3, '%PDF-filled'.codeUnits);
    expect(find.byKey(const Key('sheet-editor')), findsNothing);
    expect(find.text('Saved Vex’s sheet.'), findsOneWidget);
  });

  testWidgets('leaving the editor with changes asks first; unchanged it just closes', (
    tester,
  ) async {
    final s = table();
    s.memberSheets['m-p1'] = ('Vex.pdf', 'application/pdf', [37]);
    (s.campaigns.single['members'] as List).cast<Map<String, Object?>>()[1]
      ..['has_sheet'] = true
      ..['character_sheet_filename'] = 'Vex.pdf';
    final engine = FakeSheetEngine(sheetForm);
    await open(tester, s, engine: engine);

    await tapKey(tester, 'sheet-fill-p1');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sheet-editor')), findsNothing);

    await tapKey(tester, 'sheet-fill-p1');
    await tapKey(tester, 'field-1');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sheet-editor')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'discard');
    expect(find.byKey(const Key('sheet-editor')), findsNothing);
    expect(engine.fills, isEmpty);
    expect(s.campaignWrites, isEmpty);
  });

  testWidgets('a PDF with no fields says so, and a fill that fails says why', (tester) async {
    final s = table();
    s.memberSheets['m-p1'] = ('Vex.pdf', 'application/pdf', [37]);
    (s.campaigns.single['members'] as List).cast<Map<String, Object?>>()[1]
      ..['has_sheet'] = true
      ..['character_sheet_filename'] = 'Vex.pdf';
    await open(
      tester,
      s,
      engine: FakeSheetEngine(const SheetForm(pages: [Size(612, 792)], fields: [])),
    );
    await tapKey(tester, 'sheet-fill-p1');
    expect(find.textContaining('no form fields to fill in'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('sheet-save'))).onPressed, isNull);
  });

  testWidgets('a fill that fails keeps the editor open and says why', (tester) async {
    final s = table();
    s.memberSheets['m-p1'] = ('Vex.pdf', 'application/pdf', [37]);
    (s.campaigns.single['members'] as List).cast<Map<String, Object?>>()[1]
      ..['has_sheet'] = true
      ..['character_sheet_filename'] = 'Vex.pdf';
    await open(tester, s, engine: FakeSheetEngine(sheetForm, failFill: true));
    await tapKey(tester, 'sheet-fill-p1');
    await tapKey(tester, 'field-1');
    await tapKey(tester, 'sheet-save');
    expect(find.textContaining("couldn't be filled in"), findsOneWidget);
    expect(find.byKey(const Key('sheet-editor')), findsOneWidget);
    expect(s.campaignWrites, isEmpty);
  });

  testWidgets("a player opens others' sheets but changes only their own", (tester) async {
    final s = FakeGrimoire()
      ..me = {'id': 'p1', 'username': 'p1', 'role': 'player', 'campaign_access': true}
      ..campaigns.add(
        FakeGrimoire.campaign(
          'c1',
          owner: 'gm',
          players: [
            FakeGrimoire.player('p1', character: 'Vex'),
            {
              ...FakeGrimoire.player('p2', character: 'Ilse'),
              'has_sheet': true,
              'character_sheet_filename': 'Ilse.pdf',
              'has_token': true,
            },
          ],
        ),
      );
    s.memberSheets['m-p2'] = ('Ilse.pdf', 'application/pdf', [37]);
    s.tokens['m-p2'] = [0x89, 0x50, 0x4e, 0x47];
    final rec = await open(tester, s);

    expect(find.byKey(const Key('sheet-add-p1')), findsOneWidget);
    expect(find.byKey(const Key('token-add-m-p1')), findsOneWidget);
    expect(find.byKey(const Key('sheet-open-p2')), findsOneWidget);
    expect(find.byKey(const Key('sheet-fill-p2')), findsNothing);
    await tapKey(tester, 'sheet-menu-p2');
    expect(find.text('Save a copy…'), findsOneWidget);
    expect(find.text('Remove sheet'), findsNothing);
    await tester.tap(find.text('Save a copy…'));
    await tester.pumpAndSettle();
    expect(rec.saved.single.$1, 'Ilse.pdf');

    await tapKey(tester, 'token-m-p2');
    expect(find.text('Replace with a file…'), findsNothing);
    await tester.tap(find.text('Save a copy…'));
    await tester.pumpAndSettle();
    expect(rec.saved.last.$1, 'ilse-token.png');
  });

  testWidgets('tokens: added from a file, replaced and removed', (tester) async {
    final s = table();
    final rec = await open(
      tester,
      s,
      image: const Upload([0x89, 0x50, 0x4e, 0x47], filename: 'vex.png', contentType: 'image/png'),
    );

    await tapKey(tester, 'token-add-m-p1');
    expectWrite(s, 'POST /api/campaigns/c1/members/m-p1/token');
    expect(s.tokens['m-p1'], [0x89, 0x50, 0x4e, 0x47]);
    expect(find.byKey(const Key('token-m-p1')), findsOneWidget);

    // One made in the token editor warns that a file can't be reopened there.
    (s.campaigns.single['members'] as List).cast<Map<String, Object?>>()[1]['token_editable'] =
        true;
    // Reload the campaign so it knows the token came from the editor.
    await tester.tap(find.text('Campaigns').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campaign-c1')));
    await tester.pumpAndSettle();
    await menu(tester, 'token-m-p1', 'Replace with a file…');
    expect(find.textContaining('made in the token editor'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expectWrite(s, 'POST /api/campaigns/c1/members/m-p1/token');

    await menu(tester, 'token-m-p1', 'Remove token');
    await tapKey(tester, 'confirm');
    expectWrite(s, 'DELETE /api/campaigns/c1/members/m-p1/token');
    expect(find.byKey(const Key('token-add-m-p1')), findsOneWidget);

    // Too big for the server is turned away here.
    rec.image = Upload(
      Uint8List(5 * 1024 * 1024 + 1),
      filename: 'huge.png',
      contentType: 'image/png',
    );
    final writes = s.campaignWrites.length;
    await tapKey(tester, 'token-add-m-p1');
    expect(find.textContaining('too big for a token'), findsOneWidget);
    expect(s.campaignWrites.length, writes);
  });

  testWidgets("a personal campaign's owner keeps their own token", (tester) async {
    final s = table(group: false);
    await open(
      tester,
      s,
      image: const Upload([0x89, 0x50, 0x4e, 0x47], filename: 'me.png', contentType: 'image/png'),
    );
    expect(find.text('Your token: none yet'), findsOneWidget);
    await tapKey(tester, 'token-add-owner');
    expectWrite(s, 'POST /api/campaigns/c1/owner/token');
    expect(find.text('Your token'), findsOneWidget);
    expect(find.byKey(const Key('token-owner')), findsOneWidget);
  });

  testWidgets("a group campaign's GM has no token of their own here", (tester) async {
    await open(tester, table());
    expect(find.textContaining('Your token'), findsNothing);
    expect(find.byKey(const Key('token-add-owner')), findsNothing);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// Campaign c1 run by u1 (the signed-in user unless [me] says otherwise),
/// with players p1 and p2, and a few notes.
FakeGrimoire table({bool group = true, bool locked = false}) {
  final s = FakeGrimoire()
    ..campaigns.add(
      FakeGrimoire.campaign(
        'c1',
        name: 'Fridays',
        group: group,
        locked: locked,
        players: [if (group) FakeGrimoire.player('p1'), if (group) FakeGrimoire.player('p2')],
      ),
    );
  s.wiki
    ..add('c1', 'Places', id: 'places', sortOrder: 0)
    ..add(
      'c1',
      'Waterdeep',
      id: 'wd',
      parentId: 'places',
      body:
          '# Waterdeep\n\nCity of Splendors. See [[Goblin Camp]] and [[Bestiary:#Goblins|the goblins]].'
          '\n\n## Docks\n\nBusy.\n\n||The steward lies.||\n\nThe ||duke|| knows. [[map:m1]] [[Nowhere]]',
    )
    ..add('c1', 'Goblin Camp', id: 'camp', sortOrder: 1, visibility: 'gm')
    ..add('c1', 'Bestiary', id: 'best', sortOrder: 2, body: 'Intro\n\n# Goblins\n\nSmall.');
  s.resources['c1'] = [
    {
      'id': 'r1',
      'resource_type': 'map',
      'resource_id': 'm1',
      'name': 'Sword Coast',
      'visibility': 'public',
    },
  ];
  return s;
}

Future<MemoryNoteDraftStore> open(WidgetTester tester, FakeGrimoire s) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final drafts = MemoryNoteDraftStore();
  final store = MemorySourceStore([remoteSource('a', 'grimoire.example')], 'a');
  await tester.pumpWidget(
    testApp(store: store, servers: {'grimoire.example': s}, noteDrafts: drafts),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Campaigns'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('campaign-c1')));
  await tester.pumpAndSettle();
  await tapKey(tester, 'campaign-notes');
  return drafts;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

List<(String, Object?)> wikiWrites(FakeGrimoire s) => [
  for (final w in s.campaignWrites)
    if (w.$1.contains('/wiki')) w,
];

Map<String, Object?> lastBody(FakeGrimoire s) => (wikiWrites(s).last.$2! as Map).cast();

/// Types [text] into the note editor's body, replacing what is there.
Future<void> typeBody(WidgetTester tester, String text) async {
  await tester.enterText(
    find
        .descendant(of: find.byKey(const Key('note-editor')), matching: find.byType(TextField))
        .at(1),
    text,
  );
  await tester.pump();
}

/// Taps the middle of [text] inside whatever rich text holds it, where a
/// link span would be hit.
Future<void> tapText(WidgetTester tester, String text) async {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final plain = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final at = plain.indexOf(text);
    if (at == -1) continue;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: at, extentOffset: at + text.length),
    );
    final rect = boxes.first.toRect();
    await tester.tapAt(paragraph.localToGlobal(rect.center));
    await tester.pumpAndSettle();
    return;
  }
  fail('No text "$text" on screen');
}

Finder get bodyField => find
    .descendant(of: find.byKey(const Key('note-editor')), matching: find.byType(TextField))
    .at(1);

void main() {
  testWidgets('notes read as a tree, and links, headings, secrets and embeds work', (tester) async {
    final s = table();
    await open(tester, s);

    // Nested under Places; Goblin Camp is GM-only, so it carries its glyph.
    expect(find.byKey(const Key('wiki-row-places')), findsOneWidget);
    expect(find.byKey(const Key('wiki-row-wd')), findsOneWidget);
    expect(find.text('Select a page, or create a new one.'), findsOneWidget);
    await tapKey(tester, 'wiki-toggle-places');
    expect(find.byKey(const Key('wiki-row-wd')), findsNothing);
    await tapKey(tester, 'wiki-toggle-places');

    await tapKey(tester, 'wiki-row-wd');
    expect(find.byKey(const Key('note-page')), findsOneWidget);
    expect(find.text('City of Splendors. See ', findRichText: true), findsNothing);
    expect(find.textContaining('City of Splendors', findRichText: true), findsOneWidget);
    // The GM sees the secrets, tinted.
    expect(find.byKey(const Key('wiki-secret')), findsOneWidget);
    expect(find.textContaining('The steward lies.', findRichText: true), findsOneWidget);
    // The map embed is named from the campaign's resources.
    expect(find.byKey(const Key('embed-map-m1')), findsOneWidget);
    expect(find.text('Sword Coast'), findsOneWidget);

    // A link to a missing page says so.
    await tapText(tester, 'Nowhere');
    expect(find.textContaining("doesn't exist yet"), findsWidgets);

    // Following a link opens the note; Bestiary lists Waterdeep as linking to it.
    await tapText(tester, 'the goblins');
    expect(find.text('Small.'), findsOneWidget);
    expect(find.byKey(const Key('backlink-wd')), findsOneWidget);
    await tapKey(tester, 'backlink-wd');
    expect(find.textContaining('City of Splendors', findRichText: true), findsOneWidget);
  });

  testWidgets('a new note is saved for its author alone until Save shares it', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new');
    await tester.enterText(find.byKey(const Key('editor-title')), 'Session 1');
    await typeBody(tester, 'We met [[Vex]] at the [[Goblin Camp]].');
    await tester.tap(find.text('Public').first);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    // Autosaved, but only for its author, and without making linked pages.
    expect(wikiWrites(s).single.$1, 'POST /api/campaigns/c1/wiki');
    expect(lastBody(s)['visibility'], 'gm');
    expect(lastBody(s)['autosave'], true);
    expect(s.wiki.pages['c1']!.where((p) => p['title'] == 'Vex'), isEmpty);
    final id = s.wiki.pages['c1']!.last['id']! as String;

    await tapKey(tester, 'editor-save');
    expect(wikiWrites(s).last.$1, 'PATCH /api/campaigns/c1/wiki/$id');
    expect(lastBody(s)['visibility'], 'group');
    expect(lastBody(s)['autosave'], false);
    // The note is open; Vex was made for the link, Goblin Camp already was.
    expect(find.byKey(const Key('note-page')), findsOneWidget);
    final vex = s.wiki.pages['c1']!.firstWhere((p) => p['title'] == 'Vex');
    expect(vex['visibility'], 'group');
    expect(find.byKey(Key('wiki-row-${vex['id']}')), findsOneWidget);
    expect(s.wiki.pages['c1']!.where((p) => p['title'] == 'Goblin Camp'), hasLength(1));
  });

  testWidgets('a note only its author sees saves itself, and Cancel takes it all back', (
    tester,
  ) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new');
    await tester.enterText(find.byKey(const Key('editor-title')), 'Plans');
    await typeBody(tester, 'Ambush at dawn');
    // The title field still has focus: autosave waits for it to be left.
    await tester.tap(bodyField);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(wikiWrites(s).single.$1, 'POST /api/campaigns/c1/wiki');
    expect(lastBody(s)['autosave'], true);
    expect(lastBody(s)['visibility'], 'gm');
    expect(find.text('Saved'), findsOneWidget);
    final id = s.wiki.pages['c1']!.last['id']! as String;

    await typeBody(tester, 'Ambush at dusk');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(wikiWrites(s).last.$1, 'PATCH /api/campaigns/c1/wiki/$id');
    expect(lastBody(s)['base_body'], 'Ambush at dawn');
    expect(lastBody(s)['body'], 'Ambush at dusk');

    // Cancel undoes the autosaves: a new note goes again.
    await tapKey(tester, 'editor-cancel');
    expect(find.textContaining('Discard this edit?'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(wikiWrites(s).last.$1, 'DELETE /api/campaigns/c1/wiki/$id');
    expect(find.byKey(Key('wiki-row-$id')), findsNothing);
  });

  testWidgets('autosave stops when the text was changed somewhere else; Save still saves', (
    tester,
  ) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-row-camp');
    await tapKey(tester, 'page-edit');
    s.wiki.page('camp')!['body'] = 'Written on the phone';
    await typeBody(tester, 'Written here');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('changed somewhere else'), findsOneWidget);
    final autosaves = wikiWrites(s).length;
    await typeBody(tester, 'Written here, more');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(wikiWrites(s), hasLength(autosaves));

    // Cmd+S saves over it and keeps the editor open.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(lastBody(s)['autosave'], false);
    expect(s.wiki.page('camp')!['body'], 'Written here, more');
    expect(find.byKey(const Key('note-editor')), findsOneWidget);
  });

  testWidgets('leaving an unsaved shared edit keeps a draft that can be restored', (tester) async {
    final s = table();
    final drafts = await open(tester, s);
    await tapKey(tester, 'wiki-row-best');
    await tapKey(tester, 'page-edit');
    await typeBody(tester, 'Intro, rewritten');
    await tester.pump(const Duration(milliseconds: 500));

    await tapKey(tester, 'wiki-row-camp');
    expect(find.textContaining('Leave without saving?'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(drafts.drafts.keys.single, endsWith(':c1:best'));
    expect(wikiWrites(s), isEmpty);

    await tapKey(tester, 'wiki-row-best');
    expect(find.byKey(const Key('draft-notice')), findsOneWidget);
    await tapKey(tester, 'page-edit');
    expect(find.byKey(const Key('draft-prompt')), findsOneWidget);
    await tapKey(tester, 'draft-restore');
    expect(tester.widget<TextField>(bodyField).controller!.text, 'Intro, rewritten');
    await tapKey(tester, 'editor-save');
    expect(s.wiki.page('best')!['body'], 'Intro, rewritten');
    expect(drafts.drafts, isEmpty);
    expect(find.byKey(const Key('draft-notice')), findsNothing);
  });

  testWidgets('typing [[ suggests notes and their headings', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new');
    await tester.tap(bodyField);
    await typeBody(tester, 'Beware [[gob');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-suggestions')), findsOneWidget);
    expect(find.text('Goblin Camp'), findsWidgets);
    expect(find.text('Bestiary › Goblins'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final text = tester.widget<TextField>(bodyField).controller!.text;
    expect(text, 'Beware [[Bestiary:#Goblins]]');
    expect(find.byKey(const Key('link-suggestions')), findsNothing);
  });

  testWidgets('the toolbar wraps the selection, and the GM gets the secret button', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new');
    await typeBody(tester, 'loud words');
    final field = tester.widget<TextField>(bodyField);
    field.controller!.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    await tapKey(tester, 'tool-bold');
    expect(field.controller!.text, '**loud** words');
    field.controller!.selection = const TextSelection(baseOffset: 9, extentOffset: 14);
    await tapKey(tester, 'tool-secret');
    expect(field.controller!.text, '**loud** ||words||');
    field.controller!.selection = const TextSelection.collapsed(offset: 0);
    await tapKey(tester, 'tool-heading');
    expect(field.controller!.text, '## **loud** ||words||');
    // The preview draws the secret tinted.
    expect(
      find.descendant(
        of: find.byKey(const Key('editor-preview')),
        matching: find.textContaining('words', findRichText: true),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a title a link could not hold is refused before saving', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-new');
    await tester.enterText(find.byKey(const Key('editor-title')), 'Map [old]');
    await tester.pump();
    expect(find.textContaining("can't contain"), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('editor-save'))).onPressed, isNull);
  });

  testWidgets('the author changes who sees a note from its badge and the tree', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-row-best');
    await tapKey(tester, 'visibility-badge');
    await tapKey(tester, 'visibility-members');
    expect(lastBody(s)['visibility'], 'members');
    await tapKey(tester, 'visibility-badge');
    await tapKey(tester, 'visibility-shares');
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    // Edit ticks read and locks it.
    await tapKey(tester, 'share-write-p1');
    expect(tester.widget<Checkbox>(find.byKey(const Key('share-read-p1'))).value, isTrue);
    expect(tester.widget<Checkbox>(find.byKey(const Key('share-read-p1'))).onChanged, isNull);
    await tapKey(tester, 'share-read-p2');
    await tapKey(tester, 'share-save');
    expect(lastBody(s)['shared_user_ids'], unorderedEquals(['p1', 'p2']));
    expect(lastBody(s)['shared_write_user_ids'], ['p1']);

    // From the tree: back to public, which clears the share list.
    await tapKey(tester, 'wiki-vis-best');
    await tester.tap(find.text('Public').last);
    await tester.pumpAndSettle();
    expect(lastBody(s)['visibility'], 'group');
    expect(lastBody(s)['shared_user_ids'], isEmpty);
  });

  testWidgets('hiding puts a note away for this user; the filters bring notes back', (
    tester,
  ) async {
    final s = table();
    s.wiki.add(
      'c1',
      'Their lore',
      id: 'theirs',
      isMine: false,
      canDelete: false,
      canClassify: false,
    );
    await open(tester, s);
    await tapKey(tester, 'wiki-row-theirs');
    await tapKey(tester, 'page-hide');
    expect(wikiWrites(s).last.$1, 'POST /api/campaigns/c1/wiki/theirs/hide');
    expect(find.byKey(const Key('wiki-row-theirs')), findsNothing);
    expect(find.text('Select a page, or create a new one.'), findsOneWidget);

    await tapKey(tester, 'wiki-filter-hidden');
    expect(find.byKey(const Key('wiki-row-theirs')), findsOneWidget);
    await tapKey(tester, 'wiki-row-theirs');
    // Not theirs to delete or reclassify.
    expect(find.byKey(const Key('page-delete')), findsNothing);
    expect(find.byKey(const Key('visibility-badge')), findsNothing);
    await tapKey(tester, 'page-hide');
    expect(wikiWrites(s).last.$1, 'DELETE /api/campaigns/c1/wiki/theirs/hide');

    await tapKey(tester, 'wiki-filter-mine');
    expect(find.byKey(const Key('wiki-row-theirs')), findsNothing);
    expect(find.byKey(const Key('wiki-row-best')), findsOneWidget);
  });

  testWidgets('notes move among their neighbours with Alt+arrows and by dragging', (tester) async {
    final s = table();
    await open(tester, s);
    // Focus Bestiary's row, then move it up past Goblin Camp.
    await tester.tap(find.byKey(const Key('wiki-row-best')));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(wikiWrites(s).last.$1, 'PUT /api/campaigns/c1/wiki/reorder');
    expect((lastBody(s)['ordered_ids']! as List), ['places', 'wd', 'best', 'camp']);

    // Dragging Goblin Camp onto the middle of Places nests it there.
    final from = tester.getCenter(find.byKey(const Key('wiki-row-camp')));
    final to = tester.getCenter(find.byKey(const Key('wiki-row-places')));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(from + const Offset(0, -10));
    await tester.pump();
    await gesture.moveTo(to);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final patch = wikiWrites(s).where((w) => w.$1 == 'PATCH /api/campaigns/c1/wiki/camp').last;
    expect((patch.$2! as Map)['parent_id'], 'places');
    expect(s.wiki.page('camp')!['parent_id'], 'places');
  });

  testWidgets('deleting a selection deletes your notes and hides the rest', (tester) async {
    final s = table();
    s.wiki.add('c1', 'Their lore', id: 'theirs', isMine: false, canDelete: false);
    await open(tester, s);
    await tapKey(tester, 'wiki-row-best');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.byKey(const Key('wiki-row-theirs')));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('2 notes selected'), findsOneWidget);
    await tapKey(tester, 'wiki-bulk');
    expect(find.text('Delete 1 note you created.'), findsOneWidget);
    expect(find.text('Hide 1 note you cannot delete.'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(wikiWrites(s).map((w) => w.$1), [
      'DELETE /api/campaigns/c1/wiki/best',
      'POST /api/campaigns/c1/wiki/theirs/hide',
    ]);
    expect(find.text('2 notes selected'), findsNothing);
    expect(find.byKey(const Key('wiki-row-best')), findsNothing);
  });

  testWidgets('history compares and restores; deleted notes come back from the trash', (
    tester,
  ) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-row-best');
    await tapKey(tester, 'page-edit');
    await typeBody(tester, 'Intro\n\n# Goblins\n\nTiny.');
    await tapKey(tester, 'editor-save');

    await tapKey(tester, 'page-history');
    expect(find.byKey(const Key('history-diff')), findsOneWidget);
    expect(find.text('− Small.'), findsOneWidget);
    expect(find.text('+ Tiny.'), findsOneWidget);
    await tapKey(tester, 'history-restore');
    await tapKey(tester, 'confirm');
    expect(wikiWrites(s).last.$1, startsWith('POST /api/campaigns/c1/wiki/best/history/'));
    expect(find.text('Small.'), findsOneWidget);

    await tapKey(tester, 'page-delete');
    expect(find.textContaining('to the trash'), findsOneWidget);
    await tapKey(tester, 'confirm');
    expect(find.byKey(const Key('wiki-row-best')), findsNothing);
    await tapKey(tester, 'wiki-trash');
    expect(find.byKey(const Key('trash-best')), findsOneWidget);
    await tapKey(tester, 'trash-restore-best');
    expect(find.text('The trash is empty.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wiki-row-best')), findsOneWidget);
  });

  testWidgets('a page icon is picked from the catalogue', (tester) async {
    final s = table();
    await open(tester, s);
    await tapKey(tester, 'wiki-icon-best');
    await tester.enterText(find.byKey(const Key('icon-search')), 'disguise');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('icon-mask')), findsOneWidget);
    await tapKey(tester, 'color-red');
    await tapKey(tester, 'icon-mask');
    expect(lastBody(s)['icon'], 'mask');
    expect(lastBody(s)['icon_color'], 'red');
  });

  testWidgets('a player gets no GM tools; a personal campaign has no levels or hiding', (
    tester,
  ) async {
    final s = table();
    s.me = {'id': 'p1', 'username': 'p1', 'role': 'player', 'campaign_access': true};
    s.wiki.page('wd')!
      ..['can_delete'] = false
      ..['can_classify'] = false
      ..['is_mine'] = false;
    await open(tester, s);
    await tapKey(tester, 'wiki-row-wd');
    expect(find.byKey(const Key('page-edit')), findsOneWidget);
    expect(find.byKey(const Key('page-delete')), findsNothing);
    expect(find.byKey(const Key('visibility-badge')), findsNothing);
    await tapKey(tester, 'page-edit');
    expect(find.byKey(const Key('tool-secret')), findsNothing);
    expect(find.byKey(const Key('editor-visibility')), findsNothing);
  });

  testWidgets('a personal campaign has no visibility, filters or hiding', (tester) async {
    final s = table(group: false);
    await open(tester, s);
    expect(find.byKey(const Key('wiki-filter-mine')), findsNothing);
    await tapKey(tester, 'wiki-row-best');
    expect(find.byKey(const Key('visibility-badge')), findsNothing);
    expect(find.byKey(const Key('page-hide')), findsNothing);
    await tapKey(tester, 'page-edit');
    expect(find.byKey(const Key('editor-visibility')), findsNothing);
    expect(find.byKey(const Key('tool-secret')), findsNothing);
  });

  testWidgets('a read-only campaign reads but writes nothing', (tester) async {
    final s = table(locked: true);
    await open(tester, s);
    expect(find.byKey(const Key('wiki-new')), findsNothing);
    await tapKey(tester, 'wiki-row-best');
    expect(find.byKey(const Key('page-edit')), findsNothing);
    expect(find.byKey(const Key('page-delete')), findsNothing);
    expect(find.text('Small.'), findsOneWidget);
  });
}

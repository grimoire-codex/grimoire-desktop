import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/widgets/markdown_view.dart';

Future<void> render(WidgetTester tester, String source) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: MarkdownView(source))),
  ),
);

/// The span holding [text], searched through every rich text on screen.
TextSpan? spanWith(WidgetTester tester, String text) {
  TextSpan? found;
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) found = span;
      return found == null;
    });
  }
  return found;
}

/// The link recognizer that wraps [text], if any. Walked by hand: a link's
/// span holds only children, which `visitChildren` would skip.
GestureRecognizer? linkOf(WidgetTester tester, String text) {
  GestureRecognizer? walk(InlineSpan span) {
    if (span is! TextSpan) return null;
    if (span.recognizer != null && span.toPlainText() == text) return span.recognizer;
    for (final child in span.children ?? const <InlineSpan>[]) {
      final found = walk(child);
      if (found != null) return found;
    }
    return null;
  }

  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    final found = walk(rich.text);
    if (found != null) return found;
  }
  return null;
}

void main() {
  testWidgets('blocks: headings, emphasis, lists, quotes, code and tables', (tester) async {
    await render(tester, '''
# Tomb of Dust

A **grim** and *quiet* ~~easy~~ crawl with `code`.

- one
- two
  1. nested

> Beware the salt.

```
roll d20
```

| Name | HP |
| ---- | -- |
| Ilse | 3  |

- [x] packed
- [ ] lit
''');
    expect(find.text('Tomb of Dust', findRichText: true), findsOneWidget);
    expect(spanWith(tester, 'grim')!.style!.fontWeight, FontWeight.w700);
    expect(spanWith(tester, 'quiet')!.style!.fontStyle, FontStyle.italic);
    expect(spanWith(tester, 'easy')!.style!.decoration, TextDecoration.lineThrough);
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('nested', findRichText: true), findsOneWidget);
    expect(find.text('Beware the salt.', findRichText: true), findsOneWidget);
    expect(find.text('roll d20'), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Ilse', findRichText: true), findsOneWidget);
    expect(find.text('☑'), findsOneWidget);
    expect(find.text('☐'), findsOneWidget);
  });

  testWidgets('only http(s) links can be followed; raw HTML stays text', (tester) async {
    await render(tester, '[safe](https://example.com) and [bad](javascript:alert(1)) <b>bold?</b>');
    expect(linkOf(tester, 'safe'), isA<TapGestureRecognizer>());
    expect(linkOf(tester, 'bad'), isNull);
    expect(find.textContaining('<b>', findRichText: true), findsOneWidget);
  });

  test('plain text keeps one line per paragraph and list item', () {
    expect(
      markdownToPlainText(
        'A **grim** crawl.\n\n- Fridays\n- Bring a torch\n  - and oil\n\n## Notes',
      ),
      'A grim crawl.\nFridays\nBring a torch\nand oil\nNotes',
    );
  });

  testWidgets('secret marks tint what they enclose, formatting included, and stay out of code', (
    tester,
  ) async {
    const m = '\uE002';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownView('The ${m}duke **knows**$m all. `a${m}b$m`', secretMark: m),
        ),
      ),
    );
    expect(spanWith(tester, 'duke ')!.style!.backgroundColor, secretTint);
    expect(spanWith(tester, 'knows')!.style!.backgroundColor, secretTint);
    expect(spanWith(tester, ' all. ')!.style!.backgroundColor, isNull);
    expect(spanWith(tester, 'The ')!.style!.backgroundColor, isNull);
    // In code the marks are its pipes again.
    expect(spanWith(tester, 'a||b||'), isNotNull);
    expect(find.textContaining(m, findRichText: true), findsNothing);
  });
}

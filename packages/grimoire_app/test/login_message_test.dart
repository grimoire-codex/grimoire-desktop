import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/widgets/login_message.dart';

String clean(String html) => messageHtml(parseMessage(html));

void main() {
  test('only the tags the server keeps survive', () {
    expect(
      clean('<p>Hi <b>there</b><script>alert(1)</script><div>y</div></p><style>p{}</style>'),
      '<p>Hi <b>there</b>y</p>',
    );
    expect(clean('<a href="javascript:alert(1)">x</a>'), '<a>x</a>');
    expect(
      clean('<a href="https://x.example" target="_blank" rel="noopener" title="Go">x</a>'),
      '<a href="https://x.example" title="Go">x</a>',
    );
    expect(
      clean("<a href='/help'>help</a><a href=mailto:a@b.c>mail</a>"),
      '<a href="/help">help</a><a href="mailto:a@b.c">mail</a>',
    );
    expect(clean('Tom &amp; Jerry &lt;3 &#39;x&#x27; &nbsp;'), 'Tom &amp; Jerry &lt;3 \'x\'  ');
    expect(clean('<!-- note -->a<br/>b<svg><a href="/">no</a></svg>c'), 'a<br>bc');
    // An unclosed tag ends with the message; a stray closing one is ignored.
    expect(clean('<p><b>bold</p></i>after'), '<p><b>bold</b></p>after');
    expect(messageHasText('<p> </p><br>'), isFalse);
    expect(messageHasText('<p><b>x</b></p>'), isTrue);
  });

  test('a message is edited as Markdown and saved as the same HTML', () {
    const html =
        '<p>Welcome to <b>our</b> <i>table</i>.</p>'
        '<ul><li>One</li><li>Two <a href="https://x.example/a b">link</a></li></ul>'
        '<p>Line<br>two <u>under</u> <s>old</s></p>'
        '<ol><li>first</li><li>second</li></ol>';
    final markdown = messageToMarkdown(html);
    expect(
      markdown,
      'Welcome to **our** *table*.\n\n'
      '- One\n- Two [link](https://x.example/a%20b)\n\n'
      'Line\ntwo <u>under</u> ~~old~~\n\n'
      '1. first\n2. second',
    );
    final saved = markdownToMessage(markdown);
    expect(
      saved,
      '<p>Welcome to <strong>our</strong> <em>table</em>.</p>'
      '<ul><li>One</li><li>Two <a href="https://x.example/a%20b">link</a></li></ul>'
      '<p>Line<br>two <u>under</u> <del>old</del></p>'
      '<ol><li>first</li><li>second</li></ol>',
    );
    // Stable from then on.
    expect(messageToMarkdown(saved), markdown);
    expect(markdownToMessage(''), '');
    expect(messageToMarkdown(''), '');
  });

  test('text that looks like Markdown stays text', () {
    const html =
        '<p>2 * 3 = 6 [not a link] _x_ ~~y~~ &lt;b&gt; a\\b</p><p>1. not a list</p>'
        '<p># not a heading</p><p>- not a bullet</p>';
    final markdown = messageToMarkdown(html);
    expect(markdownToMessage(markdown), html);
  });

  test('loose text, bare links and stray tags read sensibly', () {
    expect(messageToMarkdown('Just text<br>and more'), 'Just text\nand more');
    expect(
      markdownToMessage('See https://grimoire.example for help.'),
      '<p>See <a href="https://grimoire.example">https://grimoire.example</a> for help.</p>',
    );
    // A heading is not kept: its words are.
    expect(markdownToMessage('# Title'), 'Title');
    expect(messageToMarkdown('<ul><li>a<ul><li>b</li></ul></li></ul>'), '- a\n  - b');
  });

  testWidgets('the message is drawn as text with working links', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginMessageView(
            html:
                '<p>Ask <b>Sam</b> at <a href="/support">support</a>.</p>'
                '<ul><li>Rule one</li></ul><ol><li>Step</li></ol>loose',
            base: Uri.parse('https://grimoire.example/'),
            onOpen: (u) async {
              opened.add(u);
              return true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Ask Sam at support.', findRichText: true), findsOneWidget);
    expect(find.text('Rule one', findRichText: true), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('loose', findRichText: true), findsOneWidget);
    await tester.tapOnText(find.textRange.ofSubstring('support'));
    expect(opened, [Uri.parse('https://grimoire.example/support')]);
    expect(find.textContaining('<b>'), findsNothing);
  });
}

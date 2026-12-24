import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/settings/message_editor.dart';

TextEditingValue at(String text, int start, [int? end]) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: start, extentOffset: end ?? start),
);

void main() {
  test('formatting wraps the selection, and a second time unwraps it', () {
    final bold = wrapSelection(at('make this bold', 5, 9), '**');
    expect(bold.text, 'make **this** bold');
    expect(bold.selection.textInside(bold.text), 'this');
    final plain = wrapSelection(bold, '**');
    expect(plain.text, 'make this bold');
    expect(plain.selection.textInside(plain.text), 'this');
    // Nothing selected: the markers go in with the cursor between them.
    final empty = wrapSelection(at('ab', 1), '<u>', '</u>');
    expect(empty.text, 'a<u></u>b');
    expect(empty.selection, const TextSelection.collapsed(offset: 4));
    // No selection at all: at the end.
    expect(wrapSelection(const TextEditingValue(text: 'x'), '~~').text, 'x~~~~');
  });

  test('lists go on every line the selection touches, and come off again', () {
    const text = 'Intro\nfirst\nsecond\n\nafter';
    final bullets = toggleList(at(text, 8, 14), numbered: false);
    expect(bullets.text, 'Intro\n- first\n- second\n\nafter');
    final numbered = toggleList(bullets, numbered: true);
    expect(numbered.text, 'Intro\n1. first\n2. second\n\nafter');
    final off = toggleList(numbered, numbered: true);
    expect(off.text, text);
    // A blank line in the selection stays blank.
    expect(toggleList(at('a\n\nb', 0, 4), numbered: true).text, '1. a\n\n2. b');
  });

  test('a link replaces the selection', () {
    final v = insertLink(at('see here now', 4, 8), 'the [rules]', 'https://x.example/a b');
    expect(v.text, r'see [the [rules\]](https://x.example/a%20b) now');
    expect(v.selection.isCollapsed, isTrue);
  });
}

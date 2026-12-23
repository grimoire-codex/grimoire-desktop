import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../widgets/login_message.dart';

// Editing the sign-in page's message as Markdown, with buttons for each kind
// of formatting it can hold and a preview of the page's own drawing of it.

/// [v] with its selection wrapped in [before] and [after] (the same as
/// [before] when not given), or unwrapped when it already is. With nothing
/// selected, the markers go in at the cursor with it between them.
TextEditingValue wrapSelection(TextEditingValue v, String before, [String? after]) {
  final close = after ?? before;
  final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
  final text = v.text;
  final start = sel.start;
  final end = sel.end;
  final wrapped =
      start >= before.length &&
      end + close.length <= text.length &&
      text.substring(start - before.length, start) == before &&
      text.substring(end, end + close.length) == close;
  if (wrapped) {
    return TextEditingValue(
      text:
          text.substring(0, start - before.length) +
          text.substring(start, end) +
          text.substring(end + close.length),
      selection: TextSelection(
        baseOffset: start - before.length,
        extentOffset: end - before.length,
      ),
    );
  }
  return TextEditingValue(
    text:
        text.substring(0, start) +
        before +
        text.substring(start, end) +
        close +
        text.substring(end),
    selection: TextSelection(baseOffset: start + before.length, extentOffset: end + before.length),
  );
}

final _listMarker = RegExp(r'^(\s*)(?:[-*+]|\d+[.)])\s+');

/// [v] with the lines the selection touches made a bulleted or [numbered]
/// list, or made plain again when every one already is that kind.
TextEditingValue toggleList(TextEditingValue v, {required bool numbered}) {
  final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
  final text = v.text;
  final from = text.lastIndexOf('\n', sel.start == 0 ? 0 : sel.start - 1) + 1;
  var to = text.indexOf('\n', sel.end);
  if (to < 0) to = text.length;
  final lines = text.substring(from, to).split('\n');
  final kind = numbered ? RegExp(r'^\s*\d+[.)]\s+') : RegExp(r'^\s*[-*+]\s+');
  final already = lines.every((l) => kind.hasMatch(l));
  var n = 0;
  final changed = [
    for (final l in lines)
      if (already)
        l.replaceFirst(_listMarker, '')
      else if (l.trim().isEmpty)
        l
      else
        '${numbered ? '${++n}.' : '-'} ${l.replaceFirst(_listMarker, '')}',
  ].join('\n');
  return TextEditingValue(
    text: text.substring(0, from) + changed + text.substring(to),
    selection: TextSelection(baseOffset: from, extentOffset: from + changed.length),
  );
}

/// [v] with its selection replaced by a link to [address] reading [label].
TextEditingValue insertLink(TextEditingValue v, String label, String address) {
  final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
  final link = '[${label.replaceAll(']', r'\]')}](${address.trim().replaceAll(' ', '%20')})';
  return TextEditingValue(
    text: v.text.substring(0, sel.start) + link + v.text.substring(sel.end),
    selection: TextSelection.collapsed(offset: sel.start + link.length),
  );
}

final _linkTarget = RegExp(r'^(https?://\S+|mailto:\S+|/\S*|#\S*)$', caseSensitive: false);

/// Asks for a link's words and address; pops `(label:, address:)`.
class LinkDialog extends StatefulWidget {
  const LinkDialog({super.key, this.label = ''});

  final String label;

  @override
  State<LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<LinkDialog> {
  late final _label = TextEditingController(text: widget.label);
  final _address = TextEditingController(text: 'https://');
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _address.dispose();
    super.dispose();
  }

  void _done() {
    final address = _address.text.trim();
    if (!_linkTarget.hasMatch(address.replaceAll(' ', '%20')) || address == 'https://') {
      setState(
        () => _error =
            'Use a web address (https://…), a mail address (mailto:…) or a path on this '
            'server (/…).',
      );
      return;
    }
    final label = _label.text.trim();
    Navigator.pop(context, (label: label.isEmpty ? address : label, address: address));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add a link'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('link-label'),
            controller: _label,
            autofocus: widget.label.isEmpty,
            decoration: const InputDecoration(labelText: 'Words to show'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('link-address'),
            controller: _address,
            autofocus: widget.label.isNotEmpty,
            decoration: InputDecoration(labelText: 'Address', errorText: _error, errorMaxLines: 3),
            onSubmitted: (_) => _done(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(key: const Key('link-add'), onPressed: _done, child: const Text('Add link')),
    ],
  );
}

/// The message's Markdown with a formatting bar, and how it will look.
class MessageEditor extends StatefulWidget {
  const MessageEditor({
    super.key,
    required this.controller,
    this.readOnly = false,
    this.base,
    this.onChanged,
  });

  final TextEditingController controller;
  final bool readOnly;

  /// The server, for links to an address on it.
  final Uri? base;
  final VoidCallback? onChanged;

  @override
  State<MessageEditor> createState() => _MessageEditorState();
}

class _MessageEditorState extends State<MessageEditor> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _apply(TextEditingValue Function(TextEditingValue v) change) {
    widget.controller.value = change(widget.controller.value);
    widget.onChanged?.call();
    _focus.requestFocus();
    setState(() {});
  }

  Future<void> _link() async {
    final v = widget.controller.value;
    final selected = v.selection.isValid && !v.selection.isCollapsed
        ? v.selection.textInside(v.text)
        : '';
    final link = await showDialog<({String label, String address})>(
      context: context,
      builder: (_) => LinkDialog(label: selected),
    );
    if (link == null || !mounted) return;
    widget.controller.value = v;
    _apply((v) => insertLink(v, link.label, link.address));
  }

  Widget _tool(String key, IconData icon, String tip, VoidCallback onTap) => IconButton(
    key: Key('format-$key'),
    tooltip: tip,
    visualDensity: VisualDensity.compact,
    iconSize: 19,
    onPressed: widget.readOnly ? null : onTap,
    icon: Icon(icon),
  );

  @override
  Widget build(BuildContext context) {
    final html = markdownToMessage(widget.controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: GrimoireColors.input,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: GrimoireColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Wrap(
                  children: [
                    _tool(
                      'bold',
                      Icons.format_bold,
                      'Bold (⌘B)',
                      () => _apply((v) => wrapSelection(v, '**')),
                    ),
                    _tool(
                      'italic',
                      Icons.format_italic,
                      'Italic (⌘I)',
                      () => _apply((v) => wrapSelection(v, '*')),
                    ),
                    _tool(
                      'strike',
                      Icons.format_strikethrough,
                      'Strikethrough',
                      () => _apply((v) => wrapSelection(v, '~~')),
                    ),
                    _tool(
                      'underline',
                      Icons.format_underlined,
                      'Underline (⌘U)',
                      () => _apply((v) => wrapSelection(v, '<u>', '</u>')),
                    ),
                    _tool('link', Icons.link, 'Link (⌘K)', _link),
                    _tool(
                      'bullets',
                      Icons.format_list_bulleted,
                      'Bulleted list',
                      () => _apply((v) => toggleList(v, numbered: false)),
                    ),
                    _tool(
                      'numbers',
                      Icons.format_list_numbered,
                      'Numbered list',
                      () => _apply((v) => toggleList(v, numbered: true)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              CallbackShortcuts(
                bindings: widget.readOnly
                    ? const {}
                    : {
                        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
                            _apply((v) => wrapSelection(v, '**')),
                        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
                            _apply((v) => wrapSelection(v, '*')),
                        const SingleActivator(LogicalKeyboardKey.keyU, meta: true): () =>
                            _apply((v) => wrapSelection(v, '<u>', '</u>')),
                        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _link,
                      },
                child: TextField(
                  key: const Key('message-text'),
                  controller: widget.controller,
                  focusNode: _focus,
                  readOnly: widget.readOnly,
                  minLines: 5,
                  maxLines: 14,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(fontFamily: 'Menlo', fontSize: 13, height: 1.45),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.all(12),
                    hintText: 'Welcome! Ask **Sam** for an account, or see [the rules](https://…).',
                  ),
                  onChanged: (_) {
                    widget.onChanged?.call();
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '**bold**, *italic*, ~~struck~~, [a link](https://…), and lists starting with - or 1. '
          'Leave a blank line between paragraphs.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 14),
        const Text(
          'How it looks on the sign-in page',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        Container(
          key: const Key('message-preview'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: GrimoireColors.bgDeep,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: GrimoireColors.border),
          ),
          child: messageHasText(html)
              ? LoginMessageView(
                  html: html,
                  base: widget.base,
                  style: const TextStyle(fontSize: 14, color: GrimoireColors.textDim, height: 1.45),
                )
              : const Text(
                  'Nothing to show yet.',
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
        ),
      ],
    );
  }
}

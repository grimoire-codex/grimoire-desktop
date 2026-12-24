import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import 'media_providers.dart';

/// Tags as small read-only labels; [empty] when there are none.
class TagChips extends StatelessWidget {
  const TagChips(this.tags, {super.key, this.empty = 'None'});

  final List<String> tags;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) {
      return Text(empty, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted));
    }
    return Wrap(spacing: 4, runSpacing: 4, children: [for (final t in tags) TagLabel(t)]);
  }
}

class TagLabel extends StatelessWidget {
  const TagLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(text, style: const TextStyle(fontSize: 11, color: GrimoireColors.textDim)),
  );
}

/// The tags after typing [typed] into the editor: each comma-separated name
/// not already there (case ignored), added at the end.
List<String> addTypedTags(List<String> tags, String typed) {
  final out = [...tags];
  for (final raw in typed.split(',')) {
    final tag = raw.trim();
    if (tag.isEmpty || out.any((t) => t.toLowerCase() == tag.toLowerCase())) continue;
    out.add(tag);
  }
  return out;
}

/// Edits a list of tags: remove one with its ×, add one by typing (the
/// library's tags are suggested), then Save. [onSave] throws to refuse.
class TagEditor extends ConsumerStatefulWidget {
  const TagEditor({
    super.key,
    required this.name,
    required this.tags,
    required this.onSave,
    required this.onCancel,
  });

  /// Names the keys: `<name>-input`, `<name>-save`, `<name>-cancel`.
  final String name;
  final List<String> tags;
  final Future<void> Function(List<String> tags) onSave;
  final VoidCallback onCancel;

  @override
  ConsumerState<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends ConsumerState<TagEditor> {
  late var _tags = [...widget.tags];
  final _input = TextEditingController();
  final _focus = FocusNode();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String typed) {
    setState(() => _tags = addTypedTags(_tags, typed));
    _input.clear();
    _focus.requestFocus();
  }

  Future<void> _save() async {
    // Whatever is still typed counts.
    final tags = addTypedTags(_tags, _input.text);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(tags);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = ref.watch(allTagsProvider).value ?? const <TagListItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_tags.isNotEmpty)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final t in _tags)
                InputChip(
                  key: Key('${widget.name}-tag-$t'),
                  label: Text(t, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () => setState(() => _tags = [..._tags]..remove(t)),
                  deleteButtonTooltipMessage: 'Remove $t',
                ),
            ],
          ),
        const SizedBox(height: 6),
        RawAutocomplete<String>(
          textEditingController: _input,
          focusNode: _focus,
          optionsBuilder: (value) {
            final q = value.text.trim().toLowerCase();
            if (q.isEmpty) return const [];
            final have = {for (final t in _tags) t.toLowerCase()};
            return [
              for (final t in known)
                if (t.display.toLowerCase().contains(q) && !have.contains(t.display.toLowerCase()))
                  t.display,
            ].take(8);
          },
          onSelected: _add,
          fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
            key: Key('${widget.name}-input'),
            controller: controller,
            focusNode: focus,
            decoration: const InputDecoration(hintText: 'Add a tag, then Enter', isDense: true),
            onSubmitted: (v) {
              // A highlighted suggestion wins; otherwise the text as typed.
              onSubmit();
              if (controller.text.trim().isNotEmpty) _add(controller.text);
            },
          ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              color: GrimoireColors.card,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260, maxHeight: 240),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final o in options)
                      ListTile(
                        key: Key('${widget.name}-suggest-$o'),
                        dense: true,
                        title: Text(o),
                        onTap: () => onSelected(o),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _error!,
              key: Key('${widget.name}-error'),
              style: const TextStyle(fontSize: 12, color: GrimoireColors.danger),
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            FilledButton(
              key: Key('${widget.name}-save'),
              onPressed: _saving ? null : _save,
              child: const Text('Save'),
            ),
            const SizedBox(width: 6),
            TextButton(
              key: Key('${widget.name}-cancel'),
              onPressed: _saving ? null : widget.onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );
  }
}

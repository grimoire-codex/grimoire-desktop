import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

/// Asks the player to make a choice a pick offered: "choose 2 skills".
///
/// Driven entirely by an `on_pick` `choose` rule, so it knows nothing about
/// what it is choosing. An option the character already has shows as had and
/// can't be picked again. Choosing later is always allowed: the sheet stays
/// editable, so a choice made by hand is as good as one made here.
class ChoiceDialog extends StatefulWidget {
  const ChoiceDialog({
    super.key,
    required this.choice,
    required this.have,
    required this.optionLabels,
    required this.sourceLabel,
    required this.onConfirm,
    required this.onSkip,
  });

  final PickChoice choice;

  /// What the character already has in the target field.
  final List<Object?> have;

  /// The target field's own labels for its option values.
  final Map<String, String> optionLabels;

  /// The pick that asked: "Class".
  final String sourceLabel;
  final ValueChanged<List<String>> onConfirm;
  final VoidCallback onSkip;

  @override
  State<ChoiceDialog> createState() => _ChoiceDialogState();
}

class _ChoiceDialogState extends State<ChoiceDialog> {
  final _picked = <String>[];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final choice = widget.choice;
    final owned = {for (final v in widget.have) jsString(v)};
    final remaining = choice.count - _picked.length;
    final title = choice.label.isNotEmpty
        ? choice.label
        : 'Choose ${choice.count} ${choice.count == 1 ? 'option' : 'options'}';

    return Dialog(
      key: const Key('choice-dialog'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: text.titleMedium),
              const SizedBox(height: 4),
              Text(
                'From your ${widget.sourceLabel}',
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
              const SizedBox(height: 12),
              Text(
                remaining == 0 ? 'All chosen' : '$remaining more to choose',
                style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final option in choice.options)
                      _option(text, option, owned.contains(option), remaining),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: widget.onSkip, child: const Text('Choose later')),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _picked.isEmpty ? null : () => widget.onConfirm([..._picked]),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(TextTheme text, String option, bool already, int remaining) {
    final selected = _picked.contains(option);
    final full = !selected && remaining == 0;
    final label = widget.optionLabels[option] ?? option;
    return CheckboxListTile(
      key: Key('choice-$option'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: selected || already,
      onChanged: already || full
          ? null
          : (_) => setState(() => selected ? _picked.remove(option) : _picked.add(option)),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: label),
            if (already)
              TextSpan(
                text: '  already have',
                style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

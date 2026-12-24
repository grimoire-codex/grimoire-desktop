import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../catalog/entry_detail.dart';

/// The control for one step of a prompt, by its type. Every option, count
/// and limit comes from the sheet's data.
class PromptStepControl extends StatelessWidget {
  const PromptStepControl({
    super.key,
    required this.state,
    required this.document,
    required this.data,
    required this.onAnswer,
  });

  final PromptStepState state;
  final Json? document;
  final Json data;

  /// The step's new answer; null clears it.
  final ValueChanged<Object?> onAnswer;

  @override
  Widget build(BuildContext context) => switch (state.step['type']) {
    'choose' => _ChooseStep(this),
    'distribute' => _DistributeStep(this),
    'entry' || 'entries' => _EntryStep(this),
    'number' => _NumberStep(this),
    'select' => _SelectStep(this),
    _ => const SizedBox.shrink(),
  };
}

Widget _status(BuildContext context, String text) => Text(
  text,
  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: GrimoireColors.textDim),
);

String _left(int n) => n == 0 ? 'All chosen' : '$n more to choose';

Widget _option({
  Key? key,
  required bool selected,
  required bool enabled,
  required bool radio,
  required Widget title,
  required VoidCallback onTap,
  Widget? trailing,
}) => ListTile(
  key: key,
  dense: true,
  contentPadding: EdgeInsets.zero,
  enabled: enabled,
  onTap: enabled ? onTap : null,
  leading: Icon(
    radio
        ? (selected ? Icons.radio_button_checked : Icons.radio_button_unchecked)
        : (selected ? Icons.check_box : Icons.check_box_outline_blank),
    size: 20,
    color: selected ? GrimoireColors.accent : GrimoireColors.textMuted,
  ),
  title: title,
  trailing: trailing,
);

/// `count` values, leaving out those the target already has.
class _ChooseStep extends StatelessWidget {
  const _ChooseStep(this.p);

  final PromptStepControl p;

  @override
  Widget build(BuildContext context) {
    final step = p.state.step;
    final ctx = p.state.context;
    final answer = p.state.answer;
    final picked = answer is List ? answer.map(jsString).toList() : <String>[];
    final owned = ownedValues(step, p.data);
    final wanted = chooseTarget(step, ctx, p.document, p.data);
    final remaining = math.max(0, wanted - picked.length);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _status(context, _left(remaining)),
        for (final option in stepOptions(step, ctx, p.document))
          () {
            final already = owned.contains(option.value);
            final selected = picked.contains(option.value);
            return _option(
              key: Key('prompt-${step['key']}-${option.value}'),
              selected: selected || already,
              enabled: !already && (selected || remaining > 0),
              radio: false,
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: option.label),
                    if (already)
                      TextSpan(
                        text: '  already have',
                        style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
              onTap: () => p.onAnswer(
                selected
                    ? picked.where((v) => v != option.value).toList()
                    : [...picked, option.value],
              ),
            );
          }(),
      ],
    );
  }
}

/// Points spread over the options in one of the patterns allowed: +2 to one
/// ability or +1 to two.
class _DistributeStep extends StatelessWidget {
  const _DistributeStep(this.p);

  final PromptStepControl p;

  @override
  Widget build(BuildContext context) {
    final step = p.state.step;
    final answer = p.state.answer;
    final spread = <String, num>{
      if (answer is Map)
        for (final e in answer.entries) '${e.key}': toNumber(e.value),
    };
    final patterns = stepPatterns(step);
    final most = patterns.expand((x) => x).fold<num>(0, (a, b) => a > b ? a : b);
    final total = patterns.fold<num>(0, (a, pattern) {
      final sum = pattern.fold<num>(0, (x, y) => x + y);
      return sum > a ? sum : a;
    });
    final used = spread.values.fold<num>(0, (a, b) => a + b);
    final shown = [
      for (final pattern in (step['patterns'] as List?) ?? const [])
        '$pattern'.split(',').map((amount) => '+${amount.trim()}').join('/'),
    ];
    void change(String option, int delta) {
      final next = Map.of(spread);
      next[option] = (next[option] ?? 0) + delta;
      if (next[option]! <= 0) next.remove(option);
      p.onAnswer(next.isEmpty ? null : next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _status(context, '${shown.join(' · ')} · ${total - used} left'),
        for (final option in stepOptions(step, p.state.context, p.document))
          Row(
            children: [
              Expanded(child: Text(option.label)),
              IconButton(
                key: Key('prompt-${step['key']}-${option.value}-less'),
                tooltip: 'Less ${option.label}',
                iconSize: 16,
                onPressed: (spread[option.value] ?? 0) <= 0 ? null : () => change(option.value, -1),
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 32,
                child: Text(
                  (spread[option.value] ?? 0) > 0 ? '+${toText(spread[option.value])}' : '0',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                key: Key('prompt-${step['key']}-${option.value}-more'),
                tooltip: 'More ${option.label}',
                iconSize: 16,
                onPressed: (spread[option.value] ?? 0) >= most || used >= total
                    ? null
                    : () => change(option.value, 1),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
      ],
    );
  }
}

/// One option, which may decide the steps after it.
class _SelectStep extends StatelessWidget {
  const _SelectStep(this.p);

  final PromptStepControl p;

  @override
  Widget build(BuildContext context) {
    final step = p.state.step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final option in stepOptions(step, p.state.context, p.document))
          _option(
            key: Key('prompt-${step['key']}-${option.value}'),
            selected: p.state.answer == option.value,
            enabled: true,
            radio: true,
            title: Text(option.label),
            onTap: () => p.onAnswer(option.value),
          ),
      ],
    );
  }
}

/// A number, from its default; «Use average» puts the average in. What is
/// typed stays as typed until the box loses focus, so the "1" of "12" isn't
/// clamped to a `min` of 10 at once; the answer is always the clamped number.
class _NumberStep extends StatefulWidget {
  const _NumberStep(this.p);

  final PromptStepControl p;

  @override
  State<_NumberStep> createState() => _NumberStepState();
}

class _NumberStepState extends State<_NumberStep> {
  late final _controller = TextEditingController(text: _shown);
  final _focus = FocusNode();

  String get _shown {
    final a = widget.p.state.answer;
    return a is num && a.isFinite ? toText(a) : '';
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _controller.text != _shown) _controller.text = _shown;
    });
  }

  @override
  void didUpdateWidget(_NumberStep old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != _shown) _controller.text = _shown;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.p.state.step;
    final average = numberAverage(step, widget.p.state.context);
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: TextField(
            key: Key('prompt-${step['key']}'),
            controller: _controller,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(isDense: true),
            onChanged: (raw) {
              if (raw.trim().isEmpty) return widget.p.onAnswer(null);
              final n = num.tryParse(raw.trim());
              widget.p.onAnswer(n != null && n.isFinite ? clampNumber(step, n) : null);
            },
          ),
        ),
        if (average != null) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: () {
              _controller.text = toText(average);
              widget.p.onAnswer(average);
            },
            child: Text('Use average (${toText(average)})'),
          ),
        ],
      ],
    );
  }
}

/// Catalog entries: one for an `entry` step, `count` of them for `entries`,
/// from those the step's `filters` and `filter` let through, searched by
/// name. Each opens to show what it is: a subclass is chosen by what it
/// does, not by its name.
class _EntryStep extends StatefulWidget {
  const _EntryStep(this.p);

  final PromptStepControl p;

  @override
  State<_EntryStep> createState() => _EntryStepState();
}

class _EntryStepState extends State<_EntryStep> {
  var _search = '';
  String? _open;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final step = p.state.step;
    final text = Theme.of(context).textTheme;
    final options = p.state.options;
    if (p.state.failed != null) {
      return Text(p.state.failed!, style: TextStyle(color: GrimoireColors.danger));
    }
    if (options == null) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (options.isEmpty) {
      return Text(
        'Nothing in the catalog fits.',
        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
      );
    }
    final multiple = step['type'] == 'entries';
    final types = (p.document?['content_types'] as Json?) ?? const {};
    final typeDef = types[step['content_type']] is Json
        ? types[step['content_type']]! as Json
        : const <String, Object?>{};
    final describable = ((typeDef['fields'] as Json?) ?? const {}).isNotEmpty;
    final answer = p.state.answer;
    final picked = multiple
        ? [
            if (answer is List)
              for (final a in answer)
                if (isEntry(a)) a as Json,
          ]
        : [if (isEntry(answer)) answer! as Json];
    final pickedKeys = {for (final e in picked) entryKey(e)};
    final wanted = multiple ? entriesTarget(step, p.state.context, options.length) : 1;
    final remaining = math.max(0, wanted - picked.length);
    final extra = math.max(0, picked.length - wanted);
    final terms = _search.trim().toLowerCase();
    final shown = terms.isEmpty
        ? options
        : options.where((e) => jsString(e['name']).toLowerCase().contains(terms)).toList();

    void toggle(Json entry) {
      if (!multiple) return p.onAnswer(entry);
      final key = entryKey(entry);
      if (pickedKeys.contains(key)) {
        final left = picked.where((e) => entryKey(e) != key).toList();
        p.onAnswer(left.isEmpty ? null : left);
      } else if (remaining > 0) {
        p.onAnswer([...picked, entry]);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (multiple)
          _status(
            context,
            extra > 0 ? 'Untick $extra - fewer are asked for now' : _left(remaining),
          ),
        if (options.length > 8)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: TextField(
              key: Key('prompt-${step['key']}-search'),
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: 'Search',
              ),
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final entry in shown)
                () {
                  final key = entryKey(entry);
                  final selected = pickedKeys.contains(key);
                  final name = jsString(entry['name'] ?? entry['_ref']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _option(
                        key: Key('prompt-${step['key']}-${entry['_ref']}'),
                        selected: selected,
                        enabled: !multiple || selected || remaining > 0,
                        radio: !multiple,
                        title: Text(name),
                        onTap: () => toggle(entry),
                        trailing: describable
                            ? IconButton(
                                tooltip: _open == key ? 'Hide details' : 'Show details',
                                iconSize: 18,
                                onPressed: () => setState(() => _open = _open == key ? null : key),
                                icon: Icon(_open == key ? Icons.expand_less : Icons.expand_more),
                              )
                            : null,
                      ),
                      if (_open == key)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: EntryDetail(values: entry, typeDefinition: typeDef),
                        ),
                    ],
                  );
                }(),
            ],
          ),
        ),
      ],
    );
  }
}

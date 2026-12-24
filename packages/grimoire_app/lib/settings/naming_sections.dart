import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'naming_dialog.dart';
import 'server_settings.dart';
import 'settings_common.dart';

final namingRulesProvider = FutureProvider.autoDispose<FolderRulesResponse>(
  (ref) => ref.watch(activeClientProvider)!.namingRules(),
);

Widget _badge(String text, Color color, {String? tip}) => maybeTooltip(
  tip,
  Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  ),
);

/// Every books folder with a naming pattern. Everything that changes a book
/// happens in the dialog, which previews before it applies.
class FolderNamingSection extends ConsumerStatefulWidget {
  const FolderNamingSection({super.key});

  @override
  ConsumerState<FolderNamingSection> createState() => _FolderNamingSectionState();
}

class _FolderNamingSectionState extends ConsumerState<FolderNamingSection> {
  String? _error;

  Future<void> _open(FolderRulesResponse data, [FolderRuleOut? rule]) async {
    await showDialog<FolderRuleOut>(
      context: context,
      barrierDismissible: false,
      builder: (_) => NamingDialog(rule: rule, fields: data.fields),
    );
    // A pattern may have been saved, or books renamed: read the list again.
    ref.invalidate(namingRulesProvider);
  }

  Future<void> _remove(FolderRuleOut rule) async {
    if (!await confirmAction(
      context,
      title: 'Remove naming pattern',
      message:
          'Remove the naming pattern from ${rule.path}? Titles and filenames already set stay '
          'as they are.',
      action: 'Remove pattern',
    )) {
      return;
    }
    setState(() => _error = null);
    try {
      await ref.read(activeClientProvider)!.removeNamingRule(rule.path);
      ref.invalidate(namingRulesProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = refusal(e));
    }
  }

  Widget _row(FolderRulesResponse data, FolderRuleOut r) => Container(
    key: Key('naming-rule-${r.path}'),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.path, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                r.pattern,
                style: const TextStyle(
                  fontFamily: 'Menlo',
                  fontSize: 12,
                  color: GrimoireColors.textDim,
                ),
              ),
              if (!r.renderable || !r.exists || r.error != null) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (!r.renderable)
                      _badge(
                        'Reads only',
                        GrimoireColors.textMuted,
                        tip:
                            'This pattern has {*}, so it can read titles from filenames but '
                            'can\'t rename files.',
                      ),
                    if (!r.exists) _badge('Folder not found', GrimoireColors.warning),
                    if (r.error != null) _badge('Pattern error: ${r.error}', GrimoireColors.danger),
                  ],
                ),
              ],
            ],
          ),
        ),
        IconButton(
          key: Key('naming-edit-${r.path}'),
          tooltip: 'Edit the pattern',
          onPressed: () => _open(data, r),
          icon: const Icon(Icons.edit_outlined, size: 19),
        ),
        IconButton(
          key: Key('naming-remove-${r.path}'),
          tooltip: 'Remove the pattern',
          onPressed: () => _remove(r),
          icon: const Icon(Icons.delete_outline, size: 19),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-folder-naming'),
    title: 'Folder naming patterns',
    description:
        'Tell Grimoire how the books in a folder are named, so it can read titles from '
        'filenames - and rename files to match.',
    child: AsyncBody(
      value: ref.watch(namingRulesProvider),
      onRetry: () => ref.invalidate(namingRulesProvider),
      data: (data) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            key: const Key('naming-add'),
            onPressed: () => _open(data),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add folder pattern'),
          ),
          const SizedBox(height: 12),
          if (data.rules.isEmpty)
            const Text(
              'No folder has a naming pattern yet.',
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          for (final r in data.rules) _row(data, r),
          SettingsError(_error),
        ],
      ),
    ),
  );
}

/// The library's own filename markers (GL_ for gridless, -pf for printer
/// friendly), used to pre-fill duplicate review. Edited as one list and saved
/// whole, as the order is the meaning: the first rule that tells two copies
/// apart wins.
class VariantRulesSection extends ConsumerStatefulWidget {
  const VariantRulesSection({super.key});

  @override
  ConsumerState<VariantRulesSection> createState() => _VariantRulesSectionState();
}

class _VariantRulesSectionState extends ConsumerState<VariantRulesSection> {
  /// The list being edited, with a stable id per row so a row's boxes move
  /// with it when it is moved.
  List<({int id, VariantRule rule})>? _rules;
  final _texts = <int, ({TextEditingController value, TextEditingController label})>{};
  int _next = 0;
  bool _dirty = false;
  bool _busy = false;
  Object? _loadError;
  ({bool ok, String text})? _message;

  static const _dirtyId = 'variant-rules';

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  @override
  void dispose() {
    for (final t in _texts.values) {
      t.value.dispose();
      t.label.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _show(await _client.variantRules());
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _show(List<VariantRule> rules) {
    if (!mounted) return;
    for (final t in _texts.values) {
      t.value.dispose();
      t.label.dispose();
    }
    _texts.clear();
    setState(() {
      _loadError = null;
      _rules = [for (final r in rules) _row(r)];
    });
  }

  ({int id, VariantRule rule}) _row(VariantRule rule) {
    final id = _next++;
    _texts[id] = (
      value: TextEditingController(text: rule.value),
      label: TextEditingController(text: rule.label),
    );
    return (id: id, rule: rule);
  }

  void _update(List<({int id, VariantRule rule})> rules) {
    setState(() {
      _rules = rules;
      _dirty = true;
      _message = null;
    });
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, true);
  }

  void _change(int i, VariantRule Function(VariantRule r) f) => _update([
    for (var j = 0; j < _rules!.length; j++)
      j == i ? (id: _rules![j].id, rule: f(_rules![j].rule)) : _rules![j],
  ]);

  void _move(int i, int by) {
    final list = [..._rules!];
    final j = i + by;
    if (j < 0 || j >= list.length) return;
    final r = list.removeAt(i);
    list.insert(j, r);
    _update(list);
  }

  /// The rules as they read now, the boxes included.
  List<VariantRule> get _current => [
    for (final r in _rules!)
      VariantRule(
        match: r.rule.match,
        value: _texts[r.id]!.value.text.trim(),
        label: _texts[r.id]!.label.text.trim(),
        kind: r.rule.kind,
        collection: r.rule.collection,
      ),
  ];

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final saved = await _client.saveVariantRules(_current);
      _show(saved);
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _message = (ok: true, text: 'Rules saved.');
      });
      ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, false);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _message = (ok: false, text: 'Not saved - ${refusal(e)}'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _menu<T>(
    String key,
    String label,
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) => SizedBox(
    width: 170,
    child: DropdownButtonFormField<T>(
      key: Key(key),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(isDense: true, labelText: label),
      items: [
        for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: (v) => onChanged(v as T),
    ),
  );

  Widget _ruleRow(int i) {
    final r = _rules![i];
    final rule = r.rule;
    final n = i + 1;
    final kinds = variantKindsFor(rule.collection);
    void typed(String _) {
      if (!_dirty) _update(_rules!);
    }

    return Container(
      key: Key('variant-rule-$i'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text('$n', style: const TextStyle(color: GrimoireColors.textMuted)),
          ),
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _menu(
                  'variant-match-$i',
                  'Match',
                  rule.match,
                  variantMatches,
                  (v) => _change(
                    i,
                    (r) => VariantRule(
                      match: v,
                      value: r.value,
                      label: r.label,
                      kind: r.kind,
                      collection: r.collection,
                    ),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    key: Key('variant-value-$i'),
                    controller: _texts[r.id]!.value,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Text to match',
                      hintText: 'GL_',
                    ),
                    onChanged: typed,
                  ),
                ),
                _menu<String?>('variant-collection-$i', 'Collection', rule.collection, {
                  null: 'All collections',
                  ...variantCollections,
                }, (v) => _change(i, (r) => withCollection(r, v))),
                _menu<String?>(
                  'variant-kind-$i',
                  'Kind',
                  kinds.contains(rule.kind) ? rule.kind : null,
                  {null: 'No kind', for (final k in kinds) k: variantKindNames[k] ?? k},
                  (v) => _change(
                    i,
                    (r) => VariantRule(
                      match: r.match,
                      value: r.value,
                      label: r.label,
                      kind: v,
                      collection: r.collection,
                    ),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    key: Key('variant-label-$i'),
                    controller: _texts[r.id]!.label,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Label',
                      hintText: 'Night',
                    ),
                    onChanged: typed,
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: Key('variant-up-$i'),
                tooltip: 'Move rule $n up',
                visualDensity: VisualDensity.compact,
                onPressed: i == 0 ? null : () => _move(i, -1),
                icon: const Icon(Icons.arrow_upward, size: 17),
              ),
              IconButton(
                key: Key('variant-down-$i'),
                tooltip: 'Move rule $n down',
                visualDensity: VisualDensity.compact,
                onPressed: i == _rules!.length - 1 ? null : () => _move(i, 1),
                icon: const Icon(Icons.arrow_downward, size: 17),
              ),
            ],
          ),
          IconButton(
            key: Key('variant-remove-$i'),
            tooltip: 'Remove rule $n',
            onPressed: () => _update([..._rules!]..removeAt(i)),
            icon: const Icon(Icons.delete_outline, size: 19),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    key: const Key('section-variant-rules'),
    title: 'Variant filename rules',
    description:
        'Your library\'s own filename markers - GL_ for gridless, -pf for printer friendly - '
        'used to pre-fill duplicate review.',
    child: _loadError != null
        ? ErrorMessage(error: _loadError!, onRetry: _load)
        : _rules == null
        ? const Center(child: CircularProgressIndicator())
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _rules!.isEmpty
                    ? 'No rules yet. The built-in markers (grid, nogrid, printer friendly, v2…) '
                          'still apply.'
                    : 'Rules are checked top to bottom, before the built-in markers. A rule only '
                          'counts when one copy\'s filename matches and the other\'s doesn\'t.',
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _rules!.length; i++) _ruleRow(i),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('variant-add'),
                    onPressed: () => _update([
                      ..._rules!,
                      _row(const VariantRule(match: 'token', value: '', label: '')),
                    ]),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add rule'),
                  ),
                  FilledButton(
                    key: const Key('variant-save'),
                    onPressed: _dirty && !_busy ? _save : null,
                    child: Text(_busy ? 'Saving…' : 'Save rules'),
                  ),
                ],
              ),
              if (_message case final m?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    m.text,
                    key: const Key('variant-message'),
                    style: TextStyle(color: m.ok ? GrimoireColors.success : GrimoireColors.danger),
                  ),
                ),
            ],
          ),
  );
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import 'folder_picker.dart';
import 'server_settings.dart';
import 'settings_common.dart';

/// Creates or edits one books folder's naming pattern, previewing what it
/// reads from, and would name, the books it covers before anything changes.
///
/// The preview follows whatever is in the box, saved or not. The two actions
/// use the saved pattern, as the server does, so they wait while the box
/// holds an unsaved edit. Pops the saved rule, if one was saved. Mirrors the
/// web's FolderNamingDialog.
class NamingDialog extends ConsumerStatefulWidget {
  const NamingDialog({super.key, this.rule, required this.fields});

  /// The rule being edited; its folder is then fixed.
  final FolderRuleOut? rule;

  /// The placeholders a pattern may use.
  final List<String> fields;

  /// How long the pattern sits still before the preview follows it.
  static const previewDelay = Duration(milliseconds: 400);

  @override
  ConsumerState<NamingDialog> createState() => _NamingDialogState();
}

class _NamingDialogState extends ConsumerState<NamingDialog> {
  late final _pattern = TextEditingController(text: widget.rule?.pattern ?? '');
  final _patternFocus = FocusNode();
  late final _path = TextEditingController(text: widget.rule?.path ?? '');
  late String? _savedPattern = widget.rule?.pattern;
  FolderRuleOut? _saved;
  PreviewResponse? _preview;
  String? _previewError;
  bool _loading = false;
  final _selected = <String>{};
  bool _busy = false;
  ({bool ok, String text})? _message;
  Timer? _timer;
  int _request = 0;
  String _previewed = '';

  GrimoireClient get _client => ref.read(activeClientProvider)!;
  String get _folder => typedPath(_path.text);
  String get _trimmed => _pattern.text.trim();

  @override
  void initState() {
    super.initState();
    _pattern.addListener(_changed);
    _path.addListener(_changed);
    _changed();
    _ready = true;
  }

  /// False while starting, when state is set without asking for a build.
  bool _ready = false;
  void _set(VoidCallback change) => _ready ? setState(change) : change();

  @override
  void dispose() {
    _timer?.cancel();
    _pattern.dispose();
    _patternFocus.dispose();
    _path.dispose();
    super.dispose();
  }

  /// Previews the box's pattern once it has sat still a moment.
  void _changed() {
    final key = '$_folder\n$_trimmed';
    if (key == _previewed) return;
    _previewed = key;
    _timer?.cancel();
    if (!namingFolder(_folder) || _trimmed.isEmpty) {
      _request++;
      _set(() {
        _preview = null;
        _previewError = null;
        _loading = false;
      });
      return;
    }
    _set(() => _loading = true);
    _timer = Timer(NamingDialog.previewDelay, _refresh);
  }

  Future<void> _refresh() async {
    // Numbered, so a slow answer about an older pattern can't replace a newer.
    final mine = ++_request;
    final folder = _folder;
    final pattern = _trimmed;
    setState(() => _loading = true);
    try {
      final p = await _client.namingPreview(folder, pattern: pattern);
      if (!mounted || mine != _request) return;
      setState(() {
        _preview = p;
        _previewError = null;
        _selected
          ..clear()
          ..addAll([
            for (final r in p.rows)
              if (isActionable(r)) r.id,
          ]);
      });
    } on GrimoireException catch (e) {
      if (!mounted || mine != _request) return;
      setState(() {
        _preview = null;
        _previewError = refusal(e);
      });
    } finally {
      if (mounted && mine == _request) setState(() => _loading = false);
    }
  }

  void _insert(String field) {
    final token = '{$field}';
    final v = _pattern.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    _pattern.value = TextEditingValue(
      text: v.text.replaceRange(sel.start, sel.end, token),
      selection: TextSelection.collapsed(offset: sel.start + token.length),
    );
    _patternFocus.requestFocus();
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final done = await action();
      if (mounted) setState(() => _message = (ok: true, text: done));
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _message = (ok: false, text: refusal(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
    final rule = await _client.saveNamingRule(_folder, _trimmed);
    _saved = rule;
    _savedPattern = rule.pattern;
    if (_pattern.text != rule.pattern) _pattern.text = rule.pattern;
    return 'Pattern saved. New books in this folder take their titles from it.';
  });

  String _skipped(int n) => n == 0 ? '' : ' $n skipped.';

  Future<void> _applyTitles(List<String> ids) => _run(() async {
    final r = await _client.applyNamingTitles(_folder, ids);
    unawaited(_refresh());
    final n = r.updated.length;
    return '${n == 1 ? 'Updated 1 title.' : 'Updated $n titles.'}${_skipped(r.skipped.length)}';
  });

  Future<void> _rename(List<String> ids) async {
    if (!await confirmAction(
      context,
      title: 'Rename files',
      message: ids.length == 1
          ? 'Rename 1 file on disk? It keeps its tags, progress and sidecars.'
          : 'Rename ${ids.length} files on disk? Each keeps its tags, progress and sidecars.',
      action: 'Rename',
      danger: false,
    )) {
      return;
    }
    await _run(() async {
      final r = await _client.renameToPattern(_folder, ids);
      unawaited(_refresh());
      final n = r.renamed.length;
      return '${n == 1 ? 'Renamed 1 file.' : 'Renamed $n files.'}${_skipped(r.skipped.length)}';
    });
  }

  Widget _badge(String text, Color color) => Container(
    margin: const EdgeInsets.only(top: 3),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  );

  Widget _titleCell(PreviewRow r) => switch (r.titleStatus) {
    'no_match' => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r.title ?? '', style: const TextStyle(color: GrimoireColors.textDim)),
        _badge('Doesn\'t fit the pattern', GrimoireColors.textMuted),
      ],
    ),
    'same' => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(r.title ?? ''), _badge('Unchanged', GrimoireColors.textMuted)],
    ),
    _ => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'was',
          child: Text(
            r.title ?? '',
            style: const TextStyle(
              color: GrimoireColors.textMuted,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        ),
        Semantics(
          label: 'becomes',
          child: Text(
            '${r.read?['title'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  };

  Widget _nameCell(PreviewRow r) {
    final problem = renameProblem(r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.proposed != null)
          Text(
            r.proposed!,
            style: TextStyle(
              color: r.renameStatus == 'ok' ? GrimoireColors.text : GrimoireColors.textDim,
            ),
          ),
        if (problem != null)
          _badge(problem, switch (r.renameStatus) {
            'same' => GrimoireColors.textMuted,
            'missing' => GrimoireColors.warning,
            _ => GrimoireColors.danger,
          }),
        if (r.proposed != null && r.renameStatus != 'same' && r.longPath)
          Text(
            'The path would be ${r.pathLength} characters - longer than Windows and many sync '
            'tools allow.',
            style: const TextStyle(fontSize: 12, color: GrimoireColors.accent),
          ),
        if (r.proposed != null && r.renameStatus == 'ok' && !r.readsBack)
          const Text(
            'This name won\'t read back to the same title.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
      ],
    );
  }

  Widget _table(PreviewResponse p) {
    if (p.rows.isEmpty) {
      return const Text(
        'No books in this folder yet.',
        style: TextStyle(color: GrimoireColors.textMuted),
      );
    }
    final actionable = [
      for (final r in p.rows)
        if (isActionable(r)) r.id,
    ];
    final allOn = actionable.isNotEmpty && actionable.every(_selected.contains);
    TableRow row(List<Widget> cells, {LocalKey? key, bool head = false}) => TableRow(
      key: key,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: GrimoireColors.border)),
      ),
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: head
                ? DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    child: c,
                  )
                : c,
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            p.total == 1 ? '1 book this pattern covers.' : '${p.total} books this pattern covers.',
            if (p.truncated) 'Showing the first ${p.rows.length} of ${p.total}.',
          ].join(' '),
          key: const Key('naming-summary'),
          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 6),
        Table(
          columnWidths: const {
            0: FixedColumnWidth(40),
            1: FlexColumnWidth(3),
            2: FlexColumnWidth(3),
            3: FlexColumnWidth(4),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            row(head: true, [
              Checkbox(
                key: const Key('naming-select-all'),
                value: allOn,
                onChanged: actionable.isEmpty
                    ? null
                    : (on) => setState(() {
                        if (on ?? false) {
                          _selected.addAll(actionable);
                        } else {
                          _selected.clear();
                        }
                      }),
              ),
              const Text('File'),
              const Text('Title'),
              const Text('New filename'),
            ]),
            for (final r in p.rows)
              row(key: ValueKey('naming-row-${r.id}'), [
                Checkbox(
                  key: Key('naming-select-${r.id}'),
                  value: _selected.contains(r.id),
                  onChanged: isActionable(r)
                      ? (on) => setState(() {
                          if (on ?? false) {
                            _selected.add(r.id);
                          } else {
                            _selected.remove(r.id);
                          }
                        })
                      : null,
                ),
                Text(r.filename, style: const TextStyle(fontSize: 13)),
                _titleCell(r),
                _nameCell(r),
              ]),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final rows = p?.rows ?? const <PreviewRow>[];
    final titleIds = [
      for (final r in rows)
        if (_selected.contains(r.id) && canChangeTitle(r)) r.id,
    ];
    final renameIds = [
      for (final r in rows)
        if (_selected.contains(r.id) && canRename(r)) r.id,
    ];
    final isSaved = _savedPattern != null && _savedPattern == _trimmed && namingFolder(_folder);
    final canWrite = p?.writable ?? true;
    final folderOk = namingFolder(_folder);
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      key: const Key('naming-dialog'),
      title: Text(
        widget.rule == null ? 'New folder pattern' : 'Naming pattern for ${widget.rule!.path}',
      ),
      content: SizedBox(
        width: (size.width - 120).clamp(480.0, 980.0),
        height: (size.height - 220).clamp(360.0, 760.0),
        child: ListView(
          children: [
            if (widget.rule == null) ...[
              const Text('Folder', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              FolderTree(
                selected: _folder,
                onSelect: (p) => _path.text = p,
                pickable: namingFolder,
                blockedLabel: 'Naming patterns apply to folders under books/',
                height: 200,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('naming-folder'),
                controller: _path,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Folder',
                  hintText: 'books/<System>',
                  errorText: _folder.isEmpty || folderOk
                      ? null
                      : 'Naming patterns apply to folders under books/.',
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'The pattern covers every book in this folder and its subfolders, unless a '
                'subfolder has its own.',
                style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
              const SizedBox(height: 16),
            ],
            const Text('Pattern', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              key: const Key('naming-pattern'),
              controller: _pattern,
              focusNode: _patternFocus,
              autofocus: widget.rule != null,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '{system} - [{publisher}] - {*} - {title}< (v{version}, {year})>',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in widget.fields)
                  ActionChip(
                    key: Key('naming-field-$f'),
                    tooltip: 'Insert {$f}',
                    label: Text('{$f}', style: const TextStyle(fontFamily: 'Menlo', fontSize: 12)),
                    onPressed: () => _insert(f),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Plain text plus fields. {*} matches anything and is ignored. Put a part in < > to '
              'make it optional. {title:80} writes at most 80 characters of the title when '
              'renaming. New books in the folder take their title from the filename when it fits.',
              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted, height: 1.4),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('naming-save'),
                  onPressed: _busy || !folderOk || _trimmed.isEmpty || isSaved ? null : _save,
                  child: const Text('Save pattern'),
                ),
                OutlinedButton(
                  key: const Key('naming-apply-titles'),
                  onPressed: _busy || !isSaved || titleIds.isEmpty
                      ? null
                      : () => _applyTitles(titleIds),
                  child: Text('Update titles (${titleIds.length})'),
                ),
                OutlinedButton(
                  key: const Key('naming-rename'),
                  onPressed: _busy || !isSaved || !canWrite || renameIds.isEmpty
                      ? null
                      : () => _rename(renameIds),
                  child: Text('Rename files (${renameIds.length})'),
                ),
                if (_loading || _busy)
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (!isSaved && _trimmed.isNotEmpty && folderOk)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Save the pattern to apply it to the books below.',
                  key: Key('naming-unsaved'),
                  style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ),
            if (p != null && !p.writable)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'The library is read-only, so files can\'t be renamed.',
                  style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ),
            if (p != null && p.writable && !p.renderable)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'This pattern has {*}, so it can read titles from filenames but can\'t rename '
                  'files.',
                  style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ),
            if (_message case final m?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  m.text,
                  key: const Key('naming-message'),
                  style: TextStyle(color: m.ok ? GrimoireColors.success : GrimoireColors.danger),
                ),
              ),
            const SizedBox(height: 16),
            if (_previewError != null)
              Text(
                _previewError!,
                key: const Key('naming-preview-error'),
                style: const TextStyle(color: GrimoireColors.danger),
              )
            else if (p != null)
              _table(p),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('naming-close'),
          onPressed: _busy ? null : () => Navigator.pop(context, _saved),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

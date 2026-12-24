import 'dart:convert';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../widgets/async_body.dart';
import 'importer_list.dart';

/// A file chosen to import: its name, its text, and how big it is.
typedef ImportFile = ({String name, String text, int size});

/// Asks for a file to import; null when the user cancels.
typedef PickImportFile = Future<ImportFile?> Function();

/// The file picker the app uses: a file's text, read only when it is small
/// enough for the server to take.
Future<ImportFile?> pickImportFile() async {
  final file = await file_selector.openFile();
  if (file == null) return null;
  final size = await file.length();
  if (size > maxImportBytes) return (name: file.name, text: '', size: size);
  return (
    name: file.name,
    text: utf8.decode(await file.readAsBytes(), allowMalformed: true),
    size: size,
  );
}

/// Asks for a character file to import. Tests override it.
final importFilePickerProvider = Provider<PickImportFile>((ref) => pickImportFile);

/// What an import made: the new character, and - for another tool's file -
/// who read it and the names it could not match to installed content.
typedef ImportResult = ({String id, String importerName, List<String> unmatched});

/// Importing a character: a Grimoire export, or another tool's file or link.
///
/// Other tools are read by character-importer add-ons, so Grimoire itself
/// knows no tool's format. The file or link is recognised automatically; "Read
/// it as" is only needed when two importers both claim it, which the server
/// says in so many words.
///
/// An importer may declare inputs - a key for a private character, say. They
/// show once that importer is chosen, and when the server answers that one is
/// needed, the dialog chooses that importer, marks the field, and offers to try
/// the same file or link again. What is typed is sent with the import and kept
/// nowhere. Pops with an [ImportResult].
class ImportCharacterDialog extends StatefulWidget {
  const ImportCharacterDialog({super.key, required this.client, this.pickFile = pickImportFile});

  final GrimoireClient client;
  final PickImportFile pickFile;

  @override
  State<ImportCharacterDialog> createState() => _ImportCharacterDialogState();
}

typedef _Request = ({String text, String filename, String url});

class _ImportCharacterDialogState extends State<ImportCharacterDialog> {
  ImporterListResponse? _listing;
  String _choice = importAuto;
  final _url = TextEditingController();
  final _answers = <String, TextEditingController>{};
  List<String> _asked = const [];
  _Request? _last;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _url.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    ImporterListResponse listing;
    try {
      listing = await widget.client.characterImporters();
    } on GrimoireException {
      // Without the list, Grimoire's own files still import.
      listing = const ImporterListResponse();
    }
    if (mounted) setState(() => _listing = listing);
  }

  List<ImporterSummary> get _importers => _listing?.importers ?? const [];

  ImporterSummary? get _chosen => _importers.where((i) => i.id == _choice).firstOrNull;

  TextEditingController _answer(String key) => _answers.putIfAbsent(key, TextEditingController.new);

  Future<void> _run(Future<Object> Function() request) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final made = await request();
      if (!mounted) return;
      Navigator.pop<ImportResult>(context, switch (made) {
        final ImportedCharacter c => (
          id: c.id,
          importerName: c.importerName,
          unmatched: c.unmatched ?? const <String>[],
        ),
        final CharacterDetail c => (id: c.id, importerName: '', unmatched: const <String>[]),
        _ => throw StateError('unexpected import result'),
      });
    } on GrimoireException catch (e) {
      if (!mounted) return;
      final needed = neededInputs(e);
      setState(() {
        if (needed != null) {
          // The importer wants something typed - choose it, so its fields show.
          if (needed.importerId.isNotEmpty) _choice = needed.importerId;
          _asked = needed.keys;
        }
        _error = describeError(e);
        _busy = false;
      });
    }
  }

  Future<void> _external(_Request request) {
    _last = request;
    final importer = _choice;
    final inputs = importInputs(importer, _importers, {
      for (final e in _answers.entries) e.key: e.value.text,
    });
    return _run(
      () => widget.client.importExternalCharacter(
        text: request.text,
        filename: request.filename,
        url: request.url,
        importerId: importer.isEmpty || importer == importGrimoire ? null : importer,
        inputs: inputs,
      ),
    );
  }

  Future<void> _importFile() async {
    if (_busy) return;
    final file = await widget.pickFile();
    if (file == null || !mounted) return;
    if (file.size > maxImportBytes) {
      setState(() => _error = 'That file is too large to import (10 MB at most).');
      return;
    }
    Object? payload;
    var parsed = true;
    try {
      payload = jsonDecode(file.text);
    } on FormatException {
      parsed = false;
    }
    if (readsAsGrimoire(_choice, _listing?.importers, payload)) {
      if (!parsed || payload is! Map<String, Object?>) {
        setState(() => _error = 'That is not a Grimoire character file.');
        return;
      }
      await _run(() => widget.client.importCharacter(payload! as Map<String, Object?>));
      return;
    }
    await _external((text: file.text, filename: file.name, url: ''));
  }

  Future<void> _importLink() async {
    final url = _url.text.trim();
    if (url.isEmpty || _busy) return;
    await _external((text: '', filename: '', url: url));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final help = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final chosen = _chosen;
    final links = acceptsLinks(_choice, _importers);
    final inputs = chosen?.inputs ?? const <ImporterInputSummary>[];
    final canLink = links && _url.text.trim().isNotEmpty && !_busy;
    final hint = (chosen ?? _importers.where((i) => i.acceptsUrl).firstOrNull)?.urlHint ?? '';
    return AlertDialog(
      key: const Key('import-dialog'),
      title: const Text('Import a character'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bring in a character exported from Grimoire, or one built in another tool '
                'through an importer.',
                style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('import-error'),
                  style: text.bodyMedium?.copyWith(color: GrimoireColors.danger),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: GrimoireColors.border),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _busy
                    ? Column(
                        children: [
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(height: 8),
                          Text('Importing…', style: help),
                        ],
                      )
                    : Column(
                        children: [
                          Icon(Icons.upload_file, size: 26, color: GrimoireColors.textMuted),
                          const SizedBox(height: 8),
                          FilledButton(
                            key: const Key('import-choose-file'),
                            onPressed: _importFile,
                            child: const Text('Choose a file'),
                          ),
                        ],
                      ),
              ),
              if (links) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('import-url'),
                        controller: _url,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          labelText: 'Or paste a link',
                          hintText: hint.isEmpty ? 'https://…' : hint,
                        ),
                        onSubmitted: (_) => _importLink(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: const Key('import-link'),
                      onPressed: canLink ? _importLink : null,
                      icon: const Icon(Icons.link, size: 16),
                      label: const Text('Import link'),
                    ),
                  ],
                ),
              ],
              if (inputs.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'For ${chosen!.name}',
                  style: text.labelLarge?.copyWith(color: GrimoireColors.textDim),
                ),
                for (final input in inputs) ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: Key('import-input-${input.key}'),
                    controller: _answer(input.key),
                    obscureText: input.secret,
                    enabled: !_busy,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: '${input.label}${input.requiredValue ? ' *' : ''}',
                      helperText: [
                        input.help,
                        if (input.when == 'link') 'Used when importing a link.',
                        if (input.when == 'file') 'Used when importing a file.',
                      ].where((s) => s.isNotEmpty).join(' '),
                      helperMaxLines: 3,
                      errorText: _asked.contains(input.key) ? 'Needed for this import' : null,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text('Sent with this import only - Grimoire does not keep it.', style: help),
                if (_asked.isNotEmpty && _last != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const Key('import-retry'),
                      onPressed: _busy ? null : () => _external(_last!),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Try again'),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              KeyedSubtree(
                key: const Key('import-as'),
                child: DropdownButtonFormField<String>(
                  // Rebuilt when the server chooses an importer for the user.
                  key: ValueKey('import-as-$_choice'),
                  initialValue: _choice,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Read it as',
                    helperText:
                        'Leave this on automatic unless two importers both recognise your file.',
                    helperMaxLines: 2,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: importAuto,
                      child: Text('Recognise automatically'),
                    ),
                    const DropdownMenuItem(
                      value: importGrimoire,
                      child: Text('Grimoire character file'),
                    ),
                    for (final i in _importers) DropdownMenuItem(value: i.id, child: Text(i.name)),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _choice = v ?? importAuto),
                ),
              ),
              const SizedBox(height: 20),
              ImporterList(client: widget.client, listing: _listing, onChanged: _load),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}

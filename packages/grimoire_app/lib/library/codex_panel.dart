import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/catalogue_sections.dart' show codexStatusProvider;
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/open_url.dart';

/// Where a book or system stands in Grimoire Codex DB, in its editor: linked
/// or not, its record, sending it there (a new record, or corrections), and
/// unlinking it. Finding a record is Fetch metadata's: applying a Grimoire
/// Codex DB match links it. Shown only when the server uses Grimoire Codex DB.
/// Mirrors the web's CodexPanel.
class CodexPanel extends ConsumerStatefulWidget {
  const CodexPanel({
    super.key,
    required this.kind,
    required this.id,
    required this.codexId,
    required this.onLinkChanged,
  });

  /// `books` or `systems`.
  final String kind;
  final String id;
  final String? codexId;
  final VoidCallback onLinkChanged;

  @override
  ConsumerState<CodexPanel> createState() => _CodexPanelState();
}

class _CodexPanelState extends ConsumerState<CodexPanel> {
  String? _error;
  String? _result;
  String? _editUrl;
  bool _busy = false;

  Future<void> _unlink() async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      await ref.read(activeClientProvider)!.codexUnlink(widget.kind, widget.id);
      widget.onLinkChanged();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final r = await showDialog<CodexSubmitResponse>(
      context: context,
      builder: (_) =>
          CodexSendDialog(kind: widget.kind, id: widget.id, linked: widget.codexId != null),
    );
    if (r == null || !mounted) return;
    setState(() {
      _result = codexResultText(r);
      _editUrl = r.editUrl.isEmpty ? null : r.editUrl;
    });
    if (r.linked && r.codexId != widget.codexId) widget.onLinkChanged();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(codexStatusProvider).value;
    if (status == null || !status.enabled) return const SizedBox.shrink();
    final linked = widget.codexId != null;
    final record = linked ? Uri.tryParse('${status.url}/${widget.kind}/${widget.codexId}') : null;
    return Column(
      key: const Key('codex-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.storage_outlined, size: 14, color: GrimoireColors.textMuted),
            SizedBox(width: 6),
            Text(
              'Grimoire Codex DB',
              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (linked)
              TextButton.icon(
                key: const Key('codex-record'),
                onPressed: record == null ? null : () => ref.read(openUrlProvider)(record),
                icon: const Icon(Icons.open_in_new, size: 14),
                label: const Text('Linked · view on Grimoire Codex DB'),
              )
            else
              const Text(
                'Not linked. Use Fetch metadata to find it in Grimoire Codex DB.',
                style: TextStyle(color: GrimoireColors.textDim),
              ),
            OutlinedButton.icon(
              key: const Key('codex-send'),
              onPressed: _busy ? null : _send,
              icon: const Icon(Icons.send_outlined, size: 14),
              label: Text(linked ? 'Send corrections' : 'Add to Grimoire Codex DB'),
            ),
            if (linked)
              TextButton(
                key: const Key('codex-unlink'),
                onPressed: _busy ? null : _unlink,
                child: const Text('Unlink'),
              ),
          ],
        ),
        if (_result != null)
          Row(
            children: [
              Flexible(child: Text(_result!, key: const Key('codex-result'))),
              if (_editUrl != null)
                TextButton(
                  onPressed: () {
                    final u = Uri.tryParse(_editUrl!);
                    if (u != null) ref.read(openUrlProvider)(u);
                  },
                  child: const Text('View the edit'),
                ),
            ],
          ),
        if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
      ],
    );
  }
}

/// What to send to Grimoire Codex DB: the fields it lacks or disagrees on
/// (ticked), the cover, a new book's system, where text came from and the
/// credit due, and a note for reviewers. Compares what is saved. Mirrors the
/// web's CodexSendForm.
class CodexSendDialog extends ConsumerStatefulWidget {
  const CodexSendDialog({super.key, required this.kind, required this.id, required this.linked});

  final String kind;
  final String id;
  final bool linked;

  @override
  ConsumerState<CodexSendDialog> createState() => _CodexSendDialogState();
}

class _CodexSendDialogState extends ConsumerState<CodexSendDialog> {
  CodexCompareResponse? _c;
  Object? _loadError;
  Set<String> _fields = {};
  bool _cover = false;
  String _system = '';

  /// The attribution source picked: its id, `other`, or none.
  String? _sourceId;
  final _url = TextEditingController();
  final _note = TextEditingController();
  bool _credit = true;
  bool _busy = false;
  String? _error;

  static const _other = 'other';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await ref.read(activeClientProvider)!.codexCompare(widget.kind, widget.id);
      if (!mounted) return;
      final found = c.attributionSources.where((x) => x.url.isNotEmpty).firstOrNull;
      setState(() {
        _c = c;
        _fields = codexDefaultFields(c);
        _cover = c.cover.status == 'only_local';
        _system = codexInitialSystem(c);
        _sourceId = found?.id;
        _url.text = found?.url ?? '';
      });
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  CodexAttributionSource? get _scraper =>
      _c?.attributionSources.where((x) => x.id == _sourceId).firstOrNull;

  Map<String, Object?> _body() => codexSubmitBody(
    _c!,
    fields: _fields,
    cover: _cover,
    note: _note.text.trim(),
    sourceUrl: _url.text,
    sourceName: _scraper?.name,
    credit: _credit,
    system: _system,
  );

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(activeClientProvider)!.codexSubmit(widget.kind, widget.id, _body());
      if (mounted) Navigator.pop(context, r);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return AlertDialog(
      key: const Key('codex-send-dialog'),
      title: Text(widget.linked ? 'Send corrections' : 'Add to Grimoire Codex DB'),
      content: SizedBox(
        width: 600,
        height: 520,
        child: c == null
            ? (_loadError == null
                  ? const Center(child: Text('Comparing with Grimoire Codex DB…'))
                  : ErrorMessage(error: _loadError!, onRetry: _load))
            : _form(c),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('codex-send-go'),
          onPressed: c == null || _busy || !_canSend(c) ? null : _send,
          child: Text(_busy ? 'Sending…' : 'Send'),
        ),
      ],
    );
  }

  bool _canSend(CodexCompareResponse c) {
    final body = _body();
    return codexCanSend(
      c,
      fields: _fields,
      cover: _cover,
      crediting: body.containsKey('attribution'),
      sourceUrl: _url.text,
      system: _system,
    );
  }

  Widget _form(CodexCompareResponse c) {
    final changes = [
      for (final f in c.fields)
        if (codexSendable.contains(f.status)) f,
    ];
    final same = c.fields.where((f) => f.status == 'same').length;
    final needsSystem = c.system != null && c.system!.codexId == null;
    final urlOk = codexSourceUrlOk(_url.text);
    return ListView(
      children: [
        Text(
          widget.linked
              ? 'Compares what is saved here. Save your edits first.'
              : widget.kind == 'books'
              ? "This creates the book in Grimoire Codex DB, under its game system's record, for "
                    'everyone to see. Depending on your account it may wait for review.'
              : 'This creates the system in Grimoire Codex DB for everyone to see. Depending on '
                    'your account it may wait for review.',
          style: const TextStyle(color: GrimoireColors.textDim),
        ),
        const SizedBox(height: 10),
        Text(
          widget.linked ? 'Changes to send' : 'Fields to send',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (changes.isEmpty)
          const Text(
            'Nothing differs from Grimoire Codex DB.',
            style: TextStyle(color: GrimoireColors.textMuted),
          ),
        for (final f in changes)
          CheckboxListTile(
            key: Key('codex-field-${f.field}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _fields.contains(f.field),
            onChanged: (v) =>
                setState(() => v == true ? _fields.add(f.field) : _fields.remove(f.field)),
            title: Text(fieldLabel(f.field)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This library: ${formatValue(f.local)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (formatValue(f.remote).isNotEmpty)
                  Text(
                    'Grimoire Codex DB: ${formatValue(f.remote)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: GrimoireColors.textMuted),
                  ),
              ],
            ),
          ),
        if (same > 0)
          Text(
            'Already the same ($same)',
            style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        if (c.cover.status == 'only_local' || c.cover.status == 'differs')
          CheckboxListTile(
            key: const Key('codex-cover'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _cover,
            onChanged: (v) => setState(() => _cover = v ?? false),
            title: const Text('Cover'),
            subtitle: Text(
              c.cover.status == 'only_local'
                  ? 'Grimoire Codex DB has no cover yet.'
                  : 'Differs from the cover on Grimoire Codex DB.',
            ),
          ),
        if (needsSystem) ...[
          const SizedBox(height: 10),
          Text(
            '${c.system!.name} is not linked to Grimoire Codex DB. Which system does this '
            'book belong to?',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          RadioGroup<String>(
            groupValue: _system,
            onChanged: (v) => setState(() => _system = v ?? ''),
            child: Column(
              children: [
                for (final x in c.system!.candidates)
                  RadioListTile<String>(
                    key: Key('codex-system-${x.codexId}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: x.codexId,
                    title: Text(x.label.isEmpty ? x.name : x.label),
                  ),
                RadioListTile<String>(
                  key: const Key('codex-system-create'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: codexCreateSystem,
                  title: Text('Add ${c.system!.name} to Grimoire Codex DB as a new system'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          key: const Key('codex-source'),
          initialValue: _sourceId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Source', isDense: true),
          items: [
            const DropdownMenuItem(value: null, child: Text('None')),
            for (final x in c.attributionSources)
              DropdownMenuItem(value: x.id, child: Text(x.name)),
            const DropdownMenuItem(value: _other, child: Text('Another link')),
          ],
          onChanged: (v) => setState(() {
            _sourceId = v;
            final found = c.attributionSources.where((x) => x.id == v).firstOrNull;
            _url.text = found?.url ?? (v == _other ? _url.text : '');
          }),
        ),
        if (_sourceId != null) ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('codex-source-url'),
            controller: _url,
            decoration: InputDecoration(
              labelText: 'Link to the page this came from',
              isDense: true,
              errorText: urlOk ? null : 'Enter an http(s) link.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_scraper != null)
            CheckboxListTile(
              key: const Key('codex-credit'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _credit,
              onChanged: (v) => setState(() => _credit = v ?? true),
              title: Text('Credit the description and tags to ${_scraper!.name}'),
              subtitle: const Text(
                'Text from another site is not CC0, so Grimoire Codex DB credits it wherever '
                'it is shown.',
              ),
            ),
        ],
        const SizedBox(height: 8),
        TextField(
          key: const Key('codex-note'),
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Note for reviewers (optional)',
            hintText: "e.g. From the publisher's product page",
            isDense: true,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
          ),
      ],
    );
  }
}

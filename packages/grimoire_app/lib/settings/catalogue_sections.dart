import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'server_settings.dart';
import 'settings_common.dart';

GrimoireClient _client(WidgetRef ref) => ref.read(activeClientProvider)!;

// ------------------------------------------------------------ Grimoire Codex DB

final codexStatusProvider = FutureProvider.autoDispose<CodexStatus>(
  (ref) => ref.watch(activeClientProvider)!.codexStatus(),
);

final codexSettingsProvider = FutureProvider.autoDispose<CodexSettingsResponse>(
  (ref) => ref.watch(activeClientProvider)!.codexSettings(),
);

/// Grimoire Codex DB, the community catalogue built into Grimoire: its
/// address, what is sent to it, the collection kept in step, and a test.
class CodexSection extends ConsumerStatefulWidget {
  const CodexSection({super.key});

  @override
  ConsumerState<CodexSection> createState() => _CodexSectionState();
}

class _CodexSectionState extends ConsumerState<CodexSection> {
  final _url = TextEditingController();
  final _urlFocus = FocusNode();
  CodexSettingsResponse? _values;
  bool _saving = false;
  String? _error;
  String? _test;
  bool _testFailed = false;
  bool _testing = false;
  String? _sync;
  bool _syncFailed = false;
  bool _syncing = false;

  static const _pins = {
    'url': 'GRIMOIRE_CODEX_DB_URL',
    'send_hashes': 'GRIMOIRE_CODEX_DB_SEND_HASHES',
    'sync_collection': 'GRIMOIRE_CODEX_DB_SYNC_COLLECTION',
  };

  @override
  void initState() {
    super.initState();
    _urlFocus.addListener(() {
      if (!_urlFocus.hasFocus) _saveUrl();
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  bool _pinned(String key) => _values?.locked.contains(key) ?? false;

  /// Saves [changes]; the saved settings, or null when refused.
  Future<CodexSettingsResponse?> _save(CodexSettingsUpdate changes) async {
    setState(() {
      _saving = true;
      _error = null;
      _test = null;
    });
    try {
      final v = await _client(ref).saveCodexSettings(changes);
      if (!mounted) return null;
      setState(() => _values = v);
      _url.text = v.url;
      ref.invalidate(codexStatusProvider);
      return v;
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not saved - ${refusal(e)}');
      return null;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _saveUrl() {
    final url = _url.text.trim();
    if (_values == null || _pinned('url') || url.isEmpty || url == _values!.url) return;
    _save(CodexSettingsUpdate(url: url));
  }

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _test = null;
    });
    try {
      final r = await _client(ref).testCodex();
      if (mounted) {
        setState(() {
          _testFailed = false;
          _test = r.account == null
              ? 'Connected.'
              : 'Connected as ${r.account!.name} (${r.account!.role}).';
        });
      }
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _testFailed = true;
          _test = refusal(e);
        });
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _runSync() async {
    setState(() {
      _syncing = true;
      _sync = null;
    });
    try {
      final r = await _client(ref).syncCodexCollection();
      final unknown = r.unknown.books.length + r.unknown.systems.length;
      if (mounted) {
        setState(() {
          _syncFailed = false;
          _sync = [
            'Books marked: ${r.books}. Systems marked: ${r.systems}.',
            if (unknown == 1) '1 linked record is no longer in Grimoire Codex DB.',
            if (unknown > 1) '$unknown linked records are no longer in Grimoire Codex DB.',
          ].join(' ');
        });
      }
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _syncFailed = true;
          _sync = refusal(e);
        });
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Widget _switch(String key, String title, String hint, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        key: Key('codex-$key'),
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(_pinned(key) ? 'Set by ${_pins[key]} in the environment.' : hint),
        value: value,
        onChanged: _saving || _pinned(key) ? null : onChanged,
      );

  Widget _body(CodexSettingsResponse v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        key: const Key('codex-url'),
        controller: _url,
        focusNode: _urlFocus,
        enabled: !_pinned('url'),
        autocorrect: false,
        decoration: InputDecoration(
          isDense: true,
          labelText: 'Grimoire Codex DB address',
          helperText: _pinned('url')
              ? 'Set by ${_pins['url']} in the environment.'
              : 'Change this only to use a self-hosted Grimoire Codex DB.',
        ),
        onSubmitted: (_) => _saveUrl(),
      ),
      const SizedBox(height: 10),
      _switch(
        'send_hashes',
        'Send file hashes when looking up books',
        'Identifies a book exactly, even with a messy file name, but tells Grimoire Codex DB which '
            'files this library holds.',
        v.sendHashes,
        (on) => _save(CodexSettingsUpdate(sendHashes: on)),
      ),
      _switch(
        'sync_collection',
        'Keep my Grimoire Codex DB collection in sync',
        'Marks the books and systems linked here as owned on Grimoire Codex DB, so you can filter '
            'by what you own. Only which records this library holds is sent, to the account that '
            'owns the API token.',
        v.syncCollection,
        (on) async {
          setState(() => _sync = null);
          final saved = await _save(CodexSettingsUpdate(syncCollection: on));
          // Switched on, a first sync runs straight away.
          if (on && (saved?.syncCollection ?? false)) await _runSync();
        },
      ),
      if (v.syncCollection)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                key: const Key('codex-sync'),
                onPressed: _syncing ? null : _runSync,
                child: Text(_syncing ? 'Syncing…' : 'Sync collection now'),
              ),
              if (_sync != null)
                Text(
                  _sync!,
                  key: const Key('codex-sync-result'),
                  style: TextStyle(
                    color: _syncFailed ? GrimoireColors.danger : GrimoireColors.textDim,
                  ),
                ),
            ],
          ),
        ),
      const Text(
        'Uses the API token set in GRIMOIRE_CODEX_DB_API_TOKEN. Everything sent is credited to '
        'that token\'s Grimoire Codex DB account.',
        style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton(
            key: const Key('codex-test'),
            onPressed: _testing ? null : _runTest,
            child: Text(_testing ? 'Testing…' : 'Test connection'),
          ),
          if (_test != null)
            Text(
              _test!,
              key: const Key('codex-test-result'),
              style: TextStyle(color: _testFailed ? GrimoireColors.danger : GrimoireColors.textDim),
            ),
        ],
      ),
      SettingsError(_error),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(codexStatusProvider);
    return SettingsSection(
      key: const Key('section-codex'),
      title: 'Grimoire Codex DB',
      description:
          'The community catalogue of TTRPG systems and books, built into Grimoire. Fetching '
          'metadata can look records up there, and using a result links the record to it.',
      child: AsyncBody(
        value: status,
        onRetry: () => ref.invalidate(codexStatusProvider),
        data: (s) => !s.enabled
            ? const Text(
                'Grimoire Codex DB isn\'t turned on for this server. Setting '
                'GRIMOIRE_CODEX_DB_API_TOKEN on the server turns it on.',
                key: Key('codex-off'),
                style: TextStyle(color: GrimoireColors.textMuted),
              )
            : AsyncBody(
                value: ref.watch(codexSettingsProvider),
                onRetry: () => ref.invalidate(codexSettingsProvider),
                data: (loaded) {
                  // Read only once Codex is known to be on.
                  if (_values == null) {
                    _values = loaded;
                    _url.text = loaded.url;
                  }
                  return _body(_values!);
                },
              ),
      ),
    );
  }
}

// ------------------------------------------------------------ lookup lists

/// The values in one of the lookup lists: genres, dice and materials, or
/// one of the flat lists by its path.
final lookupProvider = FutureProvider.autoDispose.family<List<Object>, String>((ref, list) {
  final client = ref.watch(activeClientProvider)!;
  return switch (list) {
    'genres' => client.genres(),
    'dice-materials' => client.diceMaterials(),
    _ => client.lookupValues(list),
  };
});

/// One lookup list the editors offer: added to, and taken from, with what
/// uses a value said before it goes. Long lists start closed.
class LookupSection extends ConsumerStatefulWidget {
  const LookupSection({
    super.key,
    required this.list,
    required this.title,
    required this.description,
    this.placeholder = 'Name',
  });

  /// Its path: `genres`, `dice-materials`, `system-families`, `parent-systems`
  /// or `licenses`.
  final String list;
  final String title;
  final String description;
  final String placeholder;

  @override
  ConsumerState<LookupSection> createState() => _LookupSectionState();
}

class _LookupSectionState extends ConsumerState<LookupSection> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  String? _parent;
  String _group = 'Custom';
  bool _open = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final client = _client(ref);
      switch (widget.list) {
        case 'genres':
          await client.addGenre(name, parentId: _parent);
        case 'dice-materials':
          await client.addDiceMaterial(name, _group);
        default:
          await client.addLookupValue(widget.list, name);
      }
      _name.clear();
      setState(() {
        _parent = null;
        _open = true;
      });
      ref.invalidate(lookupProvider(widget.list));
      if (mounted) settingsTell(context, 'Added $name.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not added - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _nameFocus.requestFocus();
  }

  Future<void> _remove(String id, String name) async {
    // A genre goes with every genre under it, whether or not they are used,
    // so those are named first.
    if (widget.list == 'genres') {
      final all = (ref.read(lookupProvider('genres')).value ?? const []).cast<GenreOut>();
      final under = <String>[];
      void collect(String parent) {
        for (final g in all.where((g) => g.parentId == parent)) {
          if (under.contains(g.name)) continue;
          under.add(g.name);
          collect(g.id);
        }
      }

      collect(id);
      if (under.isNotEmpty &&
          !await confirmAction(
            context,
            title: 'Remove $name?',
            message:
                'Its ${under.length == 1 ? 'sub-genre goes' : '${under.length} sub-genres go'} '
                'with it: ${under.join(', ')}.',
            action: 'Remove',
          )) {
        return;
      }
      if (!mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = _client(ref);
    try {
      try {
        await client.removeLookupValue(widget.list, id);
      } on GrimoireException catch (e) {
        final used = inUse(e);
        if (used == null) rethrow;
        // Still in use: say how much, and go ahead only if asked.
        if (!mounted ||
            !await confirmAction(
              context,
              title: 'Remove ${used.name.isEmpty ? name : used.name}?',
              message:
                  '"${used.name.isEmpty ? name : used.name}" is used by ${used.count} '
                  '${used.count == 1 ? 'item' : 'items'}. Removing it takes it off them.',
              action: 'Remove',
            )) {
          return;
        }
        await client.removeLookupValue(widget.list, id, force: true);
      }
      ref.invalidate(lookupProvider(widget.list));
      if (mounted) settingsTell(context, 'Removed $name.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not removed - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String id, String name, bool isDefault, {int depth = 0}) => Container(
    key: Key('lookup-${widget.list}-$id'),
    padding: EdgeInsets.only(left: 8.0 + depth * 20),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: GrimoireColors.border)),
    ),
    child: Row(
      children: [
        if (depth > 0) const Text('└ ', style: TextStyle(color: GrimoireColors.textMuted)),
        Expanded(child: Text(name)),
        if (isDefault)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Text('default', style: TextStyle(fontSize: 11, color: GrimoireColors.textMuted)),
          ),
        IconButton(
          key: Key('lookup-remove-${widget.list}-$id'),
          tooltip: 'Remove $name',
          visualDensity: VisualDensity.compact,
          onPressed: _busy ? null : () => _remove(id, name),
          icon: const Icon(Icons.delete_outline, size: 18),
        ),
      ],
    ),
  );

  List<Widget> _rows(List<Object> values) => switch (widget.list) {
    'genres' => [
      for (final n in genreTree(values.cast<GenreOut>()))
        _row(n.genre.id, n.genre.name, n.genre.isDefault, depth: n.depth),
    ],
    'dice-materials' => [
      for (final g in {
        for (final d in values.cast<DiceMaterialOut>()) d.group.isEmpty ? 'Custom' : d.group,
      }) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(g, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        for (final d in values.cast<DiceMaterialOut>())
          if ((d.group.isEmpty ? 'Custom' : d.group) == g) _row(d.id, d.name, d.isDefault),
      ],
    ],
    _ => [for (final v in values.cast<LookupOut>()) _row(v.id, v.name, v.isDefault)],
  };

  @override
  Widget build(BuildContext context) {
    final values = ref.watch(lookupProvider(widget.list));
    return SettingsSection(
      key: Key('section-${widget.list}'),
      title: widget.title,
      description: widget.description,
      child: AsyncBody(
        value: values,
        onRetry: () => ref.invalidate(lookupProvider(widget.list)),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 240,
                  child: TextField(
                    key: Key('lookup-name-${widget.list}'),
                    controller: _name,
                    focusNode: _nameFocus,
                    decoration: InputDecoration(isDense: true, hintText: widget.placeholder),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                if (widget.list == 'genres')
                  SizedBox(
                    width: 220,
                    child: DropdownButton<String?>(
                      key: const Key('lookup-parent'),
                      isExpanded: true,
                      value: _parent,
                      hint: const Text('Top level'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Top level')),
                        for (final n in genreTree(list.cast<GenreOut>()))
                          DropdownMenuItem(
                            value: n.genre.id,
                            child: Text('${'   ' * n.depth}${n.genre.name}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _parent = v),
                    ),
                  ),
                if (widget.list == 'dice-materials')
                  SizedBox(
                    width: 140,
                    child: DropdownButton<String>(
                      key: const Key('lookup-group'),
                      isExpanded: true,
                      value: _group,
                      items: [
                        for (final g in diceGroups) DropdownMenuItem(value: g, child: Text(g)),
                      ],
                      onChanged: (v) => setState(() => _group = v ?? _group),
                    ),
                  ),
                FilledButton.icon(
                  key: Key('lookup-add-${widget.list}'),
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            SettingsError(_error),
            const SizedBox(height: 8),
            TextButton.icon(
              key: Key('lookup-toggle-${widget.list}'),
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(_open ? Icons.expand_less : Icons.expand_more, size: 18),
              label: Text(
                list.isEmpty
                    ? 'Nothing here yet.'
                    : _open
                    ? 'Hide the list'
                    : 'Show all ${list.length}',
              ),
            ),
            if (_open) ..._rows(list),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ sidecar files

final sidecarSettingsProvider = FutureProvider.autoDispose<SidecarSettings>(
  (ref) => ref.watch(activeClientProvider)!.sidecarSettings(),
);

/// Writing Grimoire's metadata into the library as files beside each book.
class SidecarSection extends ConsumerStatefulWidget {
  const SidecarSection({super.key});

  @override
  ConsumerState<SidecarSection> createState() => _SidecarSectionState();
}

class _SidecarSectionState extends ConsumerState<SidecarSection> {
  SidecarSettings? _saved;
  List<String> _formats = const [];
  bool _covers = false;
  bool _overwrite = false;
  bool _saving = false;
  bool _exporting = false;
  String? _result;
  String? _error;

  static const _dirtyId = 'sidecars';

  @override
  void initState() {
    super.initState();
    ref.listenManual(sidecarSettingsProvider, (_, next) {
      final s = next.value;
      if (s == null || _saved != null) return;
      _show(s);
    }, fireImmediately: true);
  }

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    Future.microtask(() => dirty.mark(_dirtyId, false));
    super.deactivate();
  }

  void _show(SidecarSettings s) {
    _saved = s;
    _formats = [...?s.formats];
    _covers = s.covers;
    _overwrite = s.overwriteForeign;
  }

  bool get _dirty =>
      _saved != null &&
      (!sameFormats(_formats, _saved!.formats ?? const []) ||
          _covers != _saved!.covers ||
          _overwrite != _saved!.overwriteForeign);

  void _set(VoidCallback change) {
    setState(change);
    ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, _dirty);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final s = await _client(ref).saveSidecarSettings(
        SidecarSettings(
          // In the fixed order, whatever order they were ticked in.
          formats: [
            for (final f in sidecarFormats.keys)
              if (_formats.contains(f)) f,
          ],
          covers: _covers,
          overwriteForeign: _overwrite,
        ),
      );
      if (!mounted) return;
      setState(() => _show(s));
      ref.read(settingsDirtyProvider.notifier).mark(_dirtyId, false);
      settingsTell(context, 'Sidecar settings saved.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Not saved - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _result = null;
      _error = null;
    });
    try {
      final r = await _client(ref).exportSidecars();
      if (!mounted) return;
      setState(
        () => _result = r.readOnly
            ? 'The library is read-only, so no files were written.'
            : [exportSummary(r), ...r.errors.take(3)].join('\n'),
      );
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = 'Export failed - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _check(String key, String title, String hint, bool value, ValueChanged<bool> onChanged) =>
      CheckboxListTile(
        key: Key(key),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(title),
        subtitle: Text(hint),
        value: value,
        onChanged: (v) => onChanged(v ?? false),
      );

  @override
  Widget build(BuildContext context) {
    final saved = _saved?.formats ?? const <String>[];
    return SettingsSection(
      key: const Key('section-sidecars'),
      title: 'Metadata sidecars',
      description:
          'Write Grimoire\'s metadata into the library as files beside each book, so it travels '
          'with your files and other apps can read it. Off until a format is chosen. Editing a '
          'book later updates the sidecars it has; new books get them when scanned, and the '
          'export below writes them for the rest.',
      child: AsyncBody(
        value: ref.watch(sidecarSettingsProvider),
        onRetry: () => ref.invalidate(sidecarSettingsProvider),
        data: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final MapEntry(key: f, value: info) in sidecarFormats.entries)
              _check(
                'sidecar-$f',
                info.label,
                info.hint,
                _formats.contains(f),
                (on) => _set(
                  () => _formats = on ? [..._formats, f] : [..._formats.where((x) => x != f)],
                ),
              ),
            const Divider(),
            _check(
              'sidecar-covers',
              'Write cover images',
              'Saves each book\'s cover as an image beside it, so other apps show artwork too.',
              _covers,
              (on) => _set(() => _covers = on),
            ),
            _check(
              'sidecar-overwrite',
              'Replace sidecar files Grimoire didn\'t write',
              'Leave off to protect files you keep yourself, such as a .opf edited in Calibre; '
                  'they are counted as skipped instead.',
              _overwrite,
              (on) => _set(() => _overwrite = on),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('sidecar-save'),
                  onPressed: _dirty && !_saving ? _save : null,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
                OutlinedButton.icon(
                  key: const Key('sidecar-export'),
                  // The export writes what is saved, so it waits for a save.
                  onPressed: saved.isEmpty || _dirty || _exporting ? null : _export,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(_exporting ? 'Exporting…' : 'Export metadata to the library'),
                ),
              ],
            ),
            if (saved.isEmpty || _dirty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  saved.isEmpty
                      ? 'Choose and save a format first.'
                      : 'Save the changes to export with them.',
                  key: const Key('sidecar-export-why'),
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ),
            if (_result != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_result!, key: const Key('sidecar-result')),
              ),
            SettingsError(_error),
          ],
        ),
      ),
    );
  }
}

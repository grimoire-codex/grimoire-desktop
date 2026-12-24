import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

/// The sources that can fill in a book's or a system's details.
final metadataSourcesProvider = FutureProvider.autoDispose
    .family<List<MetadataSource>, ({String kind, String id})>(
      (ref, k) => ref.watch(activeClientProvider)!.metadataSources(k.kind, k.id),
    );

/// Fills in a book's or a system's details from a source: pick the source,
/// search it (or paste a link or id), pick a match, then tick the fields to
/// take. Fetching writes nothing; applying saves just the ticked fields, and
/// those already filled in start unticked. Returns what was saved, or null.
/// Mirrors the web's MetadataFetchDialog.
Future<Map<String, Object?>?> fetchMetadata(
  BuildContext context, {
  required String kind,
  required String id,
  required String query,
}) => showDialog<Map<String, Object?>>(
  context: context,
  builder: (_) => MetadataFetchDialog(kind: kind, id: id, query: query),
);

class MetadataFetchDialog extends ConsumerStatefulWidget {
  const MetadataFetchDialog({super.key, required this.kind, required this.id, required this.query});

  /// `books` or `systems`.
  final String kind;
  final String id;
  final String query;

  @override
  ConsumerState<MetadataFetchDialog> createState() => _MetadataFetchDialogState();
}

class _MetadataFetchDialogState extends ConsumerState<MetadataFetchDialog> {
  late final _query = TextEditingController(text: widget.query);
  final _paste = TextEditingController();
  String? _source;
  List<MetadataCandidate>? _results;
  MetadataFetchResponse? _detail;
  Set<String> _ticked = {};
  String? _picked;
  String? _error;
  bool _busy = false;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void dispose() {
    _query.dispose();
    _paste.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on GrimoireException catch (e) {
      // A source's own words (nothing found, a bad link) say more than a
      // generic "no longer in the library".
      if (mounted) {
        setState(
          () => _error = e.isNotFound && e.message.isNotEmpty ? e.message : describeError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() => _run(() async {
    final q = _query.text.trim();
    if (_source == null || q.isEmpty) return;
    final found = await _client.metadataSearch(widget.kind, widget.id, _source!, q);
    if (mounted) {
      setState(() {
        _results = found;
        _detail = null;
      });
    }
  });

  Future<void> _fetch({String? identity, String? paste}) => _run(() async {
    final d = await _client.metadataFetch(
      widget.kind,
      widget.id,
      _source!,
      identity: identity,
      paste: paste,
      query: _query.text.trim(),
    );
    if (mounted) {
      setState(() {
        _picked = identity;
        _detail = d;
        _ticked = defaultFetchSelection(d.fields);
      });
    }
  });

  Future<void> _apply() => _run(() async {
    final payload = fetchPayload(_detail!.fields, _ticked);
    if (payload.isEmpty) return;
    widget.kind == 'books'
        ? await _client.updateBook(widget.id, payload)
        : await _client.updateSystem(widget.id, payload);
    if (mounted) Navigator.pop(context, payload);
  });

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(metadataSourcesProvider((kind: widget.kind, id: widget.id)));
    return AlertDialog(
      key: const Key('fetch-dialog'),
      title: const Text('Fetch metadata'),
      content: SizedBox(
        width: 640,
        height: 520,
        child: AsyncBody(
          value: sources,
          onRetry: () =>
              ref.invalidate(metadataSourcesProvider((kind: widget.kind, id: widget.id))),
          data: (list) {
            if (list.isEmpty) {
              return const Text(
                'No source is installed that can fill in these details.',
                style: TextStyle(color: GrimoireColors.textMuted),
              );
            }
            final source = list.where((s) => s.id == _source).firstOrNull;
            if (_source == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _source == null) setState(() => _source = list.first.id);
              });
            }
            return _detail == null ? _pick(list, source) : _review(_detail!);
          },
        ),
      ),
      actions: [
        if (_detail != null)
          TextButton(
            key: const Key('fetch-back'),
            onPressed: () => setState(() => _detail = null),
            child: const Text('Back to the matches'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        if (_detail != null)
          FilledButton(
            key: const Key('fetch-apply'),
            onPressed: _busy || _ticked.isEmpty ? null : _apply,
            child: Text(
              _ticked.isEmpty
                  ? 'Apply'
                  : 'Apply ${_ticked.length} field${_ticked.length == 1 ? '' : 's'}',
            ),
          ),
      ],
    );
  }

  Widget _pick(List<MetadataSource> list, MetadataSource? source) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      DropdownButtonFormField<String>(
        key: const Key('fetch-source'),
        initialValue: _source ?? list.first.id,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Source', isDense: true),
        items: [for (final s in list) DropdownMenuItem(value: s.id, child: Text(s.name))],
        onChanged: (v) => setState(() {
          _source = v;
          _results = null;
        }),
      ),
      if ((source?.description ?? '').isNotEmpty)
        Text(
          source!.description!,
          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('fetch-query'),
              controller: _query,
              decoration: const InputDecoration(
                hintText: 'Search for…',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('fetch-search'),
            onPressed: _busy ? null : _search,
            child: const Text('Search'),
          ),
        ],
      ),
      if (source?.supportsPaste ?? false)
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('fetch-paste'),
                controller: _paste,
                decoration: const InputDecoration(
                  hintText: "Or paste the source's link or id",
                  isDense: true,
                ),
                onSubmitted: (v) => v.trim().isEmpty ? null : _fetch(paste: v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: const Key('fetch-paste-go'),
              onPressed: _busy
                  ? null
                  : () => _paste.text.trim().isEmpty ? null : _fetch(paste: _paste.text.trim()),
              child: const Text('Use it'),
            ),
          ],
        ),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
      Expanded(
        child: _results == null
            ? const SizedBox.shrink()
            : _results!.isEmpty
            ? const Text('Nothing found.', style: TextStyle(color: GrimoireColors.textMuted))
            : ListView(
                children: [
                  for (final r in _results!)
                    ListTile(
                      key: Key('match-${r.identity}'),
                      dense: true,
                      selected: r.identity == _picked,
                      title: Text(r.label),
                      subtitle: r.url.isEmpty ? null : Text(r.url),
                      trailing: r.identity == _picked
                          ? const Text('Picked last', style: TextStyle(fontSize: 11))
                          : const Icon(Icons.chevron_right, size: 18),
                      onTap: _busy ? null : () => _fetch(identity: r.identity),
                    ),
                ],
              ),
      ),
    ],
  );

  Widget _review(MetadataFetchResponse d) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (d.url.isNotEmpty)
        Text(d.url, style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          'Tick the fields to take. Fields already filled in start unticked.',
          style: TextStyle(color: GrimoireColors.textDim),
        ),
      ),
      if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
      Expanded(
        child: ListView(
          children: [
            for (final f in d.fields)
              CheckboxListTile(
                key: Key('fetch-field-${f.field}'),
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                value: _ticked.contains(f.field),
                onChanged: f.status == 'same'
                    ? null
                    : (v) => setState(
                        () => v == true ? _ticked.add(f.field) : _ticked.remove(f.field),
                      ),
                title: Row(
                  children: [
                    Text(fieldLabel(f.field)),
                    const SizedBox(width: 8),
                    Text(
                      diffStatusLabel(f.status),
                      style: TextStyle(
                        fontSize: 11,
                        color: f.status == 'differs'
                            ? GrimoireColors.warning
                            : GrimoireColors.textMuted,
                      ),
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (formatValue(f.current).isNotEmpty)
                      Text(
                        'Now: ${formatValue(f.current)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    Text(
                      'From ${d.attribution.isEmpty ? 'the source' : d.attribution}: '
                      '${formatValue(f.incoming)}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: GrimoireColors.text),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

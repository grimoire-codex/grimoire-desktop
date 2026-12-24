import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import '../../widgets/save_file.dart';
import 'campaign_icons.dart';
import 'wiki_visibility.dart';

/// A campaign's note templates, with what the server allows.
final wikiTemplatesProvider = FutureProvider.autoDispose.family<WikiTemplateListOut, String>(
  (ref, campaignId) => ref.watch(activeClientProvider)!.wikiTemplates(campaignId),
);

/// What picking a template answers: a new note's starting point.
typedef TemplateStart = ({WikiPageFields fields, String pageType});

typedef PickTemplateFile = Future<Upload?> Function();

const _templateTypes = file_selector.XTypeGroup(
  label: 'Templates',
  extensions: ['md', 'markdown', 'txt', 'zip'],
  uniformTypeIdentifiers: [
    'public.zip-archive',
    'public.plain-text',
    'net.daringfireball.markdown',
  ],
);

Future<Upload?> pickTemplateFile() async {
  final file = await file_selector.openFile(
    // Android's picker hides files whose kind it doesn't know, .md among them.
    acceptedTypeGroups: Platform.isAndroid ? const [] : const [_templateTypes],
  );
  if (file == null) return null;
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    contentType: 'application/octet-stream',
  );
}

/// How the templates dialog asks for a file. Tests swap in their own.
final templateFilePickerProvider = Provider<PickTemplateFile>((ref) => pickTemplateFile);

enum _Tab { mine, browse, create }

/// Manages a campaign's note templates: start a page from one, download from
/// the community catalogue, write or upload one, export one. Templates are
/// the campaign's own copies. Mirrors the web's `WikiTemplateModal.tsx`.
///
/// Pops with a [TemplateStart] when a template is chosen; the page is only
/// made when it is saved.
class WikiTemplatesDialog extends ConsumerStatefulWidget {
  const WikiTemplatesDialog({super.key, required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<WikiTemplatesDialog> createState() => _WikiTemplatesDialogState();
}

class _WikiTemplatesDialogState extends ConsumerState<WikiTemplatesDialog> {
  _Tab _tab = _Tab.mine;

  /// The template open in the editor; the Create tab has none.
  String? _editing;
  String? _busy;
  String? _error;
  String _status = '';
  int _browseGeneration = 0;

  /// The open editor, by template id ('' for a new one), so Save can reach it.
  final _editors = <String, GlobalKey<_TemplateEditorState>>{};

  bool get _editorOpen => _editing != null || _tab == _Tab.create;
  GlobalKey<_TemplateEditorState> get _editorKey =>
      _editors.putIfAbsent(_editing ?? '', GlobalKey<_TemplateEditorState>.new);

  String get _id => widget.rights.campaign.id;
  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _show(_Tab tab) => setState(() {
    _tab = tab;
    _editing = null;
    _error = null;
  });

  void _changed() => ref.invalidate(wikiTemplatesProvider(_id));

  Future<void> _attempt(String busy, Future<void> Function() action) async {
    setState(() {
      _busy = busy;
      _error = null;
      _status = '';
    });
    try {
      await action();
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } on FileSystemException catch (e) {
      if (mounted) setState(() => _error = "Couldn't save the file: ${e.message}");
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _use(WikiTemplateSummaryOut t) => _attempt(t.id, () async {
    final detail = await _client.wikiTemplate(_id, t.id);
    if (!mounted) return;
    Navigator.pop<TemplateStart>(context, templateStart(detail, group: widget.rights.isGroup));
  });

  Future<void> _export(WikiTemplateSummaryOut t) => _attempt(t.id, () async {
    final file = await _client.exportWikiTemplate(_id, t.id);
    final path = await ref.read(saveBytesProvider)(
      safeFileName(file.filename ?? '${t.name}.zip', fallback: 'template.zip'),
      file.bytes,
    );
    if (path != null && mounted) setState(() => _status = 'Saved to $path');
  });

  Future<void> _delete(WikiTemplateSummaryOut t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: SizedBox(
          width: 400,
          child: Text(
            'Delete the template "${t.name}"? Pages already made from it stay as they are.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _attempt(t.id, () async {
      await _client.deleteWikiTemplate(_id, t.id);
      _changed();
    });
  }

  Future<void> _upload() async {
    final file = await ref.read(templateFilePickerProvider)();
    if (file == null || !mounted) return;
    await _attempt('upload', () async {
      final t = await _client.uploadWikiTemplate(_id, file);
      _changed();
      if (mounted) setState(() => _status = 'Added "${t.name}".');
    });
  }

  Future<void> _saved(WikiTemplateDetailOut t, {required bool created}) async {
    _changed();
    _show(_Tab.mine);
    setState(() => _status = created ? 'Created "${t.name}".' : 'Saved "${t.name}".');
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(wikiTemplatesProvider(_id));
    final downloads = list.value?.downloadsEnabled ?? false;
    final tabs = [
      for (final t in _Tab.values)
        if (t != _Tab.browse || downloads) t,
    ];
    return AlertDialog(
      key: const Key('templates-dialog'),
      title: const Text('Note templates'),
      content: SizedBox(
        width: 680,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SegmentedButton<_Tab>(
                  key: const Key('templates-tabs'),
                  showSelectedIcon: false,
                  emptySelectionAllowed: true,
                  segments: [
                    for (final t in tabs)
                      ButtonSegment(
                        value: t,
                        label: Text(switch (t) {
                          _Tab.mine => 'My templates',
                          _Tab.browse => 'Browse',
                          _Tab.create => 'Create',
                        }, key: Key('templates-tab-${t.name}')),
                      ),
                  ],
                  // Nothing is selected while a template is being edited.
                  selected: {if (_editing == null) _tab},
                  onSelectionChanged: (s) {
                    if (s.isNotEmpty) _show(s.first);
                  },
                ),
                const Spacer(),
                if (_tab == _Tab.browse && _editing == null)
                  IconButton(
                    key: const Key('catalogue-refresh'),
                    tooltip: 'Refresh the catalogue',
                    onPressed: () => setState(() => _browseGeneration++),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                _status,
                key: const Key('templates-status'),
                style: const TextStyle(fontSize: 12, color: GrimoireColors.accent),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _error!,
                  key: const Key('templates-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
              ),
            Expanded(
              child: AsyncBody(value: list, onRetry: _changed, data: (l) => _body(l)),
            ),
          ],
        ),
      ),
      actions: [
        if (_editorOpen)
          FilledButton.icon(
            key: const Key('template-save'),
            onPressed: _busy != null
                ? null
                : () => _attempt('save', () async => _editorKey.currentState?.save()),
            icon: Icon(_editing == null ? Icons.add : Icons.save_outlined, size: 18),
            label: Text(_editing == null ? 'Create template' : 'Save'),
          ),
        if (_tab == _Tab.mine && _editing == null)
          OutlinedButton.icon(
            key: const Key('template-upload'),
            onPressed: _busy != null ? null : _upload,
            icon: const Icon(Icons.upload_outlined, size: 18),
            label: const Text('Upload a template (.md or .zip)'),
          ),
        TextButton(
          key: const Key('templates-close'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _body(WikiTemplateListOut l) {
    if (_editing != null || _tab == _Tab.create) {
      return _TemplateEditor(
        key: _editorKey,
        onError: (message) => setState(() => _error = message),
        campaignId: _id,
        templateId: _editing,
        categories: l.categories,
        group: widget.rights.isGroup,
        authorIsGm: widget.rights.isOwner,
        onSaved: _saved,
      );
    }
    if (_tab == _Tab.browse && l.downloadsEnabled) {
      return _CatalogueBrowser(
        key: ValueKey('browse-$_browseGeneration'),
        campaignId: _id,
        refresh: _browseGeneration > 0,
        onDownloaded: (t) {
          _changed();
          setState(() => _status = 'Added "${t.name}" to your templates.');
        },
      );
    }
    if (l.templates.isEmpty) {
      return const Center(
        child: Text(
          'No templates yet. Browse the community catalogue, write your own, or upload a '
          'Markdown file.',
          textAlign: TextAlign.center,
          style: TextStyle(color: GrimoireColors.textMuted),
        ),
      );
    }
    final groups = templatesByCategory(l.templates);
    return ListView(
      children: [
        for (final MapEntry(key: category, value: items) in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Semantics(
              header: true,
              child: Text(
                category,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: GrimoireColors.textDim,
                ),
              ),
            ),
          ),
          for (final t in items) _row(t, l.authoredSystem),
        ],
      ],
    );
  }

  Widget _row(WikiTemplateSummaryOut t, String authored) {
    final origin = templateOrigin(t, authored);
    final busy = _busy != null;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: Key('template-use-${t.id}'),
              onTap: busy ? null : () => _use(t),
              child: Tooltip(
                message: 'Start a page from this template',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      _busy == t.id
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.note_add_outlined,
                              size: 18,
                              color: GrimoireColors.accent,
                            ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (origin.isNotEmpty) _Tag(origin),
                              ],
                            ),
                            if (t.description.isNotEmpty)
                              Text(
                                t.description,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: GrimoireColors.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: Key('template-edit-${t.id}'),
            tooltip: 'Edit ${t.name}',
            onPressed: busy
                ? null
                : () => setState(() {
                    _editing = t.id;
                    _error = null;
                    _status = '';
                  }),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            key: Key('template-export-${t.id}'),
            tooltip: 'Export ${t.name} as a folder',
            onPressed: busy ? null : () => _export(t),
            icon: const Icon(Icons.download_outlined, size: 18),
          ),
          IconButton(
            key: Key('template-delete-${t.id}'),
            tooltip: 'Delete ${t.name}',
            onPressed: busy ? null : () => _delete(t),
            icon: const Icon(Icons.delete_outline, size: 18, color: GrimoireColors.danger),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(text, style: const TextStyle(fontSize: 11, color: GrimoireColors.textDim)),
  );
}

// --------------------------------------------------------------- catalogue

/// The community catalogue, a folder per game system; the campaign's own
/// system's folder opens first.
class _CatalogueBrowser extends ConsumerStatefulWidget {
  const _CatalogueBrowser({
    super.key,
    required this.campaignId,
    required this.refresh,
    required this.onDownloaded,
  });

  final String campaignId;
  final bool refresh;
  final ValueChanged<WikiTemplateDetailOut> onDownloaded;

  @override
  ConsumerState<_CatalogueBrowser> createState() => _CatalogueBrowserState();
}

class _CatalogueBrowserState extends ConsumerState<_CatalogueBrowser> {
  late Future<WikiTemplateBrowseOut> _load = _fetch(widget.refresh);
  final _have = <String>{};
  String? _busy;
  String? _added;
  String? _error;
  Timer? _addedTimer;

  Future<WikiTemplateBrowseOut> _fetch(bool refresh) async {
    final out = await ref
        .read(activeClientProvider)!
        .browseWikiTemplates(widget.campaignId, refresh: refresh);
    _have.addAll(out.downloadedIds);
    return out;
  }

  @override
  void dispose() {
    _addedTimer?.cancel();
    super.dispose();
  }

  Future<void> _download(CatalogueTemplateOut t, String? indexUrl) async {
    setState(() {
      _busy = t.id;
      _error = null;
    });
    try {
      final got = await ref
          .read(activeClientProvider)!
          .downloadWikiTemplate(widget.campaignId, t.id, indexUrl: indexUrl);
      if (!mounted) return;
      setState(() {
        _have.add(t.id);
        _added = t.id;
      });
      _addedTimer?.cancel();
      _addedTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _added = null);
      });
      widget.onDownloaded(got);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WikiTemplateBrowseOut>(
    future: _load,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                describeError(snap.error!),
                key: const Key('catalogue-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: GrimoireColors.danger),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() {
                  _load = _fetch(true);
                }),
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      }
      final data = snap.data;
      if (data == null) return const Center(child: CircularProgressIndicator());
      if (data.folders.isEmpty) {
        return const Center(
          child: Text(
            'The catalogue has no templates.',
            style: TextStyle(color: GrimoireColors.textMuted),
          ),
        );
      }
      final open = catalogueFolderFor(data.folders, data.campaignSystem);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
          Expanded(
            child: ListView(
              children: [
                for (final f in data.folders)
                  ExpansionTile(
                    key: Key('catalogue-folder-${f.path}'),
                    initiallyExpanded: f.path == open,
                    title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    trailing: Text(
                      '${f.templates.length}',
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                    childrenPadding: const EdgeInsets.only(left: 16, bottom: 6),
                    children: [for (final t in f.templates) _entry(t)],
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _entry(CatalogueTemplateOut t) {
    final sources = catalogueSources(t);
    final busy = _busy != null;
    final label = _busy == t.id
        ? 'Downloading…'
        : _added == t.id
        ? 'Added'
        : _have.contains(t.id)
        ? 'Download again'
        : 'Download';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (t.category.isNotEmpty) _Tag(t.category),
                    ],
                  ),
                  if (t.description.isNotEmpty)
                    Text(
                      t.description,
                      style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                    ),
                  if (t.author.isNotEmpty)
                    Text(
                      'By ${t.author}',
                      style: const TextStyle(fontSize: 11, color: GrimoireColors.textDim),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (sources.length > 1)
              PopupMenuButton<String>(
                key: Key('catalogue-sources-${t.id}'),
                tooltip: 'Choose which catalogue to download ${t.name} from',
                enabled: !busy,
                onSelected: (url) => _download(t, url),
                itemBuilder: (_) => [
                  for (final url in sources)
                    PopupMenuItem(value: url, child: Text('From ${catalogueName(url)}')),
                ],
                icon: const Icon(Icons.more_horiz, size: 18),
              ),
            Semantics(
              label: '$label ${t.name}',
              excludeSemantics: true,
              button: true,
              child: OutlinedButton.icon(
                key: Key('catalogue-download-${t.id}'),
                onPressed: busy ? null : () => _download(t, t.indexUrl),
                icon: Icon(_added == t.id ? Icons.check : Icons.download_outlined, size: 16),
                label: Text(label),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ editor

const _newCategory = '\u0000new';

/// Writes a template or edits one: its name, category and description, the
/// page a template starts (name, icon, visibility) and the page's text.
class _TemplateEditor extends ConsumerStatefulWidget {
  const _TemplateEditor({
    super.key,
    required this.campaignId,
    required this.templateId,
    required this.categories,
    required this.group,
    required this.authorIsGm,
    required this.onSaved,
    required this.onError,
  });

  final String campaignId;
  final String? templateId;

  /// Says what went wrong, above the form; null clears it.
  final ValueChanged<String?> onError;
  final List<String> categories;
  final bool group;
  final bool authorIsGm;
  final Future<void> Function(WikiTemplateDetailOut t, {required bool created}) onSaved;

  @override
  ConsumerState<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends ConsumerState<_TemplateEditor> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _newCategoryName = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _category = '';
  bool _addingCategory = false;
  WikiTemplateDefaults _defaults = const WikiTemplateDefaults();
  late bool _loading = widget.templateId != null;

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    if (widget.templateId != null) _load();
  }

  Future<void> _load() async {
    try {
      final t = await _client.wikiTemplate(widget.campaignId, widget.templateId!);
      if (!mounted) return;
      final d = t.defaults;
      setState(() {
        _name.text = t.name;
        _description.text = t.description;
        _category = t.category;
        _title.text = d.title;
        _body.text = t.body;
        _defaults = WikiTemplateDefaults(
          title: d.title,
          icon: d.icon,
          iconColor: d.iconColor,
          visibility: d.visibility,
          pageType: d.pageType,
        );
        _loading = false;
      });
    } on GrimoireException catch (e) {
      widget.onError(describeError(e));
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _newCategoryName.dispose();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  WikiTemplateDefaults _withDefaults({String? icon, String? iconColor, String? visibility}) =>
      WikiTemplateDefaults(
        title: _title.text,
        icon: icon ?? _defaults.icon,
        iconColor: iconColor ?? _defaults.iconColor,
        visibility: visibility ?? _defaults.visibility,
        pageType: _defaults.pageType,
      );

  Future<void> _pickIcon() async {
    final choice = await pickIcon(context, icon: _defaults.icon, color: _defaults.iconColor);
    if (choice != null) {
      setState(() => _defaults = _withDefaults(icon: choice.icon, iconColor: choice.color));
    }
  }

  /// Saves the template; the dialog reports a refusal.
  Future<void> save() async {
    if (_name.text.trim().isEmpty) {
      widget.onError('Give the template a name.');
      return;
    }
    widget.onError(null);
    final category = _addingCategory ? _newCategoryName.text.trim() : _category;
    final defaults = _withDefaults();
    final id = widget.templateId;
    final saved = id == null
        ? await _client.createWikiTemplate(
            widget.campaignId,
            WikiTemplateInput(
              name: _name.text,
              category: category,
              description: _description.text,
              body: _body.text,
              defaults: defaults,
            ),
          )
        : await _client.updateWikiTemplate(
            widget.campaignId,
            id,
            WikiTemplateUpdate(
              name: _name.text,
              category: category,
              description: _description.text,
              body: _body.text,
              defaults: defaults,
            ),
          );
    await widget.onSaved(saved, created: id == null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    // A category the template already has stays choosable, even one the
    // suggested list lacks.
    final options = {...widget.categories, if (_category.isNotEmpty) _category}.toList();
    return SingleChildScrollView(
      // Room for the first field's floating label.
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('template-name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('template-category'),
            initialValue: _addingCategory ? _newCategory : _category,
            decoration: const InputDecoration(labelText: 'Category (optional)'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Uncategorised')),
              for (final c in options) DropdownMenuItem(value: c, child: Text(c)),
              const DropdownMenuItem(value: _newCategory, child: Text('New category…')),
            ],
            onChanged: (v) => setState(() {
              _addingCategory = v == _newCategory;
              if (!_addingCategory) _category = v ?? '';
            }),
          ),
          if (_addingCategory) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('template-new-category'),
              controller: _newCategoryName,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Name the new category'),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('template-description'),
            controller: _description,
            decoration: const InputDecoration(labelText: 'Description (optional)'),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: GrimoireColors.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'The page it starts',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: GrimoireColors.textDim,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('template-title'),
                  controller: _title,
                  decoration: InputDecoration(
                    labelText: 'Starting page name',
                    hintText: _name.text.trim().isEmpty
                        ? 'Same as the template name'
                        : _name.text.trim(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('template-icon'),
                      onPressed: _pickIcon,
                      icon: CampaignIcon(
                        _defaults.icon,
                        color: _defaults.iconColor,
                        fallback: Icons.description_outlined,
                      ),
                      label: const Text('Page icon'),
                    ),
                    if (widget.group)
                      VisibilityPicker(
                        value: _defaults.visibility,
                        authorIsGm: widget.authorIsGm,
                        onChanged: (v) => setState(() => _defaults = _withDefaults(visibility: v)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('template-body'),
            controller: _body,
            minLines: 10,
            maxLines: null,
            style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Page content',
              alignLabelWithHint: true,
              hintText:
                  'Write the page as you want it to start: headings, tables, and prompts to '
                  'fill in.',
            ),
          ),
        ],
      ),
    );
  }
}

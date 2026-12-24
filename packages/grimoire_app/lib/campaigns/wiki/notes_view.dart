import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../sources/current_user.dart';
import '../../widgets/async_body.dart';
import '../campaign_format.dart';
import '../campaign_providers.dart';
import 'campaign_icons.dart';
import 'wiki_editor.dart';
import 'wiki_history.dart';
import 'wiki_io.dart';
import 'wiki_markdown.dart';
import 'wiki_page.dart';
import 'wiki_providers.dart';
import 'wiki_templates.dart';
import 'wiki_tree.dart';
import 'wiki_visibility.dart';
import '../../widgets/compact.dart';
import '../../app/app_host.dart';

/// A campaign's notes wiki: the page tree beside the open note, read or
/// being written.
class NotesView extends ConsumerStatefulWidget {
  const NotesView({super.key, required this.campaignId, this.initialNote});

  final String campaignId;

  /// The note to open first.
  final String? initialNote;

  @override
  ConsumerState<NotesView> createState() => _NotesViewState();
}

typedef _Creating = ({String parentId, String pageType, NoteDraft? draft, WikiPageFields? start});

class _NotesViewState extends ConsumerState<NotesView> implements WikiTreeActions, NotePageActions {
  late String? _selectedId = widget.initialNote;
  bool _editing = false;
  NoteDraft? _editDraft;
  _Creating? _creating;
  String _query = '';
  bool _mine = false;
  bool _hidden = false;
  Set<String>? _collapsed;
  final _selection = <String>{};
  String? _pendingHeading;
  final _markdownKey = GlobalKey<WikiMarkdownState>();
  final _editorKey = GlobalKey<NoteEditorState>();
  int _editorGeneration = 0;

  CampaignRights? _rights;
  List<WikiPageListItem> _pages = const [];
  WikiPageDetailOut? _open;

  String get _id => widget.campaignId;
  WikiListQuery get _listQuery => (campaignId: _id, mine: _mine, hidden: _hidden);

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  String _draftKey(String? pageId) =>
      noteDraftKey(ref, ref.read(currentUserProvider).value?.id, _id, pageId);

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function() action, {String? pageId}) async {
    try {
      await action();
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    }
    if (mounted) wikiChanged(ref, _id, pageId: pageId);
  }

  Future<bool> _mayLeave() async => await _editorKey.currentState?.mayLeave() ?? true;

  Future<bool> _confirm(String message, String action, {bool danger = false}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: SizedBox(width: 420, child: Text(message)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm'),
              style: danger ? FilledButton.styleFrom(backgroundColor: GrimoireColors.danger) : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  /// Offers back an unsaved edit kept for [pageId] (null: a new note).
  /// Null when there is none or it is thrown away.
  Future<NoteDraft?> _offerDraft(String? pageId, {String? title, String? updatedAt}) async {
    final store = ref.read(noteDraftStoreProvider);
    final key = _draftKey(pageId);
    final draft = await store.read(key);
    if (draft == null || !mounted) return null;
    final outdated = updatedAt != null && draft.updatedAt != null && draft.updatedAt != updatedAt;
    final restore = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('draft-prompt'),
        title: Text(
          pageId == null ? 'You have an unsaved new page.' : 'Unsaved changes to "$title"',
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kept on this ${ref.read(appHostProvider).device} since ${formatDateTime(draft.savedAt)}.',
              ),
              if (outdated) ...[
                const SizedBox(height: 8),
                const Text(
                  'The page has been saved since, so restoring this replaces newer text.',
                  style: TextStyle(color: GrimoireColors.danger),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('draft-discard'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Discard draft'),
          ),
          FilledButton(
            key: const Key('draft-restore'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore draft'),
          ),
        ],
      ),
    );
    if (restore == true) return draft;
    if (restore == false) {
      await store.remove(key);
      ref.invalidate(noteDraftExistsProvider(key));
    }
    return null;
  }

  // ------------------------------------------------------------ the tree

  @override
  Future<void> openNote(String id) async {
    if (id == _selectedId && !_editing && _creating == null) {
      if (_selection.isNotEmpty) setState(_selection.clear);
      return;
    }
    if (!await _mayLeave() || !mounted) return;
    if (_editing || _creating != null) ref.invalidate(noteDraftExistsProvider);
    setState(() {
      _selectedId = id;
      _editing = false;
      _creating = null;
      _selection.clear();
    });
  }

  /// A phone's way back from a page to the list of them.
  Future<void> _backToList() async {
    if (!await _mayLeave() || !mounted) return;
    if (_editing || _creating != null) ref.invalidate(noteDraftExistsProvider);
    setState(() {
      _selectedId = null;
      _editing = false;
      _creating = null;
      _selection.clear();
    });
  }

  @override
  void toggleSelected(String id) => setState(() {
    if (_selection.isEmpty && _selectedId != null) _selection.add(_selectedId!);
    if (!_selection.remove(id)) _selection.add(id);
  });

  @override
  void toggleCollapsed(String id) => setState(() {
    final c = _collapsed ??= {};
    if (!c.remove(id)) c.add(id);
  });

  @override
  Future<void> newNote({
    String parentId = '',
    String pageType = 'note',
    WikiPageFields? start,
  }) async {
    if (!await _mayLeave() || !mounted) return;
    final draft = await _offerDraft(null);
    if (!mounted) return;
    setState(() {
      _editorGeneration++;
      _creating = (
        parentId: draft?.fields.parentId ?? parentId,
        pageType: draft?.pageType ?? pageType,
        draft: draft,
        start: draft == null ? start : null,
      );
      _editing = false;
      _selection.clear();
    });
  }

  @override
  Future<void> moveNote(String id, String? targetId, DropWhere where) async {
    final plan = planMove(_pages, id, targetId, where);
    if (plan == null) return;
    await _run(() async {
      if (plan.parentId != null) {
        await _client.updateWikiPage(_id, id, WikiPageUpdate(parentId: plan.parentId));
      }
      await _client.reorderWikiPages(_id, plan.order);
    }, pageId: id);
  }

  @override
  Future<void> moveBy(WikiPageListItem page, int step) async {
    final ids = {for (final p in _pages) p.id};
    final sibs = orderedSiblings(_pages, treeParent(page, ids));
    final at = sibs.indexWhere((p) => p.id == page.id);
    if (at == -1 || at + step < 0 || at + step >= sibs.length) return;
    await moveNote(page.id, sibs[at + step].id, step < 0 ? DropWhere.before : DropWhere.after);
  }

  Future<void> _setIcon(String pageId, String? icon, String? color) async {
    final choice = await pickIcon(context, icon: icon, color: color);
    if (choice == null) return;
    await _run(
      () => _client.updateWikiPage(
        _id,
        pageId,
        WikiPageUpdate(icon: choice.icon, iconColor: choice.color),
      ),
      pageId: pageId,
    );
  }

  @override
  Future<void> changeIcon(WikiPageListItem page) => _setIcon(page.id, page.icon, page.iconColor);

  @override
  Future<void> changeVisibility(WikiPageListItem page, String level) =>
      _setVisibility(page.id, level);

  Future<void> _setVisibility(String pageId, String level) => _run(
    () => _client.updateWikiPage(
      _id,
      pageId,
      WikiPageUpdate(
        visibility: level,
        sharedUserIds: level == 'members' ? null : const [],
        sharedWriteUserIds: level == 'members' ? null : const [],
      ),
    ),
    pageId: pageId,
  );

  @override
  Future<void> toggleHidden(WikiPageListItem page) => _toggleHidden(page.id, page.isHidden);

  Future<void> _toggleHidden(String pageId, bool hidden) async {
    await _run(
      () => hidden ? _client.unhideWikiPage(_id, pageId) : _client.hideWikiPage(_id, pageId),
      pageId: pageId,
    );
    // A note put away leaves the screen, unless hidden notes are being shown.
    if (!hidden && !_hidden && mounted && _selectedId == pageId) {
      setState(() => _selectedId = null);
    }
  }

  Future<void> _bulkDelete() async {
    final plan = bulkPlan(_pages, _selection, shared: _rights?.isGroup ?? false);
    if (plan.delete.isEmpty && plan.hide.isEmpty) return;
    String count(int n, String one, String many) => n == 1 ? one : many.replaceAll('{n}', '$n');
    final lines = [
      if (plan.delete.isNotEmpty)
        count(plan.delete.length, 'Delete 1 note you created.', 'Delete {n} notes you created.'),
      if (plan.hide.isNotEmpty)
        count(
          plan.hide.length,
          'Hide 1 note you cannot delete.',
          'Hide {n} notes you cannot delete.',
        ),
      if (plan.hiddenChildren > 0)
        count(
          plan.hiddenChildren,
          'This also hides 1 child note.',
          'This also hides {n} child notes.',
        ),
      if (plan.delete.isNotEmpty)
        'Deleted notes go to the trash, where they can be restored for 30 days.',
    ];
    final action = plan.delete.isEmpty
        ? 'Hide'
        : plan.hide.isEmpty
        ? 'Delete'
        : 'Delete and hide';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('bulk-dialog'),
        title: const Text('Delete notes?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final l in lines) Text(l)],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = <String>{};
    try {
      for (final p in plan.delete) {
        await _client.deleteWikiPage(_id, p.id);
        done.add(p.id);
      }
      for (final p in plan.hide) {
        await _client.hideWikiPage(_id, p.id);
        done.add(p.id);
      }
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    }
    if (!mounted) return;
    setState(() {
      if (done.contains(_selectedId)) _selectedId = null;
      _selection.removeAll(done);
      if (_selection.length <= 1) _selection.clear();
    });
    wikiChanged(ref, _id);
  }

  Future<void> _import() => showDialog<void>(
    context: context,
    builder: (_) => WikiImportDialog(campaignId: _id),
  );

  /// Picks a template, then opens a new page that starts from it.
  Future<void> _templates(CampaignRights rights) async {
    final start = await showDialog<TemplateStart>(
      context: context,
      builder: (_) => WikiTemplatesDialog(rights: rights),
    );
    if (start != null && mounted) await newNote(pageType: start.pageType, start: start.fields);
  }

  // ------------------------------------------------------------ the page

  @override
  Future<void> editNote() async {
    final page = _open;
    if (page == null) return;
    final draft = await _offerDraft(page.id, title: page.title, updatedAt: page.updatedAt);
    if (!mounted) return;
    setState(() {
      _editorGeneration++;
      _editDraft = draft;
      _editing = true;
    });
  }

  @override
  Future<void> showHistory() async {
    final page = _open;
    if (page == null) return;
    await showDialog<bool>(
      context: context,
      builder: (_) => WikiHistoryDialog(campaignId: _id, page: page),
    );
  }

  @override
  Future<void> deleteNote() async {
    final page = _open;
    if (page == null) return;
    if (!await _confirm(
      'Move "${page.title}" to the trash? It can be restored for 30 days.',
      'Delete',
      danger: true,
    )) {
      return;
    }
    try {
      await _client.deleteWikiPage(_id, page.id);
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
      return;
    }
    if (!mounted) return;
    setState(() => _selectedId = null);
    wikiChanged(ref, _id);
  }

  @override
  void toggleHiddenNote() {
    final page = _open;
    if (page != null) _toggleHidden(page.id, page.isHidden);
  }

  @override
  void changeNoteIcon() {
    final page = _open;
    if (page != null) _setIcon(page.id, page.icon, page.iconColor);
  }

  @override
  void changeNoteVisibility(String level) {
    final page = _open;
    if (page != null && level != page.visibility) _setVisibility(page.id, level);
  }

  @override
  Future<void> changeNoteShares() async {
    final page = _open;
    final rights = _rights;
    if (page == null || rights == null) return;
    final members = [
      for (final m in rights.campaign.members)
        if (m.status == 'accepted' && m.userId != page.createdById) m,
    ];
    final next = await editShares(
      context,
      members: members,
      read: {...page.sharedUserIds},
      write: {...page.sharedWriteUserIds},
    );
    if (next == null) return;
    await _run(
      () => _client.updateWikiPage(
        _id,
        page.id,
        WikiPageUpdate(sharedUserIds: [...next.read], sharedWriteUserIds: [...next.write]),
      ),
      pageId: page.id,
    );
  }

  @override
  void openLink(WikiPageListItem? page, String? heading) {
    if (page == null) {
      wikiChanged(ref, _id);
      _tell("That page doesn't exist yet. It is made when the note linking to it is saved.");
      return;
    }
    _pendingHeading = heading;
    openNote(page.id);
  }

  // ---------------------------------------------------------- the editor

  void _closeEditor(String? openId) {
    setState(() {
      _editing = false;
      _creating = null;
      _editDraft = null;
      if (openId != null) _selectedId = openId;
    });
    wikiChanged(ref, _id, pageId: openId);
  }

  Widget _editor(CampaignRights rights, WikiPageDetailOut? page) => NoteEditor(
    key: _editorKey,
    rights: rights,
    pages: _pages,
    page: page,
    parentId: _creating?.parentId ?? '',
    pageType: _creating?.pageType ?? 'note',
    draft: page == null ? _creating?.draft : _editDraft,
    start: page == null ? _creating?.start : null,
    draftKey: _draftKey,
    onSaved: _closeEditor,
    onStored: (id, {required created}) {
      // The open editor keeps the note; only the lists learn of it.
      ref.invalidate(wikiPagesProvider);
      ref.invalidate(wikiTitlesProvider(_id));
      if (created) setState(() => _selectedId = id);
    },
    onCancel: (deletedId) {
      if (deletedId != null && deletedId == _selectedId) _selectedId = null;
      _closeEditor(null);
    },
  );

  // -------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final campaign = ref.watch(campaignProvider(_id));
    final me = ref.watch(currentUserProvider);
    return AsyncBody(
      value: campaign,
      onRetry: () => ref.invalidate(campaignProvider(_id)),
      data: (c) {
        if (me.isLoading && !me.hasValue) return const Center(child: CircularProgressIndicator());
        final user = me.value;
        final rights = CampaignRights(
          c,
          userId: user?.id,
          role: user?.role,
          campaignAccess: user?.campaignAccess,
        );
        _rights = rights;
        final compact = isCompact(context);
        // Several picked at once are acted on from the list.
        final open = (_creating != null || _selectedId != null) && _selection.isEmpty;
        final toList = compact && open;
        return PopScope(
          // The system's Back closes the open page before it leaves the notes.
          canPop: !toList,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _backToList();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    Flexible(
                      child: TextButton.icon(
                        key: const Key('notes-back'),
                        onPressed: toList
                            ? _backToList
                            : () => context.go('/campaigns/${Uri.encodeComponent(_id)}'),
                        icon: const Icon(Icons.chevron_left, size: 18),
                        label: Text(toList ? 'All pages' : c.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!toList) Text('Notes', style: Theme.of(context).textTheme.titleLarge),
                    if (rights.readOnlyNotice != null) ...[
                      const SizedBox(width: 16),
                      Flexible(
                        child: Text(
                          rights.readOnlyNotice!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: GrimoireColors.textMuted, fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListAndDetail(
                  listWidth: 290,
                  list: _sidebar(rights),
                  detail: _main(rights),
                  open: open,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sidebar(CampaignRights rights) {
    final pages = ref.watch(wikiPagesProvider(_listQuery));
    if (pages.hasValue) {
      _pages = pages.requireValue;
      _collapsed ??= defaultCollapsed(_pages, _selectedId);
    }
    final plan = _selection.isEmpty ? null : bulkPlan(_pages, _selection, shared: rights.isGroup);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rights.canWriteNotes) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('wiki-new'),
                    onPressed: () => newNote(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New page'),
                  ),
                ),
                const SizedBox(width: 6),
                // A page built around a map, with pins that open other pages.
                IconButton.outlined(
                  key: const Key('wiki-new-map'),
                  tooltip: 'New map page',
                  onPressed: () => newNote(pageType: 'map'),
                  icon: const Icon(Icons.map_outlined, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: const Key('wiki-search'),
            decoration: const InputDecoration(
              hintText: 'Search pages…',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          if (rights.isGroup) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                FilterChip(
                  key: const Key('wiki-filter-mine'),
                  tooltip: 'Show only notes you created',
                  label: const Text('My notes'),
                  selected: _mine,
                  onSelected: (v) => setState(() => _mine = v),
                ),
                FilterChip(
                  key: const Key('wiki-filter-hidden'),
                  tooltip: 'Show notes you have hidden',
                  label: const Text('Hidden'),
                  selected: _hidden,
                  onSelected: (v) => setState(() => _hidden = v),
                ),
              ],
            ),
          ],
          if (plan != null) ...[
            const SizedBox(height: 8),
            Text(
              _selection.length == 1 ? '1 note selected' : '${_selection.length} notes selected',
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
            ),
            Wrap(
              spacing: 4,
              children: [
                if (plan.delete.isNotEmpty || plan.hide.isNotEmpty)
                  TextButton(
                    key: const Key('wiki-bulk'),
                    onPressed: _bulkDelete,
                    child: const Text(
                      'Delete selected',
                      style: TextStyle(color: GrimoireColors.danger),
                    ),
                  ),
                TextButton(
                  key: const Key('wiki-bulk-clear'),
                  onPressed: () => setState(_selection.clear),
                  child: const Text('Clear selection'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: AsyncBody(
              value: pages,
              onRetry: () => ref.invalidate(wikiPagesProvider(_listQuery)),
              data: (list) => WikiTree(
                pages: list,
                actions: this,
                rights: rights,
                query: _query,
                selectedId: _creating == null ? _selectedId : null,
                selection: _selection,
                collapsed: _collapsed ?? const {},
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 4),
          // Export is every member's, archived campaigns included; import and
          // templates write pages, so they are the GM's while it's open.
          Wrap(
            spacing: 2,
            children: [
              WikiExportButton(campaignId: _id, campaignName: rights.campaign.name),
              if (rights.canManage && !rights.isArchived) ...[
                TextButton.icon(
                  key: const Key('wiki-import'),
                  onPressed: _selection.isEmpty ? _import : null,
                  icon: const Icon(Icons.upload_outlined, size: 16),
                  label: const Text('Import'),
                ),
                TextButton.icon(
                  key: const Key('wiki-templates'),
                  onPressed: () => _templates(rights),
                  icon: const Icon(Icons.dashboard_customize_outlined, size: 16),
                  label: const Text('Templates'),
                ),
              ],
              TextButton.icon(
                key: const Key('wiki-trash'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => WikiTrashDialog(campaignId: _id),
                ),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Trash'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _main(CampaignRights rights) {
    if (_creating != null) {
      return KeyedSubtree(key: ValueKey('create-$_editorGeneration'), child: _editor(rights, null));
    }
    final id = _selectedId;
    if (id == null) {
      _open = null;
      return const Center(
        child: Text(
          'Select a page, or create a new one.',
          style: TextStyle(color: GrimoireColors.textMuted),
        ),
      );
    }
    final key = (campaignId: _id, pageId: id);
    final page = ref.watch(wikiPageProvider(key));
    return AsyncBody(
      value: page,
      onRetry: () => ref.invalidate(wikiPageProvider(key)),
      data: (p) {
        _open = p;
        if (_editing) {
          return KeyedSubtree(
            key: ValueKey('edit-${p.id}-$_editorGeneration'),
            child: _editor(rights, p),
          );
        }
        final heading = _pendingHeading;
        if (heading != null) {
          _pendingHeading = null;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _markdownKey.currentState?.scrollToHeading(heading),
          );
        }
        final draft = ref.watch(noteDraftExistsProvider(_draftKey(p.id))).value ?? false;
        return NotePage(
          key: ValueKey('page-${p.id}'),
          rights: rights,
          page: p,
          pages: _pages,
          actions: this,
          markdownKey: _markdownKey,
          hasDraft: draft,
        );
      },
    );
  }
}

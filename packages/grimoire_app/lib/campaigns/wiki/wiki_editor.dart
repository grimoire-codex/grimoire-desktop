import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../widgets/shortcut.dart';
import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import '../../widgets/pick_image.dart';
import '../campaign_providers.dart';
import '../resource_actions.dart';
import 'campaign_icons.dart';
import 'map_picker.dart';
import 'wiki_map.dart';
import 'wiki_markdown.dart';
import 'wiki_providers.dart';
import 'wiki_visibility.dart';
import '../../app/app_host.dart';

/// How long typing pauses before a note only its author sees is saved.
const autosaveDelay = Duration(seconds: 2);

/// How long a failed autosave waits before trying again.
const autosaveRetry = Duration(seconds: 15);

/// Where saving stands. `conflict`: the text was changed somewhere else;
/// `shared`: the note was opened up to other people somewhere else. Both stop
/// autosave and leave the rest to Save.
enum SaveState { idle, saving, saved, failed, conflict, shared }

/// The editor open now, asked before the notes screen is left.
Future<bool> Function()? activeNoteEditorGuard;

/// Writes or edits a note: its title, icon, place in the tree, who sees it,
/// and its markdown beside a live preview.
///
/// A note nobody else can see is saved a couple of seconds after typing
/// stops. One other people read waits for Save, since saving shows it to
/// them; until then the edit is kept as a draft on this computer.
class NoteEditor extends ConsumerStatefulWidget {
  const NoteEditor({
    super.key,
    required this.rights,
    required this.pages,
    this.page,
    this.parentId = '',
    this.pageType = 'note',
    this.draft,
    this.start,
    required this.draftKey,
    required this.onSaved,
    required this.onStored,
    required this.onCancel,
  });

  final CampaignRights rights;
  final List<WikiPageListItem> pages;

  /// The note being edited; null for a new one.
  final WikiPageDetailOut? page;
  final String parentId;
  final String pageType;

  /// An unsaved edit to start from.
  final NoteDraft? draft;

  /// What a new note starts as, such as a template's text. Unlike [draft] it
  /// counts as unchanged: nothing is saved until it is edited or Save is pressed.
  final WikiPageFields? start;

  /// Where a draft of this note is kept, by note id (null for a new note).
  final String Function(String? pageId) draftKey;

  /// Saved with Save: the editor closes on it.
  final void Function(String id) onSaved;

  /// Saved while the editor stays open: an autosave, or Cmd+S. [created]
  /// when it made the note.
  final void Function(String id, {required bool created}) onStored;

  /// Closed without saving. [deletedId] names a note autosaved and then
  /// taken back.
  final void Function(String? deletedId) onCancel;

  @override
  ConsumerState<NoteEditor> createState() => NoteEditorState();
}

typedef _Stored = ({String? id, WikiPageFields fields, String? updatedAt});

class NoteEditorState extends ConsumerState<NoteEditor> {
  late final WikiPageFields _opened = widget.page == null
      ? widget.start ?? WikiPageFields(parentId: widget.parentId)
      : WikiPageFields.of(widget.page!);
  late WikiPageFields _fields = widget.draft?.fields ?? _opened;
  late _Stored _stored = (id: widget.page?.id, fields: _opened, updatedAt: widget.page?.updatedAt);

  /// Where Cancel goes back to: the note as it was opened or last saved with
  /// Save. Set in [initState], before any save can move [_stored] on.
  late _Stored _discardTo;

  late final _title = TextEditingController(text: _fields.title);
  late final _body = TextEditingController(text: _fields.body);
  final _titleFocus = FocusNode();
  late final _bodyFocus = FocusNode(onKeyEvent: _onBodyKey);
  final _bodyKey = GlobalKey();
  final _overlay = OverlayPortalController();

  SaveState _state = SaveState.idle;
  String? _error;
  bool _titling = false;
  bool _preview = true;
  bool _discarded = false;
  WikiPageFields? _failedOn;
  Timer? _autosave;
  Timer? _draftTimer;
  bool _wroteDraft = false;
  Future<void> _queue = Future.value();

  ({String query, int start, int end})? _suggest;
  int _suggestIndex = 0;

  String get _campaignId => widget.rights.campaign.id;
  bool get _isNew => _stored.id == null;
  bool get _group => widget.rights.isGroup;

  String? get _listedVisibility =>
      widget.pages.where((p) => p.id == _stored.id).firstOrNull?.visibility;

  bool get _isPrivate =>
      !_group ||
      _isNew ||
      (_stored.fields.visibility == 'gm' && (_listedVisibility ?? 'gm') == 'gm');

  bool get _titleOk => isLinkableTitle(_fields.title);
  bool get _contentDirty => contentChanged(_fields, _stored.fields);
  bool get dirty => _contentDirty || settingsChanged(_fields, _stored.fields);
  bool get _hasContent =>
      !_isNew || _fields.title.trim().isNotEmpty || _fields.body.trim().isNotEmpty;
  bool get _stopped => _state == SaveState.conflict || _state == SaveState.shared;
  bool get _canAutosave => _isPrivate && _contentDirty && _hasContent && !_stopped && _titleOk;

  /// Whether what is unsaved now will be saved without pressing Save.
  bool get _savesItself =>
      _canAutosave && !settingsChanged(_fields, _stored.fields) && _state != SaveState.failed;

  /// Whether Cancel would lose anything, saved or not.
  bool get _changed => dirty || contentChanged(_stored.fields, _discardTo.fields);

  @override
  void initState() {
    super.initState();
    _discardTo = _stored;
    _title.addListener(_onTitle);
    _body.addListener(_onBody);
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus && _titling) {
        setState(() => _titling = false);
        _schedule();
      }
    });
    activeNoteEditorGuard = mayLeave;
    if (widget.draft != null) WidgetsBinding.instance.addPostFrameCallback((_) => _changedFields());
  }

  @override
  void dispose() {
    if (activeNoteEditorGuard == mayLeave) activeNoteEditorGuard = null;
    _autosave?.cancel();
    _draftTimer?.cancel();
    // Leaving with text that saves itself: save it on the way out.
    if (_canAutosave && !_discarded) unawaited(_store(auto: true).catchError((_) => null));
    _title.dispose();
    _body.dispose();
    _titleFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _onTitle() {
    if (_title.text == _fields.title) return;
    _titling = true;
    _set(_fields.copyWith(title: _title.text));
  }

  void _onBody() {
    if (_body.text != _fields.body) _set(_fields.copyWith(body: _body.text));
    _refreshSuggest();
  }

  void _set(WikiPageFields f) {
    setState(() => _fields = f);
    _changedFields();
  }

  void _changedFields() {
    _schedule();
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), _keepDraft);
  }

  void _schedule() {
    _autosave?.cancel();
    if (!_canAutosave || _titling || _state == SaveState.saving) return;
    final delay = _state == SaveState.failed && identical(_failedOn, _fields)
        ? autosaveRetry
        : autosaveDelay;
    _autosave = Timer(delay, () => unawaited(_store(auto: true).catchError((_) => null)));
  }

  Future<void> _keepDraft() async {
    final store = ref.read(noteDraftStoreProvider);
    final key = widget.draftKey(_stored.id);
    if (dirty) {
      _wroteDraft = true;
      await store.write(
        key,
        NoteDraft(
          fields: _fields,
          pageType: widget.page?.pageType ?? widget.pageType,
          savedAt: DateTime.now(),
          updatedAt: _stored.updatedAt,
        ),
      );
    } else if (_wroteDraft) {
      _wroteDraft = false;
      await store.remove(key);
    }
  }

  /// Saves the note, in turn with any save already under way. An autosave
  /// that finds nothing to do, or no longer may, does nothing.
  Future<String?> _store({required bool auto}) {
    final run = _queue.then((_) => _storeNow(auto: auto));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<String?> _storeNow({required bool auto}) async {
    final now = _fields;
    final before = _stored;
    if (auto && (_discarded || !_canAutosave || !contentChanged(now, before.fields))) return null;
    if (mounted) setState(() => _state = SaveState.saving);
    final client = ref.read(activeClientProvider)!;
    final pageType = widget.page?.pageType ?? widget.pageType;
    try {
      final WikiPageSummaryOut result;
      if (before.id == null) {
        result = await client.createWikiPage(
          _campaignId,
          createPayload(now, pageType: pageType, autosave: auto),
        );
      } else {
        result = await client.updateWikiPage(
          _campaignId,
          before.id!,
          auto ? autosavePayload(now, before.fields) : savePayload(now, before.fields),
        );
      }
      var saved = now;
      if (auto) {
        saved = before.fields.copyWith(
          title: now.title,
          body: now.body,
          icon: now.icon,
          iconColor: now.iconColor,
          map: now.map,
        );
        if (before.id == null) {
          saved = saved.copyWith(
            parentId: now.parentId,
            visibility: _group ? 'gm' : now.visibility,
          );
        }
      }
      final next = (id: result.id, fields: saved, updatedAt: result.updatedAt);
      _stored = next;
      if (!auto) _discardTo = next;
      final store = ref.read(noteDraftStoreProvider);
      if (!contentChanged(_fields, saved) && !settingsChanged(_fields, saved)) {
        await store.remove(widget.draftKey(result.id));
        _wroteDraft = false;
      }
      if (before.id == null) await store.remove(widget.draftKey(null));
      if (mounted) {
        setState(() {
          _error = null;
          _state = SaveState.saved;
        });
        widget.onStored(result.id, created: before.id == null);
        _schedule();
      }
      return result.id;
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          if (auto && e.statusCode == 412) {
            _state = SaveState.conflict;
          } else if (auto && e.statusCode == 409) {
            _state = SaveState.shared;
          } else {
            _failedOn = now;
            _state = SaveState.failed;
            _error = describeError(e);
          }
        });
        _schedule();
      }
      rethrow;
    }
  }

  /// Save: closes the editor on success unless [close] is false (Cmd+S).
  Future<void> save({bool close = true}) async {
    if (!_titleOk) return;
    _autosave?.cancel();
    String? id;
    try {
      id = await _store(auto: false);
    } on GrimoireException {
      return;
    }
    if (id != null && close && mounted) widget.onSaved(id);
  }

  Future<bool> _confirm(String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  /// Whether the editor may close for something else: asks when there is
  /// unsaved text that won't save itself.
  Future<bool> mayLeave() async {
    if (!dirty || _savesItself) return true;
    final ok = await _confirm(
      'Leave without saving? A draft is kept on this ${ref.read(appHostProvider).device}.',
      'Leave',
    );
    if (ok) {
      _draftTimer?.cancel();
      await _keepDraft();
    }
    return ok;
  }

  /// Cancel: puts the note back as it was before this edit, autosaves included.
  Future<void> cancel() async {
    if (_changed &&
        !await _confirm(
          'Discard this edit? Anything saved automatically since you started is undone too.',
          'Discard',
        )) {
      return;
    }
    _discarded = true;
    _autosave?.cancel();
    _draftTimer?.cancel();
    await _queue;
    final now = _stored;
    final back = _discardTo;
    final client = ref.read(activeClientProvider)!;
    try {
      if (now.id != null && back.id == null) {
        await client.deleteWikiPage(_campaignId, now.id!);
      } else if (now.id != null && contentChanged(now.fields, back.fields)) {
        await client.updateWikiPage(
          _campaignId,
          now.id!,
          WikiPageUpdate(
            title: back.fields.title,
            body: back.fields.body,
            icon: back.fields.icon,
            iconColor: back.fields.iconColor,
            baseBody: now.fields.body,
          ),
        );
      }
    } on GrimoireException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 412) {
        _discarded = false;
        if (mounted) setState(() => _error = describeError(e));
        return;
      }
    }
    final store = ref.read(noteDraftStoreProvider);
    await store.remove(widget.draftKey(null));
    await store.remove(widget.draftKey(now.id));
    if (mounted) widget.onCancel(now.id != null && back.id == null ? now.id : null);
  }

  // ------------------------------------------------------------ the text

  void _replace(int start, int end, String text, {int? caret}) {
    final value = _body.value;
    final next = value.text.replaceRange(start, end, text);
    _body.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: caret ?? start + text.length),
    );
    _bodyFocus.requestFocus();
  }

  ({int start, int end}) get _selection {
    final s = _body.selection;
    if (!s.isValid) return (start: _body.text.length, end: _body.text.length);
    return (start: s.start, end: s.end);
  }

  void _wrap(String before, String after) {
    final sel = _selection;
    final selected = _body.text.substring(sel.start, sel.end);
    _replace(
      sel.start,
      sel.end,
      '$before$selected$after',
      caret: sel.start + before.length + selected.length,
    );
  }

  void _insert(String text) {
    final sel = _selection;
    _replace(sel.start, sel.end, text);
  }

  void _prefixLines(String marker) {
    final text = _body.text;
    final sel = _selection;
    final lineStart = sel.start == 0 ? 0 : text.lastIndexOf('\n', sel.start - 1) + 1;
    var lineEnd = text.indexOf('\n', sel.end);
    if (lineEnd == -1) lineEnd = text.length;
    final lines = text.substring(lineStart, lineEnd).split('\n');
    final marked = lines.every((l) => l.startsWith(marker));
    final next = lines.map((l) => marked ? l.substring(marker.length) : '$marker$l').join('\n');
    _body.value = TextEditingValue(
      text: text.replaceRange(lineStart, lineEnd, next),
      selection: TextSelection(baseOffset: lineStart, extentOffset: lineStart + next.length),
    );
    _bodyFocus.requestFocus();
  }

  // ------------------------------------------------------ link suggestions

  LinkSuggestions? _suggestions;
  List<WikiPageTitleOut>? _titlesFor;

  List<LinkSuggestion> get _matches {
    final s = _suggest;
    if (s == null) return const [];
    final titles = ref.read(wikiTitlesProvider(_campaignId)).value ?? const [];
    if (!identical(titles, _titlesFor)) {
      _titlesFor = titles;
      _suggestions = LinkSuggestions(titles);
    }
    return _suggestions!.search(s.query);
  }

  void _refreshSuggest() {
    final sel = _body.selection;
    final next = sel.isValid && sel.isCollapsed
        ? activeLinkQuery(_body.text, sel.baseOffset)
        : null;
    if (next?.query != _suggest?.query || next?.start != _suggest?.start) {
      setState(() {
        _suggest = next;
        _suggestIndex = 0;
      });
    }
  }

  void _accept(LinkSuggestion match) {
    final s = _suggest;
    if (s == null) return;
    final text = _body.text;
    final rest = text.substring(s.end);
    final closed = rest.startsWith(']]');
    final insert = '[[${match.target}]]';
    setState(() => _suggest = null);
    _replace(s.start, closed ? s.end + 2 : s.end, insert);
  }

  KeyEventResult _onBodyKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final matches = _matches;
    if (_suggest == null || matches.isEmpty) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _suggest = null);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _suggestIndex = (_suggestIndex + 1) % matches.length);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _suggestIndex = (_suggestIndex - 1 + matches.length) % matches.length);
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.tab) {
      _accept(matches[_suggestIndex.clamp(0, matches.length - 1)]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// The caret's line where the open `[[` sits, in global coordinates.
  Rect? _suggestAt() {
    final s = _suggest;
    final field = _bodyKey.currentContext?.findRenderObject();
    if (s == null || field == null) return null;
    RenderEditable? editable;
    void find(RenderObject o) {
      if (editable != null) return;
      if (o is RenderEditable) {
        editable = o;
        return;
      }
      o.visitChildren(find);
    }

    find(field);
    final e = editable;
    if (e == null || !e.attached) return null;
    // The caret's rect leaves out how far the text has been scrolled; and a
    // `[[` scrolled out of sight is pinned to the edge it went past.
    var caret = e
        .getLocalRectForCaret(TextPosition(offset: s.start))
        .shift(Offset(0, -e.offset.pixels));
    final top = caret.top.clamp(0.0, (e.size.height - caret.height).clamp(0.0, double.infinity));
    caret = Offset(caret.left, top) & caret.size;
    return e.localToGlobal(caret.topLeft) & caret.size;
  }

  /// The suggestions under the caret, or above it when there is no room below.
  Widget _suggestionsOverlay(BuildContext context) {
    final matches = _matches;
    final caret = _suggestAt();
    final overlay = Overlay.of(context, rootOverlay: true).context.findRenderObject() as RenderBox?;
    if (matches.isEmpty || caret == null || overlay == null) return const SizedBox.shrink();
    final at = Rect.fromPoints(
      overlay.globalToLocal(caret.topLeft),
      overlay.globalToLocal(caret.bottomRight),
    );
    final size = overlay.size;
    final left = at.left.clamp(8.0, (size.width - 368).clamp(8.0, double.infinity));
    final list = _Suggestions(matches: matches, active: _suggestIndex, onAccept: _accept);
    return size.height - at.bottom > 280
        ? Positioned(left: left, top: at.bottom + 4, child: list)
        : Positioned(left: left, bottom: size.height - at.top + 4, child: list);
  }

  // ------------------------------------------------------------- embeds

  Future<void> _embed() async {
    final token = await showDialog<String>(
      context: context,
      builder: (_) => _EmbedPicker(rights: widget.rights),
    );
    if (token != null) _insert(token);
  }

  // ------------------------------------------------------------- layout

  String? get _status {
    if (!_titleOk) return null;
    return switch (_state) {
      SaveState.saving => 'Saving…',
      SaveState.failed => 'Not saved',
      SaveState.conflict =>
        'This note was changed somewhere else. Save to replace that version with yours.',
      SaveState.shared => 'Other people can see this note now. Save to show them your changes.',
      _ when dirty && !_savesItself =>
        'Draft kept on this ${ref.read(appHostProvider).device}. Save to update the note.',
      _ when dirty => 'Unsaved changes',
      SaveState.saved => 'Saved',
      _ => null,
    };
  }

  List<WikiPageListItem> get _parentOptions {
    final excluded = _stored.id == null ? <String>{} : descendantIds(_stored.id!, widget.pages);
    return [
      for (final p in widget.pages)
        if (!excluded.contains(p.id)) p,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  bool get _canClassify => _group && (widget.page == null || widget.page!.canClassify);

  @override
  Widget build(BuildContext context) {
    // Loaded with the editor, so suggestions are ready by the first `[[`.
    ref.watch(wikiTitlesProvider(_campaignId));
    final members = [
      for (final m in widget.rights.campaign.members)
        if (m.status == 'accepted' &&
            m.userId != (widget.page?.createdById ?? widget.rights.userId))
          m,
    ];
    final mapPage = (widget.page?.pageType ?? widget.pageType) == 'map';
    return CallbackShortcuts(
      bindings: {
        shortcut(LogicalKeyboardKey.keyS): () => save(close: false),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () => save(close: false),
      },
      child: Padding(
        key: const Key('note-editor'),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('editor-icon'),
                  tooltip: 'Icon',
                  onPressed: () async {
                    final choice = await pickIcon(
                      context,
                      icon: _fields.icon,
                      color: _fields.iconColor,
                    );
                    if (choice != null) {
                      _set(_fields.copyWith(icon: choice.icon, iconColor: choice.color));
                    }
                  },
                  icon: CampaignIcon(
                    _fields.icon,
                    color: _fields.iconColor,
                    fallback: mapPage ? Icons.map_outlined : Icons.description_outlined,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: const Key('editor-title'),
                    controller: _title,
                    focusNode: _titleFocus,
                    autofocus: widget.page == null,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      hintText: 'Page title',
                      errorText: _titleOk
                          ? null
                          : "A page title can't contain |, [, ] or a line break",
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ParentPicker(
                  value: _fields.parentId,
                  options: _parentOptions,
                  onChanged: (id) => _set(_fields.copyWith(parentId: id)),
                ),
                if (_canClassify)
                  VisibilityPicker(
                    value: _fields.visibility,
                    authorIsGm: widget.page == null
                        ? widget.rights.isOwner
                        : widget.page!.createdById == widget.rights.campaign.ownerId,
                    onChanged: (v) => _set(_fields.copyWith(visibility: v)),
                  ),
              ],
            ),
            if (_canClassify && _fields.visibility == 'members') ...[
              const SizedBox(height: 10),
              ShareTable(
                members: members,
                read: _fields.sharedIds,
                write: _fields.writeIds,
                onChanged: (read, write) =>
                    _set(_fields.copyWith(sharedIds: read, writeIds: write)),
              ),
            ],
            if (mapPage) ..._mapPart(),
            const SizedBox(height: 10),
            _toolbar(),
            const SizedBox(height: 8),
            Expanded(child: _editorAndPreview()),
            const SizedBox(height: 10),
            _footer(),
          ],
        ),
      ),
    );
  }

  /// A new map page picks its map here; an existing one replaces it from the
  /// page, where its pins are. Either way the map shows above the text, so
  /// its description is written looking at it.
  List<Widget> _mapPart() {
    final choice = _fields.map;
    final shown = choice?.asMap ?? widget.page?.map;
    return [
      if (widget.page == null) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.map_outlined, size: 16, color: GrimoireColors.textMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                choice?.name ?? 'No map chosen yet',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: choice == null ? GrimoireColors.textMuted : null),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              key: const Key('editor-map'),
              onPressed: () async {
                final picked = await pickMap(
                  context,
                  widget.rights,
                  pageVisibility: _fields.visibility,
                );
                if (picked != null) _set(_fields.copyWith(map: picked));
              },
              child: Text(choice == null ? 'Choose map' : 'Replace map'),
            ),
          ],
        ),
      ],
      if (shown != null && shown.id != null) ...[
        const SizedBox(height: 10),
        MapPreview(campaignId: _campaignId, map: shown),
      ],
    ];
  }

  Widget _toolbar() {
    Widget tool(String key, IconData icon, String tip, VoidCallback onTap) => IconButton(
      key: Key('tool-$key'),
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(icon, size: 18),
    );
    return Row(
      children: [
        tool('bold', Icons.format_bold, 'Bold', () => _wrap('**', '**')),
        tool('italic', Icons.format_italic, 'Italic', () => _wrap('*', '*')),
        tool('strike', Icons.format_strikethrough, 'Strikethrough', () => _wrap('~~', '~~')),
        tool('heading', Icons.title, 'Heading', () => _prefixLines('## ')),
        tool('list', Icons.format_list_bulleted, 'Bullet list', () => _prefixLines('- ')),
        tool('quote', Icons.format_quote, 'Quote', () => _prefixLines('> ')),
        const SizedBox(width: 8),
        tool('link', Icons.link, 'Link page', () => _wrap('[[', ']]')),
        tool('embed', Icons.add_photo_alternate_outlined, 'Embed content', _embed),
        if (widget.rights.isOwner && _group)
          tool(
            'secret',
            Icons.visibility_off_outlined,
            'GM secret: wrap text in || || so only you (the GM) can see it; players never receive it.',
            () => _wrap('||', '||'),
          ),
        const Spacer(),
        FilterChip(
          key: const Key('tool-preview'),
          label: const Text('Preview'),
          selected: _preview,
          onSelected: (v) => setState(() => _preview = v),
        ),
      ],
    );
  }

  Widget _editorAndPreview() {
    // The suggestions float above everything, so nothing below the text
    // area covers them.
    final open = _matches.isNotEmpty;
    if (open != _overlay.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _matches.isNotEmpty ? _overlay.show() : _overlay.hide();
      });
    }
    final editor = OverlayPortal(
      controller: _overlay,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: _suggestionsOverlay,
      child: TextField(
        key: _bodyKey,
        controller: _body,
        focusNode: _bodyFocus,
        expands: true,
        maxLines: null,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(
          fontFamily: 'Menlo',
          fontFamilyFallback: ['Courier New', 'monospace'],
          fontSize: 13,
          height: 1.5,
        ),
        decoration: const InputDecoration(
          hintText: 'Write in Markdown. Link pages with [[Page Title]] and embed Grimoire content with the toolbar.',
          alignLabelWithHint: true,
        ),
      ),
    );
    if (!_preview) return editor;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: editor),
        const SizedBox(width: 16),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: GrimoireColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SingleChildScrollView(
              key: const Key('editor-preview'),
              padding: const EdgeInsets.all(14),
              child: _fields.body.trim().isEmpty
                  ? const Text('Preview', style: TextStyle(color: GrimoireColors.textMuted))
                  : WikiMarkdown(body: _fields.body, campaignId: _campaignId, pages: widget.pages),
            ),
          ),
        ),
      ],
    );
  }

  Widget _footer() {
    final status = _status;
    return Row(
      children: [
        if (status != null)
          Expanded(
            child: Text(
              key: const Key('save-status'),
              status,
              style: TextStyle(
                fontSize: 12,
                color: _state == SaveState.failed || _stopped
                    ? GrimoireColors.danger
                    : GrimoireColors.textMuted,
              ),
            ),
          )
        else
          const Spacer(),
        if (_error != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _error!,
              key: const Key('save-error'),
              style: const TextStyle(fontSize: 12, color: GrimoireColors.danger),
            ),
          ),
        ],
        const SizedBox(width: 12),
        TextButton(key: const Key('editor-cancel'), onPressed: cancel, child: const Text('Cancel')),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Save and close. ${shortcutText('S')} saves and keeps you writing.',
          child: FilledButton(
            key: const Key('editor-save'),
            onPressed: _titleOk && _state != SaveState.saving ? save : null,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}

class _ParentPicker extends StatelessWidget {
  const _ParentPicker({required this.value, required this.options, required this.onChanged});

  final String value;
  final List<WikiPageListItem> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final known = value.isEmpty || options.any((p) => p.id == value);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Parent page', style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted)),
        const SizedBox(width: 8),
        DropdownButton<String>(
          key: const Key('editor-parent'),
          value: known ? value : '',
          isDense: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('Top level')),
            for (final p in options)
              DropdownMenuItem(
                value: p.id,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(p.title, overflow: TextOverflow.ellipsis),
                ),
              ),
          ],
          onChanged: (v) => onChanged(v ?? ''),
        ),
      ],
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.matches, required this.active, required this.onAccept});

  final List<LinkSuggestion> matches;
  final int active;
  final ValueChanged<LinkSuggestion> onAccept;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('link-suggestions'),
    elevation: 6,
    color: GrimoireColors.card,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < matches.length; i++)
            InkWell(
              key: Key('suggestion-$i'),
              onTap: () => onAccept(matches[i]),
              child: Container(
                color: i == active ? GrimoireColors.cardHover : null,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(matches[i].label, overflow: TextOverflow.ellipsis)),
                    if (matches[i].detail != null)
                      Text(
                        matches[i].detail!,
                        style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 4, 10, 6),
            child: Text(
              '↑↓ to navigate · Enter to insert · Esc to dismiss',
              style: TextStyle(fontSize: 10, color: GrimoireColors.textMuted),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Picks one of the campaign's linked resources to embed, answering its `[[…]]`.
class _EmbedPicker extends ConsumerStatefulWidget {
  const _EmbedPicker({required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<_EmbedPicker> createState() => _EmbedPickerState();
}

class _EmbedPickerState extends ConsumerState<_EmbedPicker> {
  String _query = '';
  final _pages = <String, TextEditingController>{};
  bool _uploading = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _pages.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _upload() async {
    final image = await ref.read(imagePickerProvider)();
    if (image == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final created = await ref
          .read(activeClientProvider)!
          .uploadCampaignFile(widget.rights.campaign.id, image);
      ref.invalidate(campaignResourcesProvider(widget.rights.campaign.id));
      if (mounted) Navigator.pop(context, '[[image:${created.resourceId}]]');
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final resources = ref.watch(campaignResourcesProvider(widget.rights.campaign.id));
    return AlertDialog(
      key: const Key('embed-picker'),
      title: const Text('Embed Grimoire content'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('embed-search'),
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search books, maps, and tokens…',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: AsyncBody(
                value: resources,
                onRetry: () => ref.invalidate(campaignResourcesProvider(widget.rights.campaign.id)),
                data: (list) {
                  final shown = [
                    for (final r in list)
                      if (r.name.toLowerCase().contains(_query)) r,
                  ];
                  if (list.isEmpty) {
                    return const Center(
                      child: Text(
                        'No linked resources yet. Link books, maps, or tokens in the Resources panel first.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    );
                  }
                  return ListView(
                    children: [
                      for (final r in shown)
                        ListTile(
                          key: Key('embed-row-${r.resourceId}'),
                          dense: true,
                          leading: Icon(resourceIcon(r.resourceType), size: 18),
                          title: Text(r.name, overflow: TextOverflow.ellipsis),
                          trailing: r.resourceType == 'book'
                              ? SizedBox(
                                  width: 70,
                                  child: TextField(
                                    key: Key('embed-page-${r.resourceId}'),
                                    controller: _pages.putIfAbsent(r.id, TextEditingController.new),
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    decoration: const InputDecoration(
                                      hintText: 'Page',
                                      isDense: true,
                                    ),
                                  ),
                                )
                              : null,
                          onTap: () {
                            final page = int.tryParse(_pages[r.id]?.text ?? '');
                            Navigator.pop(
                              context,
                              embedToken(r, page: page != null && page > 0 ? page : null),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: GrimoireColors.danger, fontSize: 12)),
          ],
        ),
      ),
      actions: [
        if (widget.rights.canManage)
          TextButton.icon(
            key: const Key('embed-upload'),
            onPressed: _uploading ? null : _upload,
            icon: const Icon(Icons.upload_outlined, size: 18),
            label: Text(_uploading ? 'Uploading…' : 'Upload image'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ],
    );
  }
}

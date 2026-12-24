import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import 'campaign_icons.dart';
import 'map_canvas.dart';
import 'map_picker.dart';
import 'wiki_providers.dart';

/// The map half of a map page: the picture with its pins, a list of the same
/// pins for the keyboard and screen readers, and, for whoever may edit the
/// page, placing, moving and editing pins and replacing the map.
///
/// A page whose map has left the library, or that has none yet, shows a
/// placeholder with Choose map instead. Its pins are kept and listed, so a
/// new copy of the map puts them all back.
class WikiMapView extends ConsumerStatefulWidget {
  const WikiMapView({
    super.key,
    required this.rights,
    required this.page,
    required this.pages,
    required this.onOpen,
  });

  final CampaignRights rights;
  final WikiPageDetailOut page;

  /// The notes this user can see, for linking pins.
  final List<WikiPageListItem> pages;

  /// Opens the note [pageId].
  final void Function(String pageId) onOpen;

  @override
  ConsumerState<WikiMapView> createState() => WikiMapViewState();
}

class WikiMapViewState extends ConsumerState<WikiMapView> {
  late List<WikiMapPinOut> _pins = widget.page.pins;
  bool _editing = false;
  String? _selectedId;

  /// Where a new pin goes, before it is saved.
  PinSpot? _draft;
  bool _saving = false;
  String? _error;
  String _status = '';

  static const _draftId = '__new_pin__';

  String get _campaignId => widget.rights.campaign.id;
  bool get _canEdit => widget.page.canEdit && widget.rights.canWriteNotes;

  @override
  void didUpdateWidget(WikiMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.id != widget.page.id) {
      _editing = false;
      _close();
    }
    if (!identical(oldWidget.page.pins, widget.page.pins)) _pins = widget.page.pins;
  }

  WikiMapPinOut? get _selected => _pins.where((p) => p.id == _selectedId).firstOrNull;

  void _close() {
    _selectedId = null;
    _draft = null;
    _error = null;
  }

  /// After a pin changed: the notes it links have new backlinks, and a pin
  /// naming a new title made a note.
  void _changed() => wikiChanged(ref, _campaignId);

  void _put(WikiMapPinOut saved) {
    final i = _pins.indexWhere((p) => p.id == saved.id);
    _pins = i == -1 ? [..._pins, saved] : ([..._pins]..[i] = saved);
  }

  Future<void> _save(WikiMapPinUpdate p) async {
    final client = ref.read(activeClientProvider)!;
    final draft = _draft;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = draft != null
          ? await client.createWikiPin(
              _campaignId,
              widget.page.id,
              WikiMapPinCreate(
                x: draft.x,
                y: draft.y,
                label: p.label ?? '',
                targetPageId: (p.targetPageId ?? '').isEmpty ? null : p.targetPageId,
                targetTitle: p.targetTitle,
                icon: p.icon,
                iconColor: p.iconColor,
                visibility: p.visibility ?? 'page',
              ),
            )
          : await client.updateWikiPin(_campaignId, widget.page.id, _selectedId!, p);
      if (!mounted) return;
      setState(() {
        _put(saved);
        _status = draft != null ? 'Added ${_name(saved)}.' : 'Saved ${_name(saved)}.';
        _saving = false;
        _close();
      });
      _changed();
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = describeError(e);
        });
      }
    }
  }

  Future<void> _delete() async {
    final pin = _selected;
    if (pin == null) return;
    try {
      await ref.read(activeClientProvider)!.deleteWikiPin(_campaignId, widget.page.id, pin.id);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
      return;
    }
    if (!mounted) return;
    setState(() {
      _pins = [
        for (final p in _pins)
          if (p.id != pin.id) p,
      ];
      _status = 'Deleted ${_name(pin)}.';
      _close();
    });
    _changed();
  }

  Future<void> _move(String id, double x, double y) async {
    if (id == _draftId) {
      setState(() => _draft = (x: x, y: y));
      return;
    }
    final before = _pins.where((p) => p.id == id).firstOrNull;
    if (before == null || (before.x == x && before.y == y)) return;
    // Shown where it was dropped straight away, put back if the save fails.
    setState(() => _put(_moved(before, x, y)));
    try {
      final saved = await ref
          .read(activeClientProvider)!
          .updateWikiPin(_campaignId, widget.page.id, id, WikiMapPinUpdate(x: x, y: y));
      if (!mounted) return;
      setState(() {
        _put(saved);
        _status = 'Moved ${_name(before)}.';
      });
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _put(before);
          _error = describeError(e);
        });
      }
    }
  }

  static WikiMapPinOut _moved(WikiMapPinOut p, double x, double y) =>
      WikiMapPinOut.fromJson({...p.toJson(), 'x': x, 'y': y});

  static String _name(WikiMapPinOut pin) => pinName(pin).isEmpty ? 'the pin' : pinName(pin);

  void _startAdd([double x = 0.5, double y = 0.5]) => setState(() {
    _selectedId = null;
    _error = null;
    _draft = (x: x, y: y);
  });

  Future<void> _replaceMap() async {
    final choice = await pickMap(
      context,
      widget.rights,
      pageVisibility: widget.page.visibility ?? 'gm',
    );
    if (choice == null || !mounted) return;
    try {
      await ref
          .read(activeClientProvider)!
          .updateWikiPage(
            _campaignId,
            widget.page.id,
            WikiPageUpdate(mapId: choice.mapId, mapFileId: choice.mapFileId),
          );
      wikiChanged(ref, _campaignId, pageId: widget.page.id);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(activeClientProvider);
    final map = widget.page.map;
    final image = client == null ? null : mapPageImage(client, _campaignId, map);
    final draft = _draft;
    final shown = [
      ..._pins,
      if (draft != null)
        WikiMapPinOut(id: _draftId, x: draft.x, y: draft.y, visibility: 'page', canEdit: true),
    ];
    final editorOpen = _editing && (draft != null || _selected != null);
    final height = (MediaQuery.sizeOf(context).height * 0.62).clamp(320.0, 760.0);
    return Column(
      key: const Key('wiki-map'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_canEdit) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (image != null)
                FilterChip(
                  key: const Key('map-edit-pins'),
                  avatar: const Icon(Icons.edit_location_alt_outlined, size: 16),
                  label: const Text('Edit pins'),
                  showCheckmark: false,
                  selected: _editing,
                  onSelected: (v) => setState(() {
                    _editing = v;
                    _close();
                  }),
                ),
              if (_editing)
                OutlinedButton.icon(
                  key: const Key('map-add-pin'),
                  onPressed: _startAdd,
                  icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                  label: const Text('Add pin'),
                ),
              if (image != null)
                OutlinedButton.icon(
                  key: const Key('map-replace'),
                  onPressed: _replaceMap,
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Replace map'),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (_editing)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Click the map to add a pin there, or a pin to edit it. Drag a pin to move it, '
              'or reach it with Tab and use the arrow keys (Shift for bigger steps).',
              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
          ),
        if (image != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _canvas(image, map, shown, height)),
              // Beside the map, so the spot being edited stays in sight.
              if (editorOpen) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 330,
                  height: height,
                  child: SingleChildScrollView(
                    child: PinEditor(
                      key: ValueKey(draft != null ? 'new' : _selectedId),
                      pin: draft != null ? null : _selected,
                      pages: widget.pages,
                      mapPageId: widget.page.id,
                      canHide: widget.rights.isOwner && widget.rights.isGroup,
                      saving: _saving,
                      error: _error,
                      onSave: _save,
                      onDelete: draft != null ? null : _delete,
                      onCancel: () => setState(_close),
                    ),
                  ),
                ),
              ],
            ],
          )
        else
          _placeholder(map),
        Semantics(
          liveRegion: true,
          child: _status.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _status,
                    key: const Key('map-status'),
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                  ),
                ),
        ),
        if (_error != null && !editorOpen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('map-error'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
        if (_pins.isNotEmpty) ...[const SizedBox(height: 14), _list()],
      ],
    );
  }

  Widget _canvas(ImageProvider image, WikiMapOut? map, List<WikiMapPinOut> shown, double height) =>
      MapCanvas(
        image: image,
        label: map?.name ?? widget.page.title,
        pins: shown,
        height: height,
        editing: _editing,
        selectedId: _draft != null ? _draftId : _selectedId,
        onTapPin: (pin) {
          if (pin.id == _draftId) return;
          if (_editing) {
            setState(() {
              _draft = null;
              _error = null;
              _selectedId = pin.id;
            });
          } else if (pin.targetPageId != null) {
            widget.onOpen(pin.targetPageId!);
          }
        },
        onAdd: _startAdd,
        onMove: _move,
      );

  Widget _placeholder(WikiMapOut? map) {
    final source = map?.source ?? 'none';
    return Container(
      key: const Key('map-placeholder'),
      constraints: const BoxConstraints(minHeight: 220),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.map_outlined, size: 28, color: GrimoireColors.textMuted),
          const SizedBox(height: 10),
          Text(switch (source) {
            'missing' => "This page's map is no longer in the library.",
            'hidden' => "You can't see this page's map.",
            _ => 'This page has no map yet.',
          }, textAlign: TextAlign.center),
          if (source == 'missing' && _pins.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _pins.length == 1
                  ? 'Its pin is kept, and goes back on the map you choose.'
                  : 'Its ${_pins.length} pins are kept, and go back on the map you choose.',
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
          ],
          // A picture this reader may not see is still the page's map.
          if (_canEdit && source != 'hidden') ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('map-choose'),
              onPressed: _replaceMap,
              icon: const Icon(Icons.map_outlined, size: 16),
              label: Text(source == 'missing' ? 'Replace map' : 'Choose map'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _list() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Row(
        children: [
          Icon(Icons.place_outlined, size: 13, color: GrimoireColors.textMuted),
          SizedBox(width: 6),
          Text(
            'LOCATIONS',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.6,
              fontWeight: FontWeight.w600,
              color: GrimoireColors.textMuted,
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      for (final pin in _pins) _row(pin),
    ],
  );

  Widget _row(WikiMapPinOut pin) {
    final name = pinName(pin);
    final ownIcon = (pin.icon ?? '').isNotEmpty;
    final target = pin.targetPageId;
    return Container(
      key: Key('pin-row-${pin.id}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          CampaignIcon(
            ownIcon ? pin.icon : pin.targetIcon,
            color: ownIcon ? pin.iconColor : pin.targetIconColor,
            fallback: Icons.place_outlined,
            size: 14,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: target != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: Key('pin-open-${pin.id}'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        foregroundColor: GrimoireColors.text,
                      ),
                      onPressed: () => widget.onOpen(target),
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(decoration: TextDecoration.underline),
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: name.isEmpty ? 'Unnamed pin' : name),
                          const TextSpan(
                            text: '  (not linked)',
                            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                          ),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
          ),
          if (pin.targetTitle != null && pin.label.isNotEmpty && pin.label != pin.targetTitle)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                pin.targetTitle!,
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ),
          if (pin.visibility == 'gm')
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: GrimoireColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.visibility_off_outlined, size: 11, color: GrimoireColors.textDim),
                  SizedBox(width: 4),
                  Text('GM only', style: TextStyle(fontSize: 11, color: GrimoireColors.textDim)),
                ],
              ),
            ),
          if (_editing)
            IconButton(
              key: Key('pin-edit-${pin.id}'),
              tooltip: 'Edit ${name.isEmpty ? 'unnamed pin' : name}',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _draft = null;
                _error = null;
                _selectedId = pin.id;
              }),
              icon: const Icon(Icons.edit_outlined, size: 16),
            ),
        ],
      ),
    );
  }
}

/// The form for one pin: its name, the note it opens, its icon, and for the
/// GM whether players see it.
///
/// The note is typed as a title, with the wiki's notes offered as you type.
/// A title naming no note makes one, the way a `[[link]]` does; nothing typed
/// leaves the pin unlinked.
class PinEditor extends StatefulWidget {
  const PinEditor({
    super.key,
    required this.pin,
    required this.pages,
    required this.mapPageId,
    required this.canHide,
    required this.saving,
    required this.error,
    required this.onSave,
    required this.onDelete,
    required this.onCancel,
  });

  /// The pin being edited; null for a new one.
  final WikiMapPinOut? pin;
  final List<WikiPageListItem> pages;
  final String mapPageId;

  /// Whether the GM-only choice is offered: to the GM of a group campaign.
  final bool canHide;
  final bool saving;
  final String? error;
  final void Function(WikiMapPinUpdate pin) onSave;
  final VoidCallback? onDelete;
  final VoidCallback onCancel;

  @override
  State<PinEditor> createState() => _PinEditorState();
}

class _PinEditorState extends State<PinEditor> {
  late final _label = TextEditingController(text: widget.pin?.label ?? '');
  late final _target = TextEditingController(text: widget.pin?.targetTitle ?? '');
  final _targetFocus = FocusNode();
  late String _icon = widget.pin?.icon ?? '';
  late String _color = widget.pin?.iconColor ?? '';
  late bool _gmOnly = widget.pin?.visibility == 'gm';

  @override
  void initState() {
    super.initState();
    _target.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _label.dispose();
    _target.dispose();
    _targetFocus.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.saving) return;
    widget.onSave(
      pinPayload(
        label: _label.text,
        target: _target.text,
        icon: _icon,
        iconColor: _color,
        pages: widget.pages,
        mapPageId: widget.mapPageId,
        gmOnly: widget.canHide ? _gmOnly : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final typed = _target.text.trim();
    final match = pinTargetMatch(typed, widget.pages, widget.mapPageId);
    final hint = typed.isEmpty
        ? 'Leave empty for a pin that opens nothing.'
        : match != null
        ? 'Opens this note.'
        : 'Saving makes a new note called “$typed”.';
    return Material(
      key: const Key('pin-editor'),
      color: GrimoireColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: GrimoireColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.place_outlined, size: 16),
                const SizedBox(width: 6),
                Text(
                  widget.pin == null ? 'New pin' : 'Edit pin',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  key: const Key('pin-icon'),
                  tooltip: 'Pin icon',
                  onPressed: () async {
                    final choice = await pickIcon(context, icon: _icon, color: _color);
                    if (choice != null) {
                      setState(() {
                        _icon = choice.icon;
                        _color = choice.color;
                      });
                    }
                  },
                  icon: CampaignIcon(
                    _icon,
                    color: _color,
                    fallback: Icons.place_outlined,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: const Key('pin-label'),
                    controller: _label,
                    autofocus: true,
                    maxLength: 255,
                    decoration: const InputDecoration(
                      labelText: 'Label',
                      hintText: 'Shown on the map; the note’s title if empty',
                      counterText: '',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            RawAutocomplete<WikiPageListItem>(
              textEditingController: _target,
              focusNode: _targetFocus,
              displayStringForOption: (p) => p.title,
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                if (q.isEmpty) return const [];
                return widget.pages
                    .where((p) => p.id != widget.mapPageId && p.title.toLowerCase().contains(q))
                    .take(8);
              },
              fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
                key: const Key('pin-target'),
                controller: controller,
                focusNode: focus,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: 'Opens note',
                  hintText: 'A note’s title',
                  helperText: hint,
                  counterText: '',
                  isDense: true,
                ),
                onSubmitted: (_) => onSubmit(),
              ),
              optionsViewBuilder: (context, onSelected, options) => Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 6,
                  color: GrimoireColors.card,
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360, maxHeight: 260),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final p in options)
                          ListTile(
                            key: Key('pin-target-${p.id}'),
                            dense: true,
                            leading: CampaignIcon(
                              p.icon,
                              color: p.iconColor,
                              fallback: p.pageType == 'map'
                                  ? Icons.map_outlined
                                  : Icons.description_outlined,
                            ),
                            title: Text(p.title),
                            onTap: () => onSelected(p),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (widget.canHide)
              CheckboxListTile(
                key: const Key('pin-gm'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _gmOnly,
                onChanged: (v) => setState(() => _gmOnly = v ?? false),
                title: const Text('GM only: players don’t see this pin'),
              ),
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  widget.error!,
                  key: const Key('pin-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('pin-save'),
                  onPressed: widget.saving ? null : _submit,
                  child: Text(widget.saving ? 'Saving…' : 'Save'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('pin-cancel'),
                  onPressed: widget.onCancel,
                  child: const Text('Cancel'),
                ),
                if (widget.onDelete != null)
                  TextButton.icon(
                    key: const Key('pin-delete'),
                    style: TextButton.styleFrom(foregroundColor: GrimoireColors.danger),
                    onPressed: widget.onDelete,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Delete pin'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The map a page shows, drawn whole above its text while it is written, so
/// the description is written looking at the map.
class MapPreview extends ConsumerWidget {
  const MapPreview({super.key, required this.campaignId, required this.map});

  final String campaignId;
  final WikiMapOut map;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final image = client == null ? null : mapPageImage(client, campaignId, map);
    if (image == null) return const SizedBox.shrink();
    return Container(
      key: const Key('map-preview'),
      height: math.min(220, MediaQuery.sizeOf(context).height * 0.25),
      decoration: BoxDecoration(
        color: GrimoireColors.panel,
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image(
        image: image,
        fit: BoxFit.contain,
        semanticLabel: map.name == null ? 'The map' : 'The map: ${map.name}',
        errorBuilder: (_, _, _) => const Center(
          child: Text(
            "This map couldn't be loaded.",
            style: TextStyle(color: GrimoireColors.textMuted),
          ),
        ),
      ),
    );
  }
}

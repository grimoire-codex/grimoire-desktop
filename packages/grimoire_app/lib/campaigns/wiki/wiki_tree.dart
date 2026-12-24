import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import 'campaign_icons.dart';
import 'wiki_visibility.dart';

/// What the page tree asks of the notes screen.
abstract interface class WikiTreeActions {
  void openNote(String id);
  void toggleSelected(String id);
  void toggleCollapsed(String id);
  void newNote({String parentId = ''});
  void moveNote(String id, String? targetId, DropWhere where);
  void moveBy(WikiPageListItem page, int step);
  void changeIcon(WikiPageListItem page);
  void changeVisibility(WikiPageListItem page, String level);
  void toggleHidden(WikiPageListItem page);
}

/// The notes as a tree: nested, collapsible, and re-ordered by dragging a
/// note before, after or into another. While searching, a flat list of the
/// titles that match.
class WikiTree extends StatefulWidget {
  const WikiTree({
    super.key,
    required this.pages,
    required this.actions,
    required this.rights,
    required this.query,
    required this.selectedId,
    required this.selection,
    required this.collapsed,
  });

  final List<WikiPageListItem> pages;
  final WikiTreeActions actions;
  final CampaignRights rights;
  final String query;
  final String? selectedId;
  final Set<String> selection;
  final Set<String> collapsed;

  @override
  State<WikiTree> createState() => _WikiTreeState();
}

typedef _Row = ({WikiPageListItem page, int depth, bool hasKids});

class _WikiTreeState extends State<WikiTree> {
  List<_Row> get _rows {
    final q = widget.query.trim().toLowerCase();
    if (q.isNotEmpty) {
      return [
        for (final p in widget.pages)
          if (p.title.toLowerCase().contains(q)) (page: p, depth: 0, hasKids: false),
      ];
    }
    final out = <_Row>[];
    void walk(String? parent, int depth) {
      for (final p in orderedSiblings(widget.pages, parent)) {
        final kids = widget.pages.any((c) => c.parentId == p.id);
        out.add((page: p, depth: depth, hasKids: kids));
        if (kids && !widget.collapsed.contains(p.id)) walk(p.id, depth + 1);
      }
    }

    walk(null, 0);
    return out;
  }

  bool get _searching => widget.query.trim().isNotEmpty;

  bool _canDrag(WikiPageListItem p) =>
      p.canEdit && widget.rights.canWriteNotes && !_searching && widget.selection.isEmpty;

  @override
  Widget build(BuildContext context) {
    if (widget.pages.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Text('No pages yet.', style: TextStyle(color: GrimoireColors.textMuted)),
      );
    }
    final rows = _rows;
    // Dropping on the list's empty space moves a note to the top level: the
    // GM's, as on the web.
    final rootTarget = widget.rights.isOwner && !_searching;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) =>
          rootTarget && planMove(widget.pages, d.data, null, DropWhere.inside) != null,
      onAcceptWithDetails: (d) => widget.actions.moveNote(d.data, null, DropWhere.inside),
      builder: (context, _, _) => ListView.builder(
        key: const Key('wiki-tree'),
        padding: const EdgeInsets.only(bottom: 40),
        itemCount: rows.length,
        itemBuilder: (context, i) => _row(rows[i]),
      ),
    );
  }

  Widget _row(_Row row) => _TreeRow(
    key: ValueKey('row-${row.page.id}'),
    row: row,
    tree: widget,
    draggable: _canDrag(row.page),
  );
}

class _TreeRow extends StatefulWidget {
  const _TreeRow({super.key, required this.row, required this.tree, required this.draggable});

  final _Row row;
  final WikiTree tree;
  final bool draggable;

  @override
  State<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<_TreeRow> {
  bool _hover = false;
  bool _focused = false;
  final _focus = FocusNode(debugLabel: 'wiki row');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Where a note dragged over this row would land.
  DropWhere? _drop;

  DropWhere _zone(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return DropWhere.inside;
    final y = box.globalToLocal(global).dy;
    final h = box.size.height;
    if (y < h / 3) return DropWhere.before;
    if (y > h * 2 / 3) return DropWhere.after;
    return DropWhere.inside;
  }

  WikiPageListItem get _p => widget.row.page;
  WikiTreeActions get _actions => widget.tree.actions;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !HardwareKeyboard.instance.isAltPressed || !widget.draggable) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _actions.moveBy(_p, -1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _actions.moveBy(_p, 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _tap() {
    // A clicked row takes the keyboard, so Alt+arrows move it.
    _focus.requestFocus();
    final keys = HardwareKeyboard.instance;
    if (keys.isMetaPressed || keys.isControlPressed) {
      _actions.toggleSelected(_p.id);
    } else {
      _actions.openNote(_p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tree = widget.tree;
    final p = _p;
    final active = p.id == tree.selectedId;
    final selected = tree.selection.contains(p.id);
    final group = tree.rights.isGroup;
    final restricted = group && p.visibility != 'group';
    final showTools = _hover || _focused;
    final drop = _drop;
    final gold = GrimoireColors.accent;
    final row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (f) => setState(() => _focused = f),
        child: Material(
          color: selected
              ? GrimoireColors.cardHover
              : (active || drop == DropWhere.inside ? GrimoireColors.card : Colors.transparent),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: selected ? gold : (active ? GrimoireColors.border : Colors.transparent),
            ),
          ),
          child: InkWell(
            key: Key('wiki-row-${p.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: _tap,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: drop == DropWhere.before ? gold : Colors.transparent,
                    width: 2,
                  ),
                  bottom: BorderSide(
                    color: drop == DropWhere.after ? gold : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              padding: EdgeInsets.fromLTRB(6 + widget.row.depth * 14.0, 4, 6, 4),
              child: Opacity(
                opacity: p.isHidden ? 0.55 : 1,
                child: Row(
                  children: [
                    if (widget.row.hasKids)
                      InkWell(
                        key: Key('wiki-toggle-${p.id}'),
                        onTap: () => _actions.toggleCollapsed(p.id),
                        child: Tooltip(
                          message: tree.collapsed.contains(p.id) ? 'Expand' : 'Collapse',
                          child: Icon(
                            tree.collapsed.contains(p.id) ? Icons.chevron_right : Icons.expand_more,
                            size: 16,
                            color: GrimoireColors.textMuted,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 16),
                    const SizedBox(width: 2),
                    _icon(),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Opacity(
                        opacity: restricted && !active ? 0.72 : 1,
                        child: Text(
                          p.title,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: active || selected
                                ? GrimoireColors.text
                                : GrimoireColors.textDim,
                          ),
                        ),
                      ),
                    ),
                    if (p.canEdit && tree.rights.canWriteNotes && showTools)
                      _tool(
                        'wiki-add-${p.id}',
                        Icons.add,
                        'Add subpage',
                        () => _actions.newNote(parentId: p.id),
                      ),
                    if (group && (showTools || p.isHidden))
                      _tool(
                        'wiki-hide-${p.id}',
                        p.isHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        p.isHidden ? 'Show this note again' : 'Hide this note from your view',
                        () => _actions.toggleHidden(p),
                      ),
                    if (group && (restricted || showTools)) _visibility(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.draggable) return Padding(padding: const EdgeInsets.only(bottom: 2), child: row);
    final pages = tree.pages;
    final target = DragTarget<String>(
      onWillAcceptWithDetails: (d) =>
          planMove(pages, d.data, p.id, DropWhere.inside) != null ||
          planMove(pages, d.data, p.id, DropWhere.before) != null,
      onMove: (d) {
        final where = _zone(d.offset);
        if (where != _drop) setState(() => _drop = where);
      },
      onLeave: (_) => setState(() => _drop = null),
      onAcceptWithDetails: (d) {
        final where = _zone(d.offset);
        setState(() => _drop = null);
        _actions.moveNote(d.data, p.id, where);
      },
      builder: (context, _, _) => row,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Draggable<String>(
        data: p.id,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Material(
          color: GrimoireColors.card,
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(p.title, style: const TextStyle(fontSize: 13)),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: row),
        child: target,
      ),
    );
  }

  Widget _icon() {
    final p = _p;
    final icon = CampaignIcon(
      p.icon,
      color: p.iconColor,
      fallback: p.pageType == 'map' ? Icons.map_outlined : Icons.description_outlined,
      size: 14,
    );
    if (!p.canEdit || !widget.tree.rights.canWriteNotes) return icon;
    return Tooltip(
      message: 'Icon',
      child: InkWell(
        key: Key('wiki-icon-${p.id}'),
        onTap: () => _actions.changeIcon(p),
        child: icon,
      ),
    );
  }

  Widget _tool(String key, IconData icon, String tip, VoidCallback onTap) => Tooltip(
    message: tip,
    child: InkWell(
      key: Key(key),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Icon(icon, size: 14, color: GrimoireColors.textMuted),
      ),
    ),
  );

  Widget _visibility() {
    final p = _p;
    final label = visibilityLabel(p.visibility, authorIsGm: widget.tree.rights.isOwner);
    final glyph = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Icon(visibilityIcon(p.visibility), size: 14, color: visibilityColor(p.visibility)),
    );
    if (!p.canClassify || !widget.tree.rights.canWriteNotes) {
      return Tooltip(message: 'Visibility: $label', child: glyph);
    }
    return PopupMenuButton<String>(
      key: Key('wiki-vis-${p.id}'),
      tooltip: 'Change visibility (currently $label)',
      padding: EdgeInsets.zero,
      onSelected: (v) => _actions.changeVisibility(p, v),
      itemBuilder: (_) => [
        for (final l in visibilityLevels)
          CheckedPopupMenuItem(
            value: l,
            checked: l == p.visibility,
            child: Text(visibilityLabel(l, authorIsGm: widget.tree.rights.isOwner)),
          ),
      ],
      child: glyph,
    );
  }
}

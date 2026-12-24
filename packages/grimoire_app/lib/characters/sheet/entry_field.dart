import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../catalog/content_browser.dart';
import '../catalog/entry_detail.dart';
import 'binding.dart';
import 'field_controls.dart';
import 'sheet_scope.dart';

/// A `content_ref` (one entry) or `content_list` (many) field: entries picked
/// from the catalog and freeform ones, with the character's per-entry notes.
///
/// A pick stores `{_ref, _source}`, never a copy of the entry, so an erratum
/// reaches every character that chose it. `allow_freeform` adds an `_inline`
/// entry the player types instead, which keeps the catalog optional.
///
/// Every change goes out through the binding, so the same field works at the
/// top level and as a per-entry pick inside a list row.
class EntryField extends StatefulWidget {
  const EntryField({super.key, required this.binding});

  final Binding binding;

  @override
  State<EntryField> createState() => _EntryFieldState();
}

class _EntryFieldState extends State<EntryField> {
  /// Rows open to show the whole entry, by position.
  final _open = <int>{};

  /// The single pick's freeform details are open.
  var _editingInline = false;

  Binding get b => widget.binding;
  bool get _isList => b.type == 'content_list';
  bool get _editable => b.onChanged != null;
  bool get _freeform => b.def['allow_freeform'] == true;

  /// The stored value as entries. A content_ref that still holds text from
  /// before the sheet made it a pick reads as a freeform entry of that name.
  List<Json> get _items {
    final v = b.value;
    if (_isList) {
      return [
        if (v is List)
          for (final item in v)
            if (item is Json) item,
      ];
    }
    if (v is Json) return [v];
    if (v is String && v.trim().isNotEmpty) {
      return [
        {'_inline': true, 'name': v},
      ];
    }
    return const [];
  }

  void _browse(SheetScope scope) {
    final c = scope.controller;
    final schemaId = c.detail?.schemaRef;
    final type = b.def['content_type'];
    if (schemaId == null || type is! String) return;
    showContentBrowser(
      context,
      client: c.client,
      schemaId: schemaId,
      contentType: type,
      typeDefinition: c.contentTypeOf(b.def),
      multiple: _isList,
      chosen: {
        for (final item in _items)
          if (item['_ref'] is String) item['_ref']! as String,
      },
      entryNote: b.def['entry_note'] as String?,
      sheetScope: scope.sheet.scope,
      onChoose: (picked) {
        final entry = pickedEntry(picked);
        c.rememberEntry(picked.entryId, entry);
        final ref = <String, Object?>{'_ref': picked.entryId, '_source': picked.source};
        if (_isList) {
          // Read the field afresh: several picks land before the sheet redraws.
          _addRow(scope, ref, entry);
        } else {
          _setSingle(scope, ref, entry: entry);
        }
      },
    );
  }

  /// Adds [item] to the list, its per-entry fields started from their
  /// `default` and `default_from`. Picking what is there already adds nothing.
  int? _addRow(SheetScope scope, Json item, Json? entry) {
    final c = scope.controller;
    final current = c.data[b.name];
    final rows = current is List ? current.whereType<Json>().toList() : _items;
    final ref = item['_ref'];
    if (ref != null && rows.any((row) => row['_ref'] == ref)) return null;
    final row = startEntryRow(b.def, item, entry, () => c.sheet.scope);
    b.onChanged!([...rows, row]);
    return rows.length;
  }

  /// Sets the single pick. A sheet field's pick goes through the controller,
  /// which follows its `on_pick` rules; a pick inside a list row has none.
  void _setSingle(SheetScope scope, Json? value, {Json? entry}) {
    final c = scope.controller;
    if (identical(c.fieldDef(b.name), b.def)) {
      c.pick(b.name, value, entry: entry);
    } else {
      b.onChanged!(value);
    }
  }

  void _addFreeform(SheetScope scope) {
    if (_isList) {
      final index = _addRow(scope, {'_inline': true, 'name': ''}, null);
      if (index != null) setState(() => _open.add(index));
    } else {
      _setSingle(scope, {'_inline': true, 'name': ''});
      setState(() => _editingInline = true);
    }
  }

  void _replace(int index, Json item) {
    final items = [..._items];
    if (index < 0 || index >= items.length) return;
    items[index] = item;
    if (_isList) {
      b.onChanged!(items);
    } else {
      _setSingle(SheetScope.of(context), item);
    }
  }

  void _remove(int index) {
    final items = [..._items]..removeAt(index);
    b.onChanged!(items);
    setState(_open.clear);
  }

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    return _isList ? _list(context, scope) : _single(context, scope);
  }

  // ------------------------------------------------------------ one pick

  Widget _single(BuildContext context, SheetScope scope) {
    final c = scope.controller;
    final text = Theme.of(context).textTheme;
    final item = _items.firstOrNull;
    final inline = item?['_inline'] == true;
    final missing = item != null && !inline && c.entries['${item['_ref']}'] == null;
    final typeDef = c.contentTypeOf(b.def) ?? const {};
    final hasDetails = ((typeDef['fields'] as Json?) ?? const {}).keys.any((k) => k != 'name');

    final Widget shown;
    if (inline && _editable) {
      shown = _NameBox(
        key: ValueKey('${b.name}-inline-name'),
        value: '${item!['name'] ?? ''}',
        onChanged: (v) => _replace(0, {...item, 'name': v}),
      );
    } else {
      shown = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: item == null ? '—' : _nameOf(item, c.entries)),
            if (missing) _tag(text, 'not installed'),
            if (inline) _tag(text, 'custom'),
          ],
        ),
        overflow: TextOverflow.ellipsis,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.only(left: 10),
          constraints: const BoxConstraints(minHeight: 36),
          decoration: BoxDecoration(
            color: GrimoireColors.input,
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              Expanded(child: shown),
              if (_editable) ...[
                if (inline && hasDetails)
                  _iconButton(
                    _editingInline ? 'Hide details' : 'Edit details',
                    Icons.tune,
                    () => setState(() => _editingInline = !_editingInline),
                  ),
                _iconButton(
                  item == null ? 'Choose' : 'Change',
                  Icons.search,
                  () => _browse(scope),
                  key: Key('browse-${b.name}'),
                ),
                if (item == null && _freeform)
                  _iconButton(
                    'Write your own',
                    Icons.edit_outlined,
                    () => _addFreeform(scope),
                    key: Key('freeform-${b.name}'),
                  ),
                if (item != null)
                  _iconButton('Clear', Icons.close, () {
                    setState(() => _editingInline = false);
                    _setSingle(scope, null);
                  }),
              ],
            ],
          ),
        ),
        if (inline && _editingInline && _editable)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: EntryDetail(
              values: item!,
              typeDefinition: typeDef,
              onChanged: (key, v) => _replace(0, {...item, key: v}),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------ many picks

  Widget _list(BuildContext context, SheetScope scope) {
    final c = scope.controller;
    final text = Theme.of(context).textTheme;
    final items = _items;
    final typeDef = c.contentTypeOf(b.def) ?? const {};
    final typeFields = (typeDef['fields'] as Json?) ?? const {};
    final perFields = <String, Json>{
      for (final e in ((b.def['per_entry_fields'] as Json?) ?? const {}).entries)
        if (e.value is Json) e.key: e.value! as Json,
    };
    final columns = [
      for (final col in (b.def['display_columns'] as List?) ?? const [])
        if (col is Map)
          (key: '${col['key']}', label: '${col['label'] ?? _typeLabel(typeFields, col['key'])}')
        else
          (key: '$col', label: _typeLabel(typeFields, col)),
    ];
    final sheet = scope.sheet.scope;
    final rows = [for (final item in items) entryRow(b.def, item, sheet, c.entries) ?? const {}];

    // Each row's per-entry fields: drawn or not, editable or not. A field
    // hidden on every row takes no column.
    final states = [
      for (final row in rows)
        {for (final e in perFields.entries) e.key: perEntryState(e.value, row, sheet)},
    ];
    final perShown = [
      for (final e in perFields.entries)
        if (e.value['visible_if'] == null || states.any((s) => s[e.key]!.shown)) e,
    ];
    final hasDetails = typeFields.keys.any((k) => k != (typeDef['identity_field'] ?? 'name'));

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isNotEmpty && (columns.isNotEmpty || perShown.isNotEmpty))
            _HeaderRow(columns: columns, perFields: perShown),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                (b.def['empty_text'] as String?) ?? 'Nothing here yet.',
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
            ),
          for (var i = 0; i < items.length; i++) ...[
            _EntryRow(
              key: ValueKey('${b.name}.$i'),
              field: b.name,
              item: items[i],
              row: rows[i],
              name: _nameOf(items[i], c.entries),
              missing: items[i]['_inline'] != true && c.entries['${items[i]['_ref']}'] == null,
              columns: columns,
              perFields: perShown,
              states: states[i],
              editable: _editable,
              open: _open.contains(i),
              canOpen: hasDetails,
              onToggle: () => setState(() => _open.contains(i) ? _open.remove(i) : _open.add(i)),
              onRename: (v) => _replace(i, {...items[i], 'name': v}),
              onPer: (key, v) {
                final per = Map<String, Object?>.of((items[i]['_per'] as Json?) ?? const {});
                per[key] = v;
                _replace(i, {...items[i], '_per': per});
              },
              onRemove: () => _remove(i),
            ),
            if (_open.contains(i))
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: EntryDetail(
                  values: items[i]['_inline'] == true
                      ? items[i]
                      : (c.entries['${items[i]['_ref']}'] as Json?) ?? const {},
                  typeDefinition: typeDef,
                  hideEmpty: items[i]['_inline'] != true,
                  onChanged: items[i]['_inline'] == true && _editable
                      ? (key, v) => _replace(i, {...items[i], key: v})
                      : null,
                ),
              ),
          ],
          if (_editable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    key: Key('browse-${b.name}'),
                    onPressed: () => _browse(scope),
                    icon: const Icon(Icons.search, size: 16),
                    label: Text((b.def['add_label'] as String?) ?? 'Add'),
                  ),
                  if (_freeform)
                    TextButton.icon(
                      key: Key('freeform-${b.name}'),
                      onPressed: () => _addFreeform(scope),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Write your own'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _typeLabel(Json fields, Object? key) {
    final def = fields['$key'];
    return def is Json ? labelOf(def, '$key') : '$key'.replaceAll('_', ' ');
  }

  static String _nameOf(Json item, Json entries) {
    final name = entryName(item, entries);
    if (item['_inline'] == true && name.isEmpty) return 'Custom entry';
    return name;
  }
}

InlineSpan _tag(TextTheme text, String label) => TextSpan(
  text: '  $label',
  style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted),
);

Widget _iconButton(String tooltip, IconData icon, VoidCallback onPressed, {Key? key}) => IconButton(
  key: key,
  tooltip: tooltip,
  visualDensity: VisualDensity.compact,
  iconSize: 16,
  onPressed: onPressed,
  icon: Icon(icon),
);

/// Width of a per-entry field's cell in a list row.
double _perWidth(Json def) => preferredWidth(def, compact: true) ?? 120;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.columns, required this.perFields});

  final List<({String key, String label})> columns;
  final List<MapEntry<String, Json>> perFields;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: GrimoireColors.textMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Row(
        children: [
          const Spacer(flex: 3),
          for (final col in columns)
            Expanded(
              child: Text(col.label, style: style, overflow: TextOverflow.ellipsis),
            ),
          for (final per in perFields)
            SizedBox(
              width: _perWidth(per.value),
              child: per.value['type'] == 'checkbox'
                  ? null
                  : Text(
                      labelOf(per.value, per.key),
                      style: style,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          const SizedBox(width: 84),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    super.key,
    required this.field,
    required this.item,
    required this.row,
    required this.name,
    required this.missing,
    required this.columns,
    required this.perFields,
    required this.states,
    required this.editable,
    required this.open,
    required this.canOpen,
    required this.onToggle,
    required this.onRename,
    required this.onPer,
    required this.onRemove,
  });

  final String field;
  final Json item;

  /// The row as the sheet reads it: the entry, the notes, `row_computed`.
  final Json row;
  final String name;
  final bool missing;
  final List<({String key, String label})> columns;
  final List<MapEntry<String, Json>> perFields;
  final Map<String, ({bool shown, bool locked})> states;
  final bool editable;
  final bool open;
  final bool canOpen;
  final VoidCallback onToggle;
  final ValueChanged<String> onRename;
  final void Function(String key, Object? value) onPer;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final inline = item['_inline'] == true;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: inline && editable
                ? _NameBox(value: '${item['name'] ?? ''}', onChanged: onRename)
                : Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: name),
                        if (missing) _tag(text, 'not installed'),
                        if (inline) _tag(text, 'custom'),
                      ],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          for (final col in columns)
            Expanded(
              child: Tooltip(
                message: col.label,
                child: Text(
                  displayValue(row[col.key]),
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                ),
              ),
            ),
          for (final per in perFields)
            SizedBox(
              width: _perWidth(per.value),
              child: !(states[per.key]?.shown ?? true)
                  ? null
                  : FieldControl(
                      key: ValueKey('$field.${per.key}'),
                      label: per.value['type'] == 'checkbox' ? labelOf(per.value, per.key) : '',
                      compact: true,
                      binding: Binding(
                        name: per.key,
                        def: per.value,
                        value: row[per.key],
                        label: labelOf(per.value, per.key),
                        onChanged: editable && !(states[per.key]?.locked ?? false)
                            ? (v) => onPer(per.key, coerceValue(per.value, v))
                            : null,
                      ),
                    ),
            ),
          SizedBox(
            width: 84,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (canOpen)
                  _iconButton(
                    open ? 'Hide' : 'Show more',
                    open ? Icons.expand_less : Icons.expand_more,
                    onToggle,
                  ),
                if (editable) _iconButton('Remove', Icons.close, onRemove),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A freeform entry's name, typed in place.
class _NameBox extends StatefulWidget {
  const _NameBox({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_NameBox> createState() => _NameBoxState();
}

class _NameBoxState extends State<_NameBox> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_NameBox old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focus,
    autofocus: widget.value.isEmpty,
    onChanged: widget.onChanged,
    style: Theme.of(context).textTheme.bodyMedium,
    decoration: const InputDecoration(
      isDense: true,
      hintText: 'Custom entry',
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      contentPadding: EdgeInsets.symmetric(vertical: 8),
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../sheet_controller.dart';
import 'binding.dart';
import 'field_controls.dart';
import 'sheet_scope.dart';

/// A `list` field as a table: a row per entry, a column per declared column,
/// with add, remove and reorder.
class ListFieldEditor extends StatelessWidget {
  const ListFieldEditor({super.key, required this.binding});

  final Binding binding;

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final name = binding.name;
    final columns = (binding.def['columns'] as List?)?.whereType<Json>().toList() ?? const <Json>[];
    final shown = scope.sheet.context[name];
    final rows = [
      if (shown is List)
        for (final r in shown)
          if (r is Json) r,
    ];
    final editable = binding.onChanged != null;
    final text = Theme.of(context).textTheme;

    double flexOf(Json col) =>
        ((col['flex'] as num?) ?? (col['type'] == 'checkbox' ? 0.6 : 1)).toDouble();

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: GrimoireColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: GrimoireColors.panel,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                for (final col in columns)
                  Expanded(
                    flex: (flexOf(col) * 10).round(),
                    child: Text(
                      labelOf(col, col['key']! as String),
                      style: text.labelSmall?.copyWith(color: GrimoireColors.textDim),
                    ),
                  ),
                if (editable) const SizedBox(width: 120),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                (binding.def['empty_text'] as String?) ?? 'Nothing here yet.',
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
            ),
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  for (final col in columns)
                    Expanded(
                      flex: (flexOf(col) * 10).round(),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FieldControl(
                          key: ValueKey('$name.$i.${col['key']}'),
                          label: '',
                          compact: col['type'] == 'number',
                          binding: _cell(c, editable, name, i, col, rows[i]),
                        ),
                      ),
                    ),
                  if (editable)
                    SizedBox(
                      width: 120,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _RowButton(
                            Icons.arrow_upward,
                            'Move up',
                            i == 0 ? null : () => c.moveRow(name, i, -1),
                          ),
                          _RowButton(
                            Icons.arrow_downward,
                            'Move down',
                            i == rows.length - 1 ? null : () => c.moveRow(name, i, 1),
                          ),
                          _RowButton(Icons.close, 'Remove', () => c.removeRow(name, i)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (editable && rows.length < maxRows)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => c.addRow(name),
                icon: const Icon(Icons.add, size: 16),
                label: Text((binding.def['add_label'] as String?) ?? 'Add row'),
              ),
            ),
        ],
      ),
    );
  }

  static Binding _cell(
    SheetController c,
    bool editable,
    String field,
    int index,
    Json col,
    Json row,
  ) {
    final key = col['key']! as String;
    final derived = col['default_from'] is String;
    final stored = c.rows(field);
    final own = index < stored.length && stored[index][key] != null && stored[index][key] != '';
    return Binding(
      name: key,
      def: col,
      value: row[key],
      label: '',
      derived: derived && !own,
      onChanged: editable && col['readonly'] != true
          ? (v) => c.setCell(field, index, key, coerceValue(col, v))
          : null,
      onReset: editable && derived && own ? () => c.setCell(field, index, key, null) : null,
    );
  }
}

class _RowButton extends StatelessWidget {
  const _RowButton(this.icon, this.tooltip, this.onPressed);

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    iconSize: 16,
    onPressed: onPressed,
    icon: Icon(icon),
  );
}

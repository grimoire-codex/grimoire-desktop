import 'package:flutter/widgets.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sheet_controller.dart';

/// The row a `<g-repeat>` is drawing: a list field's row, or a content list's entry.
class RowScope {
  const RowScope({
    required this.field,
    required this.index,
    required this.row,
    required this.isEntryList,
  });

  /// The list or content_list field being repeated.
  final String field;
  final int index;

  /// The row as formulas see it: derived cells filled, or the resolved entry
  /// with the character's per-entry notes on top.
  final Json row;
  final bool isEntryList;
}

/// What every part of a drawn sheet reads: the controller, the row being
/// repeated (if any), and whether the sheet can be edited.
class SheetScope extends InheritedWidget {
  const SheetScope({
    super.key,
    required this.controller,
    required this.readOnly,
    required this.revision,
    this.row,
    required super.child,
  });

  final SheetController controller;
  final bool readOnly;

  /// Bumps on every change, so dependents rebuild.
  final int revision;
  final RowScope? row;

  SheetEvaluator get sheet => controller.sheet;

  static SheetScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetScope>()!;

  /// This scope inside a repeated row.
  SheetScope withRow(RowScope row, Widget child) => SheetScope(
    controller: controller,
    readOnly: readOnly,
    revision: revision,
    row: row,
    child: child,
  );

  /// Formula scope: the sheet's values, plus `row` and the row's own columns
  /// inside a repeat (as `<g-repeat>` formulas see them).
  Json extra() => row == null ? const {} : {...row!.row, 'row': row!.row, '_index': row!.index};

  bool holds(String? condition) => sheet.holds(condition, row == null ? null : extra());

  Object? value(String formula) => sheet.value(formula, row == null ? null : extra());

  @override
  bool updateShouldNotify(SheetScope old) =>
      old.revision != revision || old.readOnly != readOnly || old.row != row;
}

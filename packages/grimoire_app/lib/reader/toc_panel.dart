import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

/// The book's outline, flattened into an indented list; the section holding
/// the current page is highlighted.
class TocPanel extends StatelessWidget {
  const TocPanel({
    super.key,
    required this.entries,
    required this.currentPage,
    required this.onSelect,
  });

  final List<TocEntry> entries;
  final int currentPage;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final rows = flattenToc(entries);
    var current = -1;
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].entry.page <= currentPage) current = i;
    }
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: GrimoireColors.sidebar,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final row = rows[i];
          final selected = i == current;
          return InkWell(
            onTap: () => onSelect(row.entry.page),
            child: Container(
              color: selected ? GrimoireColors.card : null,
              padding: EdgeInsets.fromLTRB(12.0 + row.depth * 14, 6, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: selected ? GrimoireColors.accentBright : GrimoireColors.textDim,
                      ),
                    ),
                  ),
                  Text(
                    '${row.entry.page}',
                    style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

typedef TocRow = ({TocEntry entry, int depth});

List<TocRow> flattenToc(List<TocEntry> entries, [int depth = 0]) => [
  for (final e in entries) ...[(entry: e, depth: depth), ...flattenToc(e.children, depth + 1)],
];

import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

/// [list] with the item at [from] moved to [to].
List<String> movedStat(List<String> list, int from, int to) {
  final next = [...list];
  next.insert(to, next.removeAt(from));
  return next;
}

/// Whether two layouts are the same stats in the same order.
bool sameStats(List<String> a, List<String> b) =>
    a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

/// Choosing up to [maxSidebarStats] of the web sidebar's stats, in order:
/// the chosen ones listed with arrows to order them, and every stat by group
/// to tick. Used for a user's own layout and for the server's default.
class StatsPicker extends StatelessWidget {
  const StatsPicker({super.key, required this.value, required this.onChanged});

  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = value;
    final full = chosen.length >= maxSidebarStats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${chosen.length} of $maxSidebarStats chosen',
          style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
        ),
        for (final (i, id) in chosen.indexed)
          Row(
            key: Key('stat-chosen-$id'),
            children: [
              Expanded(child: Text('${i + 1}. ${statLabel(id)}')),
              IconButton(
                key: Key('stat-up-$id'),
                tooltip: 'Move ${statLabel(id)} up',
                onPressed: i == 0 ? null : () => onChanged(movedStat(chosen, i, i - 1)),
                icon: const Icon(Icons.arrow_upward, size: 16),
              ),
              IconButton(
                key: Key('stat-down-$id'),
                tooltip: 'Move ${statLabel(id)} down',
                onPressed: i == chosen.length - 1
                    ? null
                    : () => onChanged(movedStat(chosen, i, i + 1)),
                icon: const Icon(Icons.arrow_downward, size: 16),
              ),
            ],
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 24,
          runSpacing: 8,
          children: [
            for (final g in sidebarStatGroups)
              SizedBox(
                width: 210,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: GrimoireColors.textDim,
                      ),
                    ),
                    for (final e in g.stats.entries)
                      CheckboxListTile(
                        key: Key('stat-${e.key}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(e.value),
                        value: chosen.contains(e.key),
                        onChanged: !chosen.contains(e.key) && full
                            ? null
                            : (on) => onChanged(
                                // Not `[...chosen]..remove(id)` here: a cascade
                                // would apply to the whole conditional.
                                on == true
                                    ? [...chosen, e.key]
                                    : [...chosen.where((id) => id != e.key)],
                              ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

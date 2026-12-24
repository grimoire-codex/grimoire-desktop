import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_format.dart';
import 'campaign_providers.dart';
import 'campaigns_view.dart' show CampaignBadge;

const _available = Color(0xFF86B97C);

const _nameWidth = 170.0;
const _dateWidth = 92.0;
const _headerHeight = 76.0;
const _rowHeight = 44.0;

/// How each answer is drawn.
({IconData icon, Color color}) _look(String? status) => switch (status) {
  'available' => (icon: Icons.check, color: _available),
  'tentative' => (icon: Icons.question_mark, color: GrimoireColors.accent),
  'unavailable' => (icon: Icons.close, color: GrimoireColors.danger),
  _ => (icon: Icons.remove, color: GrimoireColors.textMuted),
};

/// Who can make each upcoming session: the people down the side, the dates
/// across, each answer a menu for whoever may give it. The GM calls a session
/// off or back on from its date.
class AvailabilityChart extends ConsumerStatefulWidget {
  const AvailabilityChart({super.key, required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<AvailabilityChart> createState() => _AvailabilityChartState();
}

class _AvailabilityChartState extends ConsumerState<AvailabilityChart> {
  final _scroll = ScrollController();
  bool _busy = false;

  CampaignRights get _r => widget.rights;
  String get _id => _r.campaign.id;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await action(client);
      ref.invalidate(campaignAvailabilityProvider(_id));
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _answer(String date, AvailabilityRow row, String status) => _run(
    (client) => client.setCampaignAvailability(
      _id,
      date,
      status: status,
      // Only the GM answering for someone else names them.
      userId: row.userId == _r.userId ? null : row.userId,
    ),
  );

  void _toggleCancelled(String date) =>
      _run((client) => client.toggleCampaignSessionCancelled(_id, date));

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(campaignAvailabilityProvider(_id));
    return AsyncBody(
      value: value,
      onRetry: () => ref.invalidate(campaignAvailabilityProvider(_id)),
      data: (chart) {
        if (chart.nextSessions.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _nameWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: _headerHeight),
                      for (final row in chart.rows) _NameCell(row: row, viewerId: _r.userId),
                    ],
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _scroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [for (final date in chart.nextSessions) _dateColumn(chart, date)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const _Legend(),
          ],
        );
      },
    );
  }

  Widget _dateColumn(AvailabilityOut chart, String date) {
    final cancelled = isCancelledDate(chart, date);
    return SizedBox(
      width: _dateWidth,
      child: Column(
        children: [
          _DateHeader(
            date: date,
            cancelled: cancelled,
            tally: availabilityTally(chart, date),
            onToggleCancelled: _r.canCancelSessions && !_busy ? () => _toggleCancelled(date) : null,
          ),
          for (final row in chart.rows)
            _AnswerCell(
              key: Key('cell-${row.userId}-$date'),
              status: row.dates[date]?.status,
              cancelled: cancelled,
              label: '${availabilityName(row)}, ${sessionDate(date)}',
              onAnswer: !cancelled && !_busy && _r.canAnswerFor(row.userId)
                  ? (status) => _answer(date, row, status)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _NameCell extends StatelessWidget {
  const _NameCell({required this.row, required this.viewerId});

  final AvailabilityRow row;
  final String? viewerId;

  @override
  Widget build(BuildContext context) => Container(
    height: _rowHeight,
    alignment: Alignment.centerLeft,
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: GrimoireColors.border)),
    ),
    child: Row(
      children: [
        Flexible(
          child: Text(
            availabilityName(row),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: row.isOwner ? FontWeight.w600 : FontWeight.normal),
          ),
        ),
        if (row.isOwner) ...[const SizedBox(width: 6), const CampaignBadge('GM')],
        if (row.userId == viewerId && !row.isOwner) ...[
          const SizedBox(width: 6),
          const Text('(you)', style: TextStyle(color: GrimoireColors.textMuted, fontSize: 12)),
        ],
      ],
    ),
  );
}

class _DateHeader extends StatelessWidget {
  const _DateHeader({
    required this.date,
    required this.cancelled,
    required this.tally,
    this.onToggleCancelled,
  });

  final String date;
  final bool cancelled;
  final AvailabilityTally tally;
  final VoidCallback? onToggleCancelled;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(date);
    final small = Theme.of(context).textTheme.labelSmall;
    final color = cancelled ? GrimoireColors.danger : GrimoireColors.textDim;
    final label = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          sessionDate(date).split(',').first,
          style: small?.copyWith(color: GrimoireColors.textMuted),
        ),
        Text(
          d == null ? date : sessionDate(date).split(', ').last,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        if (cancelled)
          Text('Cancelled', style: small?.copyWith(color: GrimoireColors.danger))
        else
          Tooltip(
            message:
                '${tally.available} available, ${tally.tentative} tentative, '
                '${tally.unavailable} unavailable, ${tally.unanswered} not answered',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (count, status) in [
                  (tally.available, 'available'),
                  (tally.tentative, 'tentative'),
                ]) ...[
                  Icon(_look(status).icon, size: 11, color: _look(status).color),
                  const SizedBox(width: 2),
                  Text('$count', style: small?.copyWith(color: GrimoireColors.textMuted)),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
      ],
    );
    final header = SizedBox(
      height: _headerHeight,
      child: Center(child: label),
    );
    if (onToggleCancelled == null) return header;
    return PopupMenuButton<VoidCallback>(
      key: Key('date-$date'),
      tooltip: cancelled ? 'Restore this session' : 'Cancel this session',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          key: const Key('toggle-cancelled'),
          value: onToggleCancelled,
          child: Row(
            children: [
              Icon(
                cancelled ? Icons.event_available : Icons.event_busy,
                size: 18,
                color: cancelled ? null : GrimoireColors.danger,
              ),
              const SizedBox(width: 10),
              Flexible(child: Text(cancelled ? 'Restore this session' : 'Cancel this session')),
            ],
          ),
        ),
      ],
      child: header,
    );
  }
}

class _AnswerCell extends StatelessWidget {
  const _AnswerCell({
    super.key,
    required this.status,
    required this.cancelled,
    required this.label,
    this.onAnswer,
  });

  final String? status;
  final bool cancelled;

  /// Whose answer for which date, for the tooltip.
  final String label;
  final ValueChanged<String>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final look = cancelled ? (icon: Icons.block, color: GrimoireColors.danger) : _look(status);
    final said = cancelled ? 'Cancelled' : (availabilityLabels[status] ?? 'Not answered');
    final dot = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: status == null || cancelled ? null : look.color.withValues(alpha: 0.14),
        border: Border.all(color: onAnswer == null ? Colors.transparent : GrimoireColors.border),
      ),
      child: Icon(look.icon, size: 15, color: look.color),
    );
    final cell = Container(
      height: _rowHeight,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: GrimoireColors.border)),
      ),
      child: onAnswer == null
          ? Tooltip(message: '$label: $said', child: dot)
          : PopupMenuButton<String>(
              tooltip: '$label: $said',
              onSelected: onAnswer,
              itemBuilder: (_) => [
                for (final s in availabilityStatuses)
                  PopupMenuItem(
                    key: Key('status-$s'),
                    value: s,
                    child: Row(
                      children: [
                        Icon(_look(s).icon, size: 16, color: _look(s).color),
                        const SizedBox(width: 10),
                        // The current answer reads in bold.
                        Text(
                          availabilityLabels[s]!,
                          style: TextStyle(
                            fontWeight: s == status ? FontWeight.w700 : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: dot,
            ),
    );
    return Semantics(label: '$label: $said', child: cell);
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    Widget item(IconData icon, Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(text, style: style?.copyWith(color: color)),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final s in availabilityStatuses)
          item(_look(s).icon, _look(s).color, availabilityLabels[s]!),
        item(Icons.remove, GrimoireColors.textMuted, 'Not answered'),
        item(Icons.block, GrimoireColors.danger, 'Cancelled'),
      ],
    );
  }
}

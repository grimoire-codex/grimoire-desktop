import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'availability_chart.dart';
import 'calendar_menu.dart';
import 'campaign_format.dart';
import 'campaign_members.dart' show CampaignSection;
import 'campaign_providers.dart';
import 'schedule_editor.dart';

/// A group campaign's schedule: when it plays, which sessions are coming up,
/// and who can make each one. The GM sets it up and can pause it; players
/// only see it while it runs.
class CampaignSchedule extends ConsumerStatefulWidget {
  const CampaignSchedule({super.key, required this.rights});

  final CampaignRights rights;

  @override
  ConsumerState<CampaignSchedule> createState() => _CampaignScheduleState();
}

class _CampaignScheduleState extends ConsumerState<CampaignSchedule> {
  bool _busy = false;

  CampaignRights get _r => widget.rights;
  String get _id => _r.campaign.id;

  void _changed() {
    ref.invalidate(campaignScheduleProvider(_id));
    ref.invalidate(campaignAvailabilityProvider(_id));
    // The next session shows on the campaign's page and its card.
    ref.invalidate(campaignProvider(_id));
    ref.invalidate(campaignsProvider);
  }

  Future<void> _edit(ScheduleOut schedule) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ScheduleEditor(campaignId: _id, schedule: schedule),
    );
    if (saved == true) _changed();
  }

  Future<void> _setEnabled(ScheduleDraft draft, bool enabled) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.saveCampaignSchedule(
        _id,
        draft.toUpsert(enabled: enabled, today: isoDate(DateTime.now())),
      );
      _changed();
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(campaignScheduleProvider(_id));
    final schedule = value.value;
    final draft = schedule == null ? null : scheduleDraftOf(schedule);
    final running = draft != null && schedule!.enabled;
    // Players see nothing until there is a running schedule to answer.
    if (!_r.canEditSchedule && !running) return const SizedBox.shrink();

    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: GrimoireColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: CampaignSection(
        key: const Key('campaign-schedule'),
        title: 'Schedule',
        icon: Icons.event_outlined,
        action: Wrap(
          spacing: 8,
          children: [
            if (running) CalendarMenu(campaign: _r.campaign),
            if (_r.canEditSchedule && schedule != null)
              OutlinedButton.icon(
                key: const Key('schedule-edit'),
                onPressed: _busy ? null : () => _edit(schedule),
                icon: Icon(draft == null ? Icons.add : Icons.edit_calendar_outlined, size: 16),
                label: Text(draft == null ? 'Set up a schedule' : 'Edit schedule'),
              ),
          ],
        ),
        child: AsyncBody(
          value: value,
          onRetry: () => ref.invalidate(campaignScheduleProvider(_id)),
          data: (schedule) {
            if (draft == null) {
              return Text(
                'No schedule yet. Set one up and your players can say which sessions they can make.',
                style: muted,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        scheduleLine(context, draft),
                        key: const Key('schedule-summary'),
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    if (_r.canEditSchedule) ...[
                      Text(schedule.enabled ? 'On' : 'Paused', style: muted),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: schedule.enabled
                            ? 'Pause the schedule. It is kept, but no sessions are shown.'
                            : 'Turn the schedule back on.',
                        child: Switch(
                          key: const Key('schedule-enabled'),
                          value: schedule.enabled,
                          onChanged: _busy ? null : (on) => _setEnabled(draft, on),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (!schedule.enabled)
                  Text('The schedule is paused, so players see no upcoming sessions.', style: muted)
                else if (schedule.nextSessions.isEmpty)
                  Text('No sessions are coming up on this schedule.', style: muted)
                else
                  AvailabilityChart(rights: _r),
              ],
            );
          },
        ),
      ),
    );
  }
}

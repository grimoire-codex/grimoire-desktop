import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'campaign_format.dart';
import 'time_zone.dart';
import '../app/app_host.dart';

const _segmentLabels = {
  'weekly': 'Weekly',
  'biweekly': 'Every 2 weeks',
  'monthly': 'Monthly',
  'rotation': 'Rotating',
  'custom': 'Custom',
};

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Sets up or changes a group campaign's schedule. Pops `true` once the
/// schedule is saved or removed.
class ScheduleEditor extends ConsumerStatefulWidget {
  const ScheduleEditor({super.key, required this.campaignId, required this.schedule});

  final String campaignId;

  /// What the server has now; no definition for a new schedule.
  final ScheduleOut schedule;

  @override
  ConsumerState<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends ConsumerState<ScheduleEditor> {
  late ScheduleDraft _draft;
  late final String? _savedZone;
  late final String? _localZone;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.schedule.definition == null;

  @override
  void initState() {
    super.initState();
    _localZone = ref.read(localTimeZoneProvider);
    final saved = scheduleDraftOf(widget.schedule);
    _savedZone = saved?.timezone;
    // A schedule keeps the zone it was written in, so a GM who travels does not
    // move every session by editing it. A new one, or one saved without a zone,
    // takes this computer's.
    _draft = saved == null
        ? ScheduleDraft(timezone: _localZone)
        : saved.copyWith(timezone: () => saved.timezone ?? _localZone);
  }

  void _set(ScheduleDraft draft) => setState(() {
    _draft = draft;
    _error = null;
  });

  Future<DateTime?> _pickDate(String? current, {required DateTime first, required DateTime last}) {
    final now = DateTime.now();
    var initial = parseIsoDate(current ?? '') ?? DateTime(now.year, now.month, now.day);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    return showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: first,
      lastDate: last,
    );
  }

  Future<void> _pickReference({required bool rotation}) async {
    final now = DateTime.now();
    final picked = await _pickDate(
      rotation ? _draft.rotationReference : _draft.biweeklyReference,
      first: DateTime(now.year - 5),
      last: DateTime(now.year + 3, 12, 31),
    );
    if (picked == null) return;
    _set(
      rotation
          ? _draft.copyWith(rotationReference: isoDate(picked))
          : _draft.copyWith(biweeklyReference: isoDate(picked)),
    );
  }

  Future<void> _addDate() async {
    final now = DateTime.now();
    // The server takes dates within ten years of today, either way.
    final picked = await _pickDate(
      _draft.customDates.isEmpty ? null : _draft.customDates.last,
      first: DateTime(now.year - 1),
      last: DateTime(now.year + 9, 12, 31),
    );
    if (picked != null) _set(_draft.addCustomDate(isoDate(picked)));
  }

  Future<void> _pickTime() async {
    final c = parseClock(_draft.timeLocal);
    final picked = await showTimePicker(
      context: context,
      initialTime: c == null
          ? const TimeOfDay(hour: 19, minute: 0)
          : TimeOfDay(hour: c.hour, minute: c.minute),
    );
    if (picked != null) {
      _set(_draft.copyWith(timeLocal: () => formatClock(picked.hour, picked.minute)));
    }
  }

  Future<void> _save() async {
    final problem = _draft.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    await _run((client) async {
      await client.saveCampaignSchedule(
        widget.campaignId,
        // A new schedule starts on; an edit leaves it running or paused.
        _draft.toUpsert(enabled: _isNew || widget.schedule.enabled, today: isoDate(DateTime.now())),
      );
    });
  }

  Future<void> _remove() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove the schedule?'),
        content: const Text('Upcoming sessions and the availability chart go away.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _run((client) => client.deleteCampaignSchedule(widget.campaignId));
  }

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(client);
      if (mounted) Navigator.pop(context, true);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _draft;
    final text = Theme.of(context).textTheme;
    final label = text.labelMedium?.copyWith(color: GrimoireColors.textMuted);
    final muted = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);

    Widget dayChips(
      String keyPrefix,
      bool Function(int day) selected,
      void Function(int day) toggle,
    ) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var day = 0; day < 7; day++)
          FilterChip(
            key: Key('$keyPrefix$day'),
            label: Text(_shortDays[day]),
            tooltip: weekdayNames[day],
            showCheckmark: false,
            selected: selected(day),
            onSelected: (_) => toggle(day),
          ),
      ],
    );

    Widget field(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );

    Widget dateButton(Key key, String? date, String unset, VoidCallback onPressed) =>
        OutlinedButton.icon(
          key: key,
          onPressed: onPressed,
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(date == null ? unset : sessionDate(date, withYear: true)),
        );

    final preview = d.problem == null
        ? d.nextDates(today: DateTime.now(), count: 4)
        : const <String>[];
    final time = sessionTime(context, d.timeLocal);

    return AlertDialog(
      title: Text(_isNew ? 'Set up a schedule' : 'Edit schedule'),
      content: SizedBox(
        width: 580,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                key: const Key('schedule-frequency'),
                showSelectedIcon: false,
                segments: [
                  for (final f in scheduleFrequencies)
                    ButtonSegment(
                      value: f,
                      label: Text(_segmentLabels[f]!, key: Key('frequency-$f')),
                    ),
                ],
                selected: {d.frequency},
                onSelectionChanged: (s) => _set(d.copyWith(frequency: s.first)),
              ),
              const SizedBox(height: 18),
              if (d.frequency == 'weekly' || d.frequency == 'biweekly')
                field(
                  'Session days',
                  dayChips('day-', d.days.contains, (day) => _set(d.toggleDay(day))),
                ),
              if (d.frequency == 'biweekly')
                field(
                  'Sessions fall in the week of',
                  dateButton(
                    const Key('biweekly-reference'),
                    d.biweeklyReference,
                    'This week',
                    () => _pickReference(rotation: false),
                  ),
                ),
              if (d.frequency == 'monthly') ...[
                field(
                  'Day of the week',
                  dayChips(
                    'day-',
                    (day) => d.days.isNotEmpty && d.days.first == day,
                    (day) => _set(d.toggleDay(day)),
                  ),
                ),
                field(
                  'Which one in the month',
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final w in monthlyWeeks)
                        ChoiceChip(
                          key: Key('week-$w'),
                          label: Text(monthlyWeekLabels[w]!),
                          selected: d.monthlyWeek == w,
                          onSelected: (_) => _set(d.copyWith(monthlyWeek: w)),
                        ),
                    ],
                  ),
                ),
              ],
              if (d.frequency == 'rotation') ...[
                field(
                  'Weeks in the cycle',
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final n in rotationLengths)
                        ChoiceChip(
                          key: Key('rotation-length-$n'),
                          label: Text('$n'),
                          selected: d.rotation.length == n,
                          onSelected: (_) => _set(d.withRotationLength(n)),
                        ),
                    ],
                  ),
                ),
                for (var week = 0; week < d.rotation.length; week++)
                  field(
                    d.rotation[week].isEmpty ? 'Week ${week + 1} - off' : 'Week ${week + 1}',
                    dayChips(
                      'rotation-$week-',
                      d.rotation[week].contains,
                      (day) => _set(d.toggleRotationDay(week, day)),
                    ),
                  ),
                field(
                  'Week 1 is the week of',
                  dateButton(
                    const Key('rotation-reference'),
                    d.rotationReference,
                    'This week',
                    () => _pickReference(rotation: true),
                  ),
                ),
              ],
              if (d.frequency == 'custom')
                field(
                  'Session dates',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (d.customDates.isEmpty) Text('No dates yet.', style: muted),
                      for (final date in d.customDates)
                        Row(
                          children: [
                            const Icon(
                              Icons.event_outlined,
                              size: 16,
                              color: GrimoireColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(sessionDate(date, withYear: true))),
                            IconButton(
                              key: Key('remove-date-$date'),
                              tooltip: 'Remove ${sessionDate(date, withYear: true)}',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => _set(d.removeCustomDate(date)),
                            ),
                          ],
                        ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        key: const Key('add-date'),
                        onPressed: _addDate,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add a date'),
                      ),
                    ],
                  ),
                ),
              field(
                'Session time',
                Row(
                  children: [
                    OutlinedButton.icon(
                      key: const Key('schedule-time'),
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule, size: 16),
                      label: Text(time ?? 'No set time'),
                    ),
                    if (time != null)
                      IconButton(
                        key: const Key('clear-time'),
                        tooltip: 'No set time',
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => _set(d.copyWith(timeLocal: () => null)),
                      ),
                  ],
                ),
              ),
              _zoneRow(muted),
              const SizedBox(height: 14),
              if (preview.isNotEmpty)
                Text.rich(
                  key: const Key('schedule-preview'),
                  TextSpan(
                    text: 'Next sessions: ',
                    style: muted,
                    children: [
                      TextSpan(
                        text: preview.map(sessionDate).join(' · '),
                        style: const TextStyle(color: GrimoireColors.textDim),
                      ),
                    ],
                  ),
                )
              else if (d.problem == null)
                Text('This schedule has no sessions coming up.', style: muted),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('schedule-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!_isNew)
          TextButton(
            key: const Key('schedule-remove'),
            style: TextButton.styleFrom(foregroundColor: GrimoireColors.danger),
            onPressed: _busy ? null : _remove,
            child: const Text('Remove schedule'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('schedule-save'),
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }

  /// Which zone the days and time are in. A schedule written elsewhere can
  /// stay in its zone or move to this computer's.
  Widget _zoneRow(TextStyle? muted) {
    final saved = _savedZone;
    final local = _localZone;
    if (saved != null && local != null && saved != local) {
      return Row(
        children: [
          Text('Time zone', style: muted),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String>(
              key: const Key('schedule-zone'),
              isExpanded: true,
              value: _draft.timezone,
              items: [
                DropdownMenuItem(
                  value: saved,
                  child: Text('$saved (as saved)', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: local,
                  child: Text(
                    '$local (this ${ref.read(appHostProvider).device})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (zone) => _set(_draft.copyWith(timezone: () => zone)),
            ),
          ),
        ],
      );
    }
    final zone = _draft.timezone;
    return Text(
      zone == null
          ? "Times are saved without a time zone: this ${ref.read(appHostProvider).device}'s could not be read."
          : 'Days and times are in $zone.',
      style: muted,
    );
  }
}

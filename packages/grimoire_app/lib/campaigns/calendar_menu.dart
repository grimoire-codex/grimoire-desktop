import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/open_url.dart';
import '../widgets/save_file.dart';
import 'campaign_providers.dart';

/// Taking a schedule into a calendar app: a one-off .ics file of one
/// campaign, or a live feed link. Without [campaign] it offers only the feed
/// of every campaign the user is in, for the campaigns list.
class CalendarMenu extends ConsumerWidget {
  const CalendarMenu({super.key, this.campaign});

  final CampaignOut? campaign;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final c = campaign!;
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await client.campaignCalendarFile(c.id);
      final path = await ref.read(saveBytesProvider)(
        '${safeFileName(c.name, fallback: 'campaign')}.ics',
        bytes,
      );
      if (path != null) messenger.showSnackBar(SnackBar(content: Text('Saved to $path')));
    } on Exception catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Download failed: ${describeError(e)}')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<String>(
    key: const Key('calendar-menu'),
    tooltip: 'Calendar',
    onSelected: (choice) => choice == 'download'
        ? _download(context, ref)
        : showDialog<void>(
            context: context,
            builder: (_) => CalendarLinksDialog(campaignId: campaign?.id),
          ),
    itemBuilder: (_) => [
      if (campaign != null)
        const PopupMenuItem(
          key: Key('calendar-download'),
          value: 'download',
          child: ListTile(
            leading: Icon(Icons.download_outlined),
            title: Text('Download .ics'),
            subtitle: Text('A one-off file of the upcoming sessions'),
          ),
        ),
      PopupMenuItem(
        key: const Key('calendar-subscribe'),
        value: 'subscribe',
        child: ListTile(
          leading: const Icon(Icons.link),
          title: const Text('Subscription link…'),
          subtitle: Text(
            campaign != null
                ? 'A live feed your calendar app keeps in sync'
                : "One live feed for every campaign you're in",
          ),
        ),
      ),
    ],
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_month_outlined, size: 16, color: GrimoireColors.textDim),
          SizedBox(width: 6),
          Text('Calendar', style: TextStyle(color: GrimoireColors.textDim)),
          Icon(Icons.arrow_drop_down, size: 18, color: GrimoireColors.textDim),
        ],
      ),
    ),
  );
}

/// The user's personal calendar feed links: making them, copying them, adding
/// them to the computer's calendar app, and turning them off.
class CalendarLinksDialog extends ConsumerStatefulWidget {
  const CalendarLinksDialog({super.key, this.campaignId});

  final String? campaignId;

  @override
  ConsumerState<CalendarLinksDialog> createState() => _CalendarLinksDialogState();
}

class _CalendarLinksDialogState extends ConsumerState<CalendarLinksDialog> {
  bool _busy = false;
  String? _error;
  String? _copied;

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 400, child: Text(body)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _change(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(client);
      ref.invalidate(calendarSubscriptionProvider);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create(bool replacing) async {
    if (replacing &&
        !await _confirm(
          'Make a new link?',
          'Calendars subscribed to your current links stop updating until you give them the new one.',
          'Make a new link',
        )) {
      return;
    }
    await _change((client) => client.createCalendarLinks(campaignId: widget.campaignId));
  }

  Future<void> _revoke() async {
    if (!await _confirm(
      'Turn off your links?',
      'Every calendar subscribed to them stops updating. You can make new ones later.',
      'Turn off',
    )) {
      return;
    }
    await _change((client) => client.revokeCalendarLinks());
  }

  Future<void> _copy(String which, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) setState(() => _copied = which);
  }

  Future<void> _addToCalendar(String url) async {
    final webcal = Uri.parse(url).replace(scheme: 'webcal');
    final opened = await ref.read(openUrlProvider)(webcal);
    if (!opened && mounted) {
      setState(() => _error = 'No calendar app took the link. Copy it and add it by hand.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(calendarSubscriptionProvider(widget.campaignId));
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: GrimoireColors.textMuted);

    Widget urlRow(String which, String title, String url) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: GrimoireColors.input,
                    border: Border.all(color: GrimoireColors.border),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SelectableText(
                    url,
                    key: Key('url-$which'),
                    maxLines: 1,
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.textDim),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                key: Key('copy-$which'),
                tooltip: _copied == which ? 'Copied' : 'Copy',
                icon: Icon(_copied == which ? Icons.check : Icons.copy, size: 18),
                onPressed: () => _copy(which, url),
              ),
              IconButton(
                key: Key('add-$which'),
                tooltip: 'Add to Calendar',
                icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                onPressed: () => _addToCalendar(url),
              ),
            ],
          ),
        ],
      ),
    );

    return AlertDialog(
      title: const Text('Subscribe in your calendar'),
      content: SizedBox(
        width: 560,
        child: AsyncBody(
          value: value,
          onRetry: () => ref.invalidate(calendarSubscriptionProvider(widget.campaignId)),
          data: (sub) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add a link to Apple Calendar, Google Calendar or Outlook. Your calendar app '
                'checks it on its own, so reschedules and cancellations show up there.',
              ),
              if (!sub.baseUrlConfigured) ...[
                const SizedBox(height: 12),
                Text(
                  "Subscription links need BASE_URL set to this server's public address. "
                  'Ask your administrator.',
                  key: const Key('calendar-base-url'),
                  style: muted,
                ),
              ] else ...[
                if (sub.campaignFeedUrl != null)
                  urlRow('campaign', 'This campaign', sub.campaignFeedUrl!),
                if (sub.feedUrl != null) urlRow('all', 'All my campaigns', sub.feedUrl!),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonal(
                      key: const Key('calendar-create'),
                      onPressed: _busy ? null : () => _create(sub.hasToken),
                      child: Text(sub.hasToken ? 'Make a new link' : 'Get a link'),
                    ),
                    if (sub.hasToken)
                      TextButton(
                        key: const Key('calendar-revoke'),
                        style: TextButton.styleFrom(foregroundColor: GrimoireColors.danger),
                        onPressed: _busy ? null : _revoke,
                        child: const Text('Turn off links'),
                      ),
                  ],
                ),
                if (sub.hasToken) ...[
                  const SizedBox(height: 12),
                  Text(
                    "These links are yours alone: they show your schedules. Don't share them; "
                    'make a new one if one leaks.',
                    style: muted,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Calendar apps can't send answers back, so set your availability here. "
                    'Each event links back to the campaign.',
                    style: muted,
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: GrimoireColors.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

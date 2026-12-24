import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

/// Links a library item to one of the user's own open campaigns, as a
/// resource, and says where it went.
Future<void> addToCampaign(
  BuildContext context, {
  required String type,
  required String id,
  required String name,
  required String? userId,
}) async {
  final added = await showDialog<String>(
    context: context,
    builder: (_) => _AddToCampaignDialog(type: type, ids: [id], name: name, userId: userId),
  );
  if (added != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text('Added to $added.')));
  }
}

/// Links several library items of one [type] to a campaign at once; ones
/// already there are skipped.
Future<void> addManyToCampaign(
  BuildContext context, {
  required String type,
  required List<String> ids,
  required String name,
  required String? userId,
}) async {
  final added = await showDialog<String>(
    context: context,
    builder: (_) => _AddToCampaignDialog(type: type, ids: ids, name: name, userId: userId),
  );
  if (added != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text('Added $name to $added.')));
  }
}

class _AddToCampaignDialog extends ConsumerStatefulWidget {
  const _AddToCampaignDialog({
    required this.type,
    required this.ids,
    required this.name,
    required this.userId,
  });

  final String type;
  final List<String> ids;
  final String name;
  final String? userId;

  @override
  ConsumerState<_AddToCampaignDialog> createState() => _AddToCampaignDialogState();
}

class _AddToCampaignDialogState extends ConsumerState<_AddToCampaignDialog> {
  String? _campaign;
  String _visibility = 'public';
  bool _busy = false;
  String? _error;

  Future<void> _add(CampaignOut c) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(activeClientProvider)!.linkCampaignResources(c.id, [
        for (final id in widget.ids)
          ResourceAdd(
            resourceType: widget.type,
            resourceId: id,
            visibility: c.isGmCampaign == true ? _visibility : 'gm',
          ),
      ]);
      ref.invalidate(campaignResourcesProvider(c.id));
      if (mounted) Navigator.pop(context, c.name);
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final campaigns = ref.watch(campaignsProvider(false));
    return AlertDialog(
      key: const Key('add-campaign-dialog'),
      title: Text('Add ${widget.name} to a campaign'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: AsyncBody(
          value: campaigns,
          onRetry: () => ref.invalidate(campaignsProvider(false)),
          data: (all) {
            // Only the campaigns this user runs and can still change.
            final mine = [
              for (final c in all)
                if (c.ownerId == widget.userId && !c.locked && !c.isArchived) c,
            ];
            if (mine.isEmpty) {
              return const Center(
                child: Text(
                  'You run no open campaigns to add it to.',
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
              );
            }
            final chosen = mine.where((c) => c.id == _campaign).firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: RadioGroup<String>(
                    groupValue: _campaign,
                    onChanged: (v) => setState(() => _campaign = v),
                    child: ListView(
                      children: [
                        for (final c in mine)
                          RadioListTile<String>(
                            key: Key('add-campaign-${c.id}'),
                            value: c.id,
                            title: Text(c.name),
                            subtitle: Text(c.isGmCampaign == true ? 'Group' : 'Personal'),
                          ),
                      ],
                    ),
                  ),
                ),
                if (chosen?.isGmCampaign == true)
                  Row(
                    children: [
                      const Text('Who sees it'),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        key: const Key('add-campaign-visibility'),
                        value: _visibility,
                        items: [
                          for (final v in resourceVisibilities)
                            DropdownMenuItem(value: v, child: Text(resourceVisibilityLabels[v]!)),
                        ],
                        onChanged: (v) => setState(() => _visibility = v!),
                      ),
                    ],
                  ),
                if (_error != null)
                  Text(
                    _error!,
                    key: const Key('add-campaign-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('add-campaign-confirm'),
          onPressed: _busy || _campaign == null
              ? null
              : () {
                  final c = campaigns.value?.where((c) => c.id == _campaign).firstOrNull;
                  if (c != null) _add(c);
                },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

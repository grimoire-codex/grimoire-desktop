import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'banner_source_picker.dart';
import 'campaign_format.dart';
import 'campaign_providers.dart';

/// The campaign's banner at 2:1, cropped to its focus. Whoever runs the
/// campaign can add, replace or remove it, and choose which slice of a tall
/// picture stays in frame.
class CampaignBanner extends ConsumerStatefulWidget {
  const CampaignBanner({super.key, required this.campaign, required this.canEdit});

  final CampaignOut campaign;
  final bool canEdit;

  @override
  ConsumerState<CampaignBanner> createState() => _CampaignBannerState();
}

class _CampaignBannerState extends ConsumerState<CampaignBanner> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(activeClientProvider);
    final c = widget.campaign;
    final image = client == null ? null : bannerImage(client, c);
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: AspectRatio(
        aspectRatio: 2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: GrimoireColors.panel,
            border: Border.all(color: GrimoireColors.border),
            borderRadius: BorderRadius.circular(10),
          ),
          child: image == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 28,
                      color: GrimoireColors.textMuted,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.canEdit ? 'Add a banner' : 'No banner',
                      style: const TextStyle(color: GrimoireColors.textMuted),
                    ),
                  ],
                )
              : Image(
                  key: const Key('campaign-banner-image'),
                  image: image,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  alignment: Alignment(0, (c.bannerFocusY.clamp(0, 100) / 50) - 1),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
        ),
      ),
    );
    if (!widget.canEdit) return box;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        children: [
          if (image == null)
            InkWell(
              key: const Key('banner-edit'),
              borderRadius: BorderRadius.circular(10),
              onTap: _openEditor,
              child: box,
            )
          else
            box,
          if (image != null)
            Positioned(
              top: 10,
              right: 10,
              child: AnimatedOpacity(
                opacity: _hover ? 1 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: FilledButton.tonalIcon(
                  key: const Key('banner-edit'),
                  onPressed: _openEditor,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                  label: const Text('Banner'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openEditor() => showDialog<void>(
    context: context,
    builder: (_) => _BannerDialog(campaignId: widget.campaign.id),
  );
}

class _BannerDialog extends ConsumerStatefulWidget {
  const _BannerDialog({required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<_BannerDialog> createState() => _BannerDialogState();
}

class _BannerDialogState extends ConsumerState<_BannerDialog> {
  bool _busy = false;
  String? _error;
  double? _focus;

  Future<void> _run(Future<void> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(client);
      campaignChanged(ref, widget.campaignId);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campaign = ref.watch(campaignProvider(widget.campaignId)).value;
    final client = ref.watch(activeClientProvider);
    final text = Theme.of(context).textTheme;
    final image = campaign == null || client == null ? null : bannerImage(client, campaign);
    final focus = _focus ?? (campaign?.bannerFocusY ?? 50).toDouble();
    return AlertDialog(
      title: const Text('Banner'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 2,
                child: ColoredBox(
                  color: GrimoireColors.panel,
                  child: image == null
                      ? const Center(
                          child: Text(
                            'No banner',
                            style: TextStyle(color: GrimoireColors.textMuted),
                          ),
                        )
                      : Image(
                          image: image,
                          fit: BoxFit.cover,
                          alignment: Alignment(0, focus / 50 - 1),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Best at 1600 × 800. A taller picture is cropped; slide to choose what stays in frame.',
              style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
            ),
            if (image != null)
              Row(
                children: [
                  const Text('Top'),
                  Expanded(
                    child: Slider(
                      key: const Key('banner-focus'),
                      value: focus,
                      max: 100,
                      divisions: 20,
                      onChanged: _busy ? null : (v) => setState(() => _focus = v),
                      onChangeEnd: (v) => _run(
                        (client) => client.setCampaignBannerFocus(widget.campaignId, v.round()),
                      ),
                    ),
                  ),
                  const Text('Bottom'),
                ],
              ),
            if (_error != null)
              Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
          ],
        ),
      ),
      actions: [
        if (campaign?.hasBanner == true)
          TextButton(
            key: const Key('banner-remove'),
            onPressed: _busy
                ? null
                : () => _run((client) => client.deleteCampaignBanner(widget.campaignId)),
            child: const Text('Remove', style: TextStyle(color: GrimoireColors.danger)),
          ),
        OutlinedButton(
          key: const Key('banner-from-library'),
          onPressed: _busy
              ? null
              : () async {
                  final source = await showDialog<BannerSource>(
                    context: context,
                    builder: (_) => BannerSourcePicker(campaignId: widget.campaignId),
                  );
                  if (source == null) return;
                  await _run(
                    (client) => client.setCampaignBannerFromSource(
                      widget.campaignId,
                      sourceType: source.type,
                      sourceId: source.id,
                    ),
                  );
                },
          child: const Text('From Grimoire…'),
        ),
        OutlinedButton(
          key: const Key('banner-upload'),
          onPressed: _busy
              ? null
              : () async {
                  final picked = await ref.read(imagePickerProvider)();
                  if (picked == null) return;
                  await _run((client) => client.uploadCampaignBanner(widget.campaignId, picked));
                },
          child: Text(campaign?.hasBanner == true ? 'Replace with a file…' : 'From a file…'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    );
  }
}

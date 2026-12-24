import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import '../widgets/grimoire_image.dart';
import '../widgets/pick_image.dart';
import 'sheet_controller.dart';

/// A character's portrait image, framed the way the player chose (focus
/// point and zoom), from any client.
ImageProvider? portraitImage(
  GrimoireClient client,
  String characterId,
  String? path,
  int? version,
) {
  if (path == null || path.isEmpty) return null;
  return GrimoireImage(
    'character/$characterId/portrait/${version ?? ''}',
    () => client.characterPortrait(characterId, version: version),
  );
}

/// The portrait drawn with its crop: `object-position` x/y and a zoom about that point.
class FramedPortrait extends StatelessWidget {
  const FramedPortrait({
    super.key,
    required this.image,
    this.crop,
    this.placeholderIcon = Icons.person_outline,
  });

  final ImageProvider? image;
  final PortraitCrop? crop;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: GrimoireColors.card,
      child: Center(child: Icon(placeholderIcon, size: 36, color: GrimoireColors.textMuted)),
    );
    if (image == null) return placeholder;
    final x = ((crop?.x ?? 50) / 50) - 1;
    final y = ((crop?.y ?? 50) / 50) - 1;
    final zoom = (crop?.zoom ?? 1).clamp(1, 4).toDouble();
    final align = Alignment(x.clamp(-1, 1).toDouble(), y.clamp(-1, 1).toDouble());
    return ClipRect(
      child: Transform.scale(
        scale: zoom,
        alignment: align,
        child: Image(
          image: image!,
          fit: BoxFit.cover,
          alignment: align,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => placeholder,
        ),
      ),
    );
  }
}

/// The open character's portrait, with Add/Replace/Remove for its owner.
class CharacterPortrait extends StatefulWidget {
  const CharacterPortrait({super.key, required this.controller, this.large = false});

  final SheetController controller;
  final bool large;

  @override
  State<CharacterPortrait> createState() => _CharacterPortraitState();
}

class _CharacterPortraitState extends State<CharacterPortrait> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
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
    final c = widget.controller;
    final d = c.detail;
    if (d == null) return const SizedBox.shrink();
    final image = portraitImage(c.client, d.id, d.portraitPath, d.portraitVersion);
    final framed = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: FramedPortrait(image: image, crop: d.portraitCrop),
    );
    if (!d.owned) return framed;
    return Stack(
      fit: StackFit.expand,
      children: [
        framed,
        Positioned(
          right: 4,
          bottom: 4,
          child: PopupMenuButton<String>(
            tooltip: 'Portrait',
            enabled: !_busy,
            icon: const Icon(Icons.edit, size: 16),
            style: IconButton.styleFrom(
              backgroundColor: GrimoireColors.panel.withValues(alpha: 0.85),
            ),
            onSelected: (choice) => _run(() async {
              if (choice == 'set') {
                final upload = await pickImage();
                if (upload == null) return;
                await c.client.uploadCharacterPortrait(d.id, upload);
              } else {
                await c.client.deleteCharacterPortrait(d.id);
              }
              await c.refresh();
            }),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'set',
                child: Text(image == null ? 'Add portrait…' : 'Replace portrait…'),
              ),
              if (image != null)
                const PopupMenuItem(value: 'remove', child: Text('Remove portrait')),
            ],
          ),
        ),
      ],
    );
  }
}

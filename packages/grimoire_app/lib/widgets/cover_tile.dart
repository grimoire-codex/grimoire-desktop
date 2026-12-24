import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// A cover with a title underneath, for system and book grids.
class CoverTile extends StatefulWidget {
  const CoverTile({
    super.key,
    required this.title,
    required this.image,
    required this.onTap,
    this.subtitle,
    this.placeholderIcon = Icons.menu_book_outlined,
    this.badge,
    this.corner,
    this.progress,
  });

  final String title;
  final String? subtitle;
  final ImageProvider? image;
  final IconData placeholderIcon;
  final VoidCallback onTap;

  /// A label over the cover's top left ("System collection").
  final String? badge;

  /// A control over the cover's top right (a favorite heart).
  final Widget? corner;

  /// How far through it the reader is, 0 to 1, as a bar along the cover's foot.
  final double? progress;

  @override
  State<CoverTile> createState() => _CoverTileState();
}

class _CoverTileState extends State<CoverTile> {
  bool _hover = false;

  Widget _cover(Widget placeholder) => AnimatedContainer(
    duration: const Duration(milliseconds: 120),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: _hover ? GrimoireColors.accent : GrimoireColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: widget.image == null
        ? placeholder
        : Image(
            image: widget.image!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
            frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : placeholder,
          ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final placeholder = ColoredBox(
      color: GrimoireColors.card,
      child: Center(child: Icon(widget.placeholderIcon, size: 40, color: GrimoireColors.textMuted)),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: widget.title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _cover(placeholder),
                    if (widget.badge != null)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: GrimoireColors.bgDeep.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            widget.badge!,
                            style: const TextStyle(fontSize: 11, color: GrimoireColors.accent),
                          ),
                        ),
                      ),
                    if (widget.corner != null) Positioned(right: 2, top: 2, child: widget.corner!),
                    if (widget.progress case final p?)
                      Positioned(
                        left: 1,
                        right: 1,
                        bottom: 1,
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(5)),
                          child: LinearProgressIndicator(
                            key: const Key('reading-progress'),
                            value: p,
                            minHeight: 3,
                            backgroundColor: GrimoireColors.bgDeep,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // Room for two lines of title and one of subtitle, whatever the
              // title, so every cover in a row is the same height.
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(58),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: _hover ? GrimoireColors.accentBright : GrimoireColors.text,
                      ),
                    ),
                    if (widget.subtitle != null)
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

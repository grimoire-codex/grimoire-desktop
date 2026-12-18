import 'package:flutter/material.dart';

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
  });

  final String title;
  final String? subtitle;
  final ImageProvider? image;
  final IconData placeholderIcon;
  final VoidCallback onTap;

  @override
  State<CoverTile> createState() => _CoverTileState();
}

class _CoverTileState extends State<CoverTile> {
  bool _hover = false;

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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _hover ? GrimoireColors.accent : GrimoireColors.border,
                    ),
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
                          frameBuilder: (_, child, frame, sync) =>
                              sync || frame != null ? child : placeholder,
                        ),
                ),
              ),
              const SizedBox(height: 6),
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
      ),
    );
  }
}

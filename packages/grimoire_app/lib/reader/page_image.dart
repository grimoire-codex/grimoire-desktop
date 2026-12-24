import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// One rendered page, with a numbered placeholder while it loads and a retry if it fails.
class PageImage extends StatefulWidget {
  const PageImage({super.key, required this.image, required this.pageNumber});

  final ImageProvider image;
  final int pageNumber;

  @override
  State<PageImage> createState() => _PageImageState();
}

class _PageImageState extends State<PageImage> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    Widget placeholder(Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        color: GrimoireColors.card,
        border: Border.all(color: GrimoireColors.border),
      ),
      child: Center(child: child),
    );
    return Image(
      key: ValueKey(_attempt),
      image: widget.image,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Page ${widget.pageNumber}',
      frameBuilder: (_, child, frame, sync) =>
          sync || frame != null ? child : placeholder(Text('${widget.pageNumber}', style: muted)),
      errorBuilder: (_, _, _) => placeholder(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Page ${widget.pageNumber} didn't load", style: muted),
            TextButton(
              onPressed: () {
                imageCache.evict(widget.image);
                setState(() => _attempt++);
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

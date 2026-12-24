import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// A picture to pan and zoom: by dragging, the scroll wheel or a pinch, or the
/// buttons in its corner. [placeholder] (a thumbnail, say) shows until it
/// arrives; [error] says so when it can't be loaded.
class ZoomImage extends StatefulWidget {
  const ZoomImage({
    super.key,
    required this.image,
    this.placeholder,
    required this.error,
    this.fit = BoxFit.contain,
  });

  final ImageProvider image;
  final ImageProvider? placeholder;
  final String error;

  /// How the picture fits the view: whole and as large as fits, or no larger
  /// than it is ([BoxFit.scaleDown]) for a small one like a token.
  final BoxFit fit;

  @override
  State<ZoomImage> createState() => _ZoomImageState();
}

class _ZoomImageState extends State<ZoomImage> {
  final _view = TransformationController();
  static const _min = 1.0, _max = 8.0;
  Size _size = Size.zero;

  @override
  void didUpdateWidget(ZoomImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another picture (a PDF's next page) starts fitted to the view.
    if (oldWidget.image != widget.image) _view.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Zooms by [factor] about the middle of the view.
  void _zoom(double factor) {
    final m = _view.value.clone();
    final scale = m.getMaxScaleOnAxis();
    final target = (scale * factor).clamp(_min, _max);
    final f = target / scale;
    final c = Offset(_size.width / 2, _size.height / 2);
    final next = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(f, f, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1)
      ..multiply(m);
    // Keep the picture over the view: no empty margin past its edges.
    final s = next.getMaxScaleOnAxis();
    final t = next.getTranslation();
    final x = t.x.clamp(_size.width * (1 - s), 0.0);
    final y = t.y.clamp(_size.height * (1 - s), 0.0);
    next.setTranslationRaw(x, y, 0);
    _view.value = target == _min ? Matrix4.identity() : next;
  }

  Widget _waiting() => KeyedSubtree(
    key: const Key('zoom-waiting'),
    child: widget.placeholder == null
        ? _spinner
        : Image(
            image: widget.placeholder!,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _spinner,
          ),
  );

  static const _spinner = Center(child: CircularProgressIndicator());

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      return Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            key: const Key('zoom-viewer'),
            transformationController: _view,
            minScale: _min,
            maxScale: _max,
            child: SizedBox.fromSize(
              size: _size,
              child: Image(
                key: const Key('zoom-image'),
                image: widget.image,
                fit: widget.fit,
                gaplessPlayback: true,
                frameBuilder: (_, child, frame, sync) =>
                    frame == null && !sync ? _waiting() : child,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    widget.error,
                    key: const Key('zoom-error'),
                    style: const TextStyle(color: GrimoireColors.textMuted),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Material(
              color: GrimoireColors.card,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('zoom-out'),
                    tooltip: 'Zoom out',
                    onPressed: () => _zoom(1 / 1.5),
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  IconButton(
                    key: const Key('zoom-reset'),
                    tooltip: 'Fit to view',
                    onPressed: () => _view.value = Matrix4.identity(),
                    icon: const Icon(Icons.fit_screen, size: 18),
                  ),
                  IconButton(
                    key: const Key('zoom-in'),
                    tooltip: 'Zoom in',
                    onPressed: () => _zoom(1.5),
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

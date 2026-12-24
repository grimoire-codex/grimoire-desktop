import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import 'campaign_icons.dart';

/// How far a map page's picture zooms in.
const mapMaxScale = 8.0;

/// What a pin's spot on the map is called while it is drawn: its saved place,
/// or where it is being dragged or nudged to.
typedef PinSpot = ({double x, double y});

/// A map page's picture, which pans and zooms, with its pins on top.
///
/// Drag to pan; zoom with the scroll wheel, a pinch, or the buttons in the
/// corner. While [editing], a click on the map adds a pin there, and a pin can
/// be dragged to a new spot, or focused and moved with the arrow keys (Shift
/// for bigger steps). Pins are placed at fractions of the picture, so they
/// keep their places at any zoom and on a copy of the map at another size.
class MapCanvas extends StatefulWidget {
  const MapCanvas({
    super.key,
    required this.image,
    required this.label,
    required this.pins,
    required this.height,
    this.editing = false,
    this.selectedId,
    required this.onTapPin,
    required this.onAdd,
    required this.onMove,
  });

  final ImageProvider image;

  /// What the picture shows, for screen readers.
  final String label;
  final List<WikiMapPinOut> pins;
  final double height;
  final bool editing;
  final String? selectedId;

  /// A pin was clicked (or activated from the keyboard).
  final void Function(WikiMapPinOut pin) onTapPin;
  final void Function(double x, double y) onAdd;
  final void Function(String pinId, double x, double y) onMove;

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas> {
  final _view = TransformationController();
  final _box = GlobalKey();
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ui.Image? _picture;
  bool _failed = false;

  /// A pin being dragged or nudged, where it is now.
  ({String id, PinSpot at})? _live;

  /// The picture's place in the unzoomed canvas.
  Rect _rect = Rect.zero;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
      _view.value = Matrix4.identity();
      _resolve();
    }
  }

  @override
  void dispose() {
    _stopListening();
    _view.dispose();
    super.dispose();
  }

  void _stopListening() {
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
  }

  void _resolve() {
    _stopListening();
    _picture = null;
    _failed = false;
    final stream = widget.image.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) {
        if (mounted) setState(() => _picture = info.image);
      },
      onError: (_, _) {
        if (mounted) setState(() => _failed = true);
      },
    );
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  /// The current zoom.
  double get scale => _view.value.getMaxScaleOnAxis();

  /// Zooms by [factor] about the middle of the canvas, keeping the map
  /// covering it. Back at 1 it snaps home.
  void zoom(double factor) {
    final now = scale;
    final next = (now * factor).clamp(1.0, mapMaxScale);
    if (next <= 1.0) {
      _view.value = Matrix4.identity();
      return;
    }
    final c = _size.center(Offset.zero);
    final ratio = next / now;
    final m = _view.value;
    var tx = c.dx - (c.dx - m.storage[12]) * ratio;
    var ty = c.dy - (c.dy - m.storage[13]) * ratio;
    tx = tx.clamp(_size.width - _size.width * next, 0.0);
    ty = ty.clamp(_size.height - _size.height * next, 0.0);
    _view.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(next, next, 1, 1);
  }

  PinSpot? _fraction(Offset local) {
    if (_rect.isEmpty) return null;
    return (
      x: ((local.dx - _rect.left) / _rect.width).clamp(0.0, 1.0),
      y: ((local.dy - _rect.top) / _rect.height).clamp(0.0, 1.0),
    );
  }

  /// A point on the screen as a spot on the map.
  PinSpot? _fromGlobal(Offset global) {
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final inverse = Matrix4.inverted(_view.value);
    return _fraction(MatrixUtils.transformPoint(inverse, box.globalToLocal(global)));
  }

  Offset _onScreen(PinSpot at) => MatrixUtils.transformPoint(
    _view.value,
    Offset(_rect.left + at.x * _rect.width, _rect.top + at.y * _rect.height),
  );

  void _tapMap(TapUpDetails d) {
    if (!widget.editing) return;
    final p = d.localPosition;
    if (!_rect.contains(p)) return;
    final at = _fraction(p)!;
    widget.onAdd(at.x, at.y);
  }

  void _drop(WikiMapPinOut pin) {
    final live = _live;
    setState(() => _live = null);
    if (live == null || live.id != pin.id) return;
    if (live.at.x != pin.x || live.at.y != pin.y) widget.onMove(pin.id, live.at.x, live.at.y);
  }

  KeyEventResult _nudge(WikiMapPinOut pin, KeyEvent event) {
    if (!widget.editing || (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final (dx, dy) = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      _ => (0, 0),
    };
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    final from = _live?.id == pin.id ? _live!.at : (x: pin.x, y: pin.y);
    final big = HardwareKeyboard.instance.isShiftPressed;
    setState(() => _live = (id: pin.id, at: nudgePin(from, dx, dy, big: big)));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('map-canvas'),
    height: widget.height,
    decoration: BoxDecoration(
      color: GrimoireColors.panel,
      border: Border.all(color: GrimoireColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final picture = _picture;
        if (_failed) {
          return const Center(
            child: Text(
              "This map couldn't be loaded.",
              style: TextStyle(color: GrimoireColors.textMuted),
            ),
          );
        }
        if (picture == null) return const Center(child: CircularProgressIndicator());
        final fit = math.min(_size.width / picture.width, _size.height / picture.height);
        final fitted = Size(picture.width * fit, picture.height * fit);
        _rect = Alignment.center.inscribe(fitted, Offset.zero & _size);
        return MouseRegion(
          cursor: widget.editing ? SystemMouseCursors.precise : MouseCursor.defer,
          child: Stack(
            key: _box,
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _view,
                  minScale: 1,
                  maxScale: mapMaxScale,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: _tapMap,
                    child: SizedBox.fromSize(
                      size: _size,
                      child: Stack(
                        children: [
                          Positioned.fromRect(
                            rect: _rect,
                            child: Semantics(
                              image: true,
                              label: widget.label,
                              child: RawImage(image: picture, fit: BoxFit.fill),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _view,
                builder: (context, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [for (final pin in widget.pins) _marker(pin)],
                ),
              ),
              Positioned(top: 8, right: 8, child: _zoomButtons()),
            ],
          ),
        );
      },
    ),
  );

  Widget _marker(WikiMapPinOut pin) {
    final at = _live?.id == pin.id ? _live!.at : (x: pin.x, y: pin.y);
    final p = _onScreen(at);
    final editing = widget.editing;
    return Positioned(
      left: p.dx - 15,
      top: p.dy - 15,
      child: Focus(
        onKeyEvent: (_, e) => _nudge(pin, e),
        // A nudged pin is saved once focus leaves it, not on every press.
        onFocusChange: (has) {
          if (!has) _drop(pin);
        },
        child: GestureDetector(
          onPanStart: editing
              ? (d) => setState(() => _live = (id: pin.id, at: _fromGlobal(d.globalPosition)!))
              : null,
          onPanUpdate: editing
              ? (d) {
                  final at = _fromGlobal(d.globalPosition);
                  if (at != null) setState(() => _live = (id: pin.id, at: at));
                }
              : null,
          onPanEnd: editing ? (_) => _drop(pin) : null,
          onPanCancel: editing ? () => setState(() => _live = null) : null,
          child: PinMarker(
            key: Key('pin-${pin.id}'),
            pin: pin,
            selected: pin.id == widget.selectedId,
            editing: editing,
            onTap: () => widget.onTapPin(pin),
          ),
        ),
      ),
    );
  }

  Widget _zoomButtons() {
    Widget button(String key, IconData icon, String tip, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Material(
        color: GrimoireColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: GrimoireColors.border),
        ),
        child: IconButton(
          key: Key(key),
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          iconSize: 16,
          onPressed: onTap,
          icon: Icon(icon),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button('map-zoom-in', Icons.add, 'Zoom in', () => zoom(1.4)),
        button('map-zoom-out', Icons.remove, 'Zoom out', () => zoom(1 / 1.4)),
        button(
          'map-zoom-reset',
          Icons.fit_screen_outlined,
          'Show the whole map',
          () => _view.value = Matrix4.identity(),
        ),
      ],
    );
  }
}

/// How a pin is described: its name, the note it opens when that differs,
/// and whether players see it.
String pinLabel(WikiMapPinOut pin) => [
  if (pinName(pin).isEmpty) 'Unnamed pin' else pinName(pin),
  if (pin.targetTitle != null && pin.targetTitle != pinName(pin)) pin.targetTitle!,
  if (pin.visibility == 'gm') 'GM only',
  if (pin.targetPageId == null) 'not linked',
].join(' – ');

/// One pin: a round marker with the icon of the pin, or of the note it opens.
/// A pin linking nowhere is hollow; a GM-only one has a dashed rim and an
/// eye-off badge, so the kinds differ by more than colour.
class PinMarker extends StatelessWidget {
  const PinMarker({
    super.key,
    required this.pin,
    required this.selected,
    required this.editing,
    required this.onTap,
  });

  final WikiMapPinOut pin;
  final bool selected;
  final bool editing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gmOnly = pin.visibility == 'gm';
    final linked = pin.targetPageId != null;
    final ownIcon = (pin.icon ?? '').isNotEmpty;
    return Tooltip(
      message: pinLabel(pin),
      child: Semantics(
        button: true,
        selected: editing && selected,
        label: pinLabel(pin),
        excludeSemantics: true,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _PinRim(
                    fill: linked ? GrimoireColors.card : Colors.transparent,
                    rim: selected ? GrimoireColors.accent : GrimoireColors.text,
                    dashed: gmOnly,
                    glow: selected,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      mouseCursor: editing ? SystemMouseCursors.grab : SystemMouseCursors.click,
                      onTap: onTap,
                      child: Center(
                        child: CampaignIcon(
                          ownIcon ? pin.icon : pin.targetIcon,
                          color: ownIcon ? pin.iconColor : pin.targetIconColor,
                          fallback: Icons.place_outlined,
                          size: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (gmOnly)
                Positioned(
                  top: -7,
                  right: -7,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: GrimoireColors.card,
                      shape: BoxShape.circle,
                      border: Border.all(color: GrimoireColors.border),
                    ),
                    child: const Icon(
                      Icons.visibility_off_outlined,
                      size: 10,
                      color: GrimoireColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinRim extends CustomPainter {
  const _PinRim({required this.fill, required this.rim, required this.dashed, required this.glow});

  final Color fill;
  final Color rim;
  final bool dashed;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 1;
    if (glow) {
      canvas.drawCircle(
        c,
        r + 3,
        Paint()
          ..color = rim.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    } else {
      canvas.drawCircle(c.translate(0, 2), r, Paint()..color = const Color(0x55000000));
    }
    canvas.drawCircle(c, r, Paint()..color = fill);
    final stroke = Paint()
      ..color = rim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (!dashed) {
      canvas.drawCircle(c, r, stroke);
      return;
    }
    const dashes = 10;
    const sweep = math.pi * 2 / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), i * sweep, sweep * 0.55, false, stroke);
    }
  }

  @override
  bool shouldRepaint(_PinRim old) =>
      old.fill != fill || old.rim != rim || old.dashed != dashed || old.glow != glow;
}

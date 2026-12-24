import 'package:material_ui/material_ui.dart';

/// One piece of a flowing sheet: a widget and how much room it takes.
class FlowItem {
  const FlowItem(
    this.widget, {
    this.width,
    this.full = false,
    this.line = false,
    this.caption = false,
  });

  /// Starts its own line and takes all of it (a section, a list, a paragraph).
  const FlowItem.full(this.widget) : width = null, full = true, line = false, caption = false;

  /// Starts its own line but is only as wide as it needs (a heading).
  const FlowItem.line(this.widget) : width = null, full = false, line = true, caption = false;

  final Widget widget;

  /// Fixed width; null (and not [full]) means "as wide as it needs".
  final double? width;
  final bool full;
  final bool line;

  /// Just text: a caption that can pair with the control it labels.
  final bool caption;

  /// A control or value, as opposed to text or a heading.
  bool get isControl => !caption && !line && !full;
}

/// Lays items out the way the sheet reads: side by side while they fit,
/// full-width ones on their own line.
class SheetFlow extends StatelessWidget {
  const SheetFlow(this.items, {super.key, this.spacing = 12});

  final List<FlowItem> items;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length == 1 && items.single.full) return items.single.widget;
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: spacing,
        runSpacing: spacing,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final item in items)
            if (item.full)
              SizedBox(width: box.maxWidth, child: item.widget)
            else if (item.line)
              SizedBox(
                width: box.maxWidth,
                child: Align(alignment: Alignment.centerLeft, child: item.widget),
              )
            else if (item.width != null)
              SizedBox(width: item.width!.clamp(0, box.maxWidth), child: item.widget)
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth),
                child: item.widget,
              ),
        ],
      ),
    );
  }
}

/// A small group laid out by its contents rather than the page: headings on
/// their own lines, everything else side by side, wrapping if it must.
class CompactBlock extends StatelessWidget {
  const CompactBlock(this.items, {super.key});

  final List<FlowItem> items;

  @override
  Widget build(BuildContext context) {
    final segments = <Widget>[];
    var run = <Widget>[];
    void flush() {
      if (run.isEmpty) return;
      segments.add(
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: run,
        ),
      );
      run = [];
    }

    for (final item in items) {
      if (item.line || item.full) {
        flush();
        segments.add(item.widget);
      } else {
        run.add(item.width != null ? SizedBox(width: item.width, child: item.widget) : item.widget);
      }
    }
    flush();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: segments,
    );
  }
}

import 'package:material_ui/material_ui.dart';

/// Below this width a screen is laid out for a phone: one thing at a time,
/// where a window sets them side by side.
const phoneLayoutBelow = 700.0;

/// Whether the screen is a phone's width, whichever app it's in.
bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < phoneLayoutBelow;

/// The space either side of a page: [wide] in a window, less on a phone.
double pageInset(BuildContext context, {double wide = 28}) => isCompact(context) ? 16 : wide;

/// A page's title with its actions across from it, or under it on a phone.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.beside, this.actions = const []});

  final String title;

  /// Next to the title: a count, usually.
  final Widget? beside;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: Theme.of(context).textTheme.headlineSmall);
    final inset = pageInset(context);
    if (isCompact(context)) {
      return Padding(
        padding: EdgeInsets.fromLTRB(inset, 12, inset, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [heading, ?beside],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 20, inset, 12),
      child: Row(
        children: [
          heading,
          if (beside != null) ...[const SizedBox(width: 12), Flexible(child: beside!)],
          const Spacer(),
          for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// A list beside what is picked from it. A phone shows one or the other: the
/// list, until something is [open].
class ListAndDetail extends StatelessWidget {
  const ListAndDetail({
    super.key,
    required this.listWidth,
    required this.list,
    required this.detail,
    required this.open,
  });

  final double listWidth;
  final Widget list;
  final Widget detail;
  final bool open;

  @override
  Widget build(BuildContext context) {
    if (isCompact(context)) return open ? detail : list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: listWidth, child: list),
        const VerticalDivider(width: 1),
        Expanded(child: detail),
      ],
    );
  }
}

/// A heading with controls across from it. On a phone they go under it, so
/// neither squeezes the other.
class HeadingRow extends StatelessWidget {
  const HeadingRow({
    super.key,
    required this.heading,
    required this.controls,
    this.align = CrossAxisAlignment.center,
  });

  final Widget heading;
  final List<Widget> controls;

  /// How the two line up side by side.
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    if (!isCompact(context)) {
      return Row(
        crossAxisAlignment: align,
        children: [
          Expanded(child: heading),
          ...controls,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading,
        if (controls.isNotEmpty) Wrap(children: controls),
      ],
    );
  }
}

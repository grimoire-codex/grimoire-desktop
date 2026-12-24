import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../library/browse_providers.dart' show onServerProvider;
import '../library/library_prefs.dart';
import '../library/library_providers.dart';
import '../library/library_repository.dart';
import '../library/reading.dart';
import '../share/share_links.dart';
import '../widgets/open_url.dart';
import 'contents_panel.dart';
import 'page_image.dart';
import '../offline/offline_button.dart';
import '../offline/offline_items.dart';
import '../offline/reachability.dart';
import 'local_page_image.dart';

/// The preference that turns pages up and down instead of sideways.
const swipeUpPref = 'reader-swipe-up';

/// Reads a book on a touch screen: one page at a time, swiped or tapped
/// through, pinched to zoom, with the controls out of the way until a tap in
/// the middle asks for them.
class PhoneReader extends ConsumerStatefulWidget {
  const PhoneReader({super.key, required this.book, this.initialPage});

  final BookDetail book;
  final int? initialPage;

  @override
  ConsumerState<PhoneReader> createState() => _PhoneReaderState();
}

class _PhoneReaderState extends ConsumerState<PhoneReader> {
  late final PageController _pages;
  late int _page;
  bool _controls = true;
  bool _zoomed = false;

  int get _pageCount => widget.book.pageCount!;

  ({String type, String id}) get _item => (type: 'book', id: widget.book.id);

  @override
  void initState() {
    super.initState();
    final left = ref.read(readingProvider).pages[widget.book.id];
    _page = (widget.initialPage ?? left ?? 1).clamp(1, _pageCount);
    _pages = PageController(initialPage: _page - 1);
    final progress = ref.read(readingProvider.notifier);
    Future.microtask(() => progress.opened(widget.book));
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetch());
  }

  @override
  void dispose() {
    _pages.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _showControls(bool show) {
    setState(() => _controls = show);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        show ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
  }

  void _turned(int index) {
    setState(() {
      _page = index + 1;
      _zoomed = false;
    });
    ref.read(readingProvider.notifier).turned(widget.book.id, _page);
    _prefetch();
  }

  /// Fetches the pages either side, so a swipe lands on one already drawn.
  void _prefetch() {
    final library = mounted ? ref.read(activeLibraryProvider) : null;
    if (library == null) return;
    final width = MediaQuery.sizeOf(context).width;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    for (final page in [_page + 1, _page + 2, _page - 1]) {
      if (page < 1 || page > _pageCount) continue;
      unawaited(
        precacheImage(
          library.page(widget.book, page, width: width, pixelRatio: ratio),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _goTo(int page) => _pages.jumpToPage(page.clamp(1, _pageCount) - 1);

  /// A tap near an edge turns the page; one in the middle shows or hides the
  /// controls. A zoomed page only does the latter, so panning to an edge and
  /// tapping there can't lose the place.
  void _tapped(double fraction) {
    const turn = Duration(milliseconds: 220);
    if (_zoomed || (fraction >= 0.25 && fraction <= 0.75)) {
      _showControls(!_controls);
    } else if (fraction < 0.25) {
      unawaited(_pages.previousPage(duration: turn, curve: Curves.easeOut));
    } else {
      unawaited(_pages.nextPage(duration: turn, curve: Curves.easeOut));
    }
  }

  void _close() => context.canPop() ? context.pop() : context.go('/library');

  Future<void> _askForPage() async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) => _GoToPage(page: _page, pageCount: _pageCount),
    );
    if (page != null && mounted) _goTo(page);
  }

  void _openContents() {
    final toc = ref.read(tocProvider(widget.book.id)).value ?? const <TocEntry>[];
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: GrimoireColors.sidebar,
        builder: (sheet) => SizedBox(
          height: MediaQuery.sizeOf(sheet).height * 0.75,
          child: ContentsPanel(
            bookId: widget.book.id,
            toc: toc,
            bookmarks: ref.read(onServerProvider),
            currentPage: _page,
            onSelect: (page) {
              Navigator.of(sheet).pop();
              _goTo(page);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(activeLibraryProvider);
    // Read ahead, so Contents opens with the outline in it.
    ref.watch(tocProvider(widget.book.id));
    // Pages come from this device once the server stops answering.
    ref.watch(reachabilityProvider);
    final kept = ref.watch(offlineItemProvider(_item));
    final upward = ref.watch(libraryPrefsProvider)[swipeUpPref] == true;
    if (library == null) return const SizedBox.shrink();
    final here =
        kept != null && library.page(widget.book, 1, width: 1, pixelRatio: 1) is LocalPageImage;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            key: const Key('reader-pages'),
            controller: _pages,
            scrollDirection: upward ? Axis.vertical : Axis.horizontal,
            // A zoomed page is dragged about instead of turned.
            physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
            itemCount: _pageCount,
            onPageChanged: _turned,
            itemBuilder: (_, i) => ZoomablePage(
              key: ValueKey(i),
              library: library,
              book: widget.book,
              page: i + 1,
              onZoomed: (z) {
                if (z != _zoomed && i + 1 == _page) setState(() => _zoomed = z);
              },
              onTap: _tapped,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _Slide(
              shown: _controls,
              away: const Offset(0, -1),
              child: _topBar(library, upward),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _Slide(shown: _controls, away: const Offset(0, 1), child: _bottomBar(here)),
          ),
        ],
      ),
    );
  }

  Widget _topBar(LibraryRepository library, bool upward) {
    final link = library.externalLink(widget.book);
    final system = widget.book.gameSystem?.name;
    return Material(
      color: Colors.black.withValues(alpha: 0.8),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: _close),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (system != null)
                      Text(
                        system,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('reader-contents'),
                tooltip: 'Contents and bookmarks',
                icon: const Icon(Icons.toc),
                onPressed: _openContents,
              ),
              PopupMenuButton<VoidCallback>(
                key: const Key('reader-menu'),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: _askForPage, child: const Text('Go to page…')),
                  PopupMenuItem(
                    value: () => ref.read(libraryPrefsProvider.notifier).set(swipeUpPref, !upward),
                    child: Text(upward ? 'Swipe sideways' : 'Swipe up and down'),
                  ),
                  if (ref.read(canKeepOfflineProvider))
                    PopupMenuItem(
                      value: () => toggleOffline(
                        context,
                        ref,
                        type: 'book',
                        id: widget.book.id,
                        title: widget.book.title,
                      ),
                      child: Text(offlineLabel(ref.read(offlineItemProvider(_item)))),
                    ),
                  if (ref.read(canShareProvider))
                    PopupMenuItem(
                      value: () => showShareDialog(
                        context,
                        type: 'book',
                        id: widget.book.id,
                        title: widget.book.title,
                      ),
                      child: const Text('Share link'),
                    ),
                  if (link != null)
                    PopupMenuItem(
                      value: () => unawaited(ref.read(openUrlProvider)(link)),
                      child: Text(library.externalLinkLabel),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(bool here) => Material(
    color: Colors.black.withValues(alpha: 0.8),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
        child: Row(
          children: [
            if (here)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Tooltip(
                  message: 'Reading the copy on this device',
                  child: Icon(
                    Icons.offline_pin_outlined,
                    key: Key('reading-offline'),
                    size: 18,
                    color: GrimoireColors.textMuted,
                  ),
                ),
              ),
            Expanded(
              child: _pageCount > 1
                  ? _PageSlider(page: _page, pageCount: _pageCount, onSeek: _goTo)
                  : const SizedBox(height: 48),
            ),
            TextButton(
              key: const Key('reader-page'),
              onPressed: _askForPage,
              child: Text('$_page / $_pageCount'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One page that can be pinched or double-tapped larger. Past a quarter larger
/// it asks for a sharper picture, keeping the one shown until that arrives.
class ZoomablePage extends StatefulWidget {
  const ZoomablePage({
    super.key,
    required this.library,
    required this.book,
    required this.page,
    required this.onZoomed,
    required this.onTap,
  });

  final LibraryRepository library;
  final BookDetail book;
  final int page;
  final ValueChanged<bool> onZoomed;

  /// A single tap, by where it landed across the page: 0 at the left, 1 at the right.
  final ValueChanged<double> onTap;

  @override
  State<ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<ZoomablePage> {
  static const _doubleTapScale = 2.5;

  final _view = TransformationController();
  double _scale = 1;
  Offset _tapAt = Offset.zero;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _settle() {
    final scale = _view.value.getMaxScaleOnAxis();
    if ((scale - _scale).abs() > 0.05) setState(() => _scale = scale);
    widget.onZoomed(scale > 1.01);
  }

  void _doubleTapped() {
    if (_view.value.getMaxScaleOnAxis() > 1.01) {
      _view.value = Matrix4.identity();
    } else {
      const s = _doubleTapScale;
      _view.value = Matrix4.identity()
        ..translateByDouble(-_tapAt.dx * (s - 1), -_tapAt.dy * (s - 1), 0, 1)
        ..scaleByDouble(s, s, 1, 1);
    }
    _settle();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      return GestureDetector(
        onTapUp: (d) => widget.onTap(d.localPosition.dx / size.width),
        onDoubleTapDown: (d) => _tapAt = d.localPosition,
        onDoubleTap: _doubleTapped,
        child: InteractiveViewer(
          transformationController: _view,
          maxScale: 6,
          onInteractionEnd: (_) => _settle(),
          child: SizedBox.fromSize(
            size: size,
            child: Center(
              child: PageImage(
                image: widget.library.page(
                  widget.book,
                  widget.page,
                  width: size.width * (_scale > 1.25 ? _scale : 1),
                  pixelRatio: MediaQuery.devicePixelRatioOf(context),
                ),
                pageNumber: widget.page,
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Dragging shows the page number and only goes there on letting go, so
/// crossing a long book doesn't fetch every page on the way.
class _PageSlider extends StatefulWidget {
  const _PageSlider({required this.page, required this.pageCount, required this.onSeek});

  final int page;
  final int pageCount;
  final ValueChanged<int> onSeek;

  @override
  State<_PageSlider> createState() => _PageSliderState();
}

class _PageSliderState extends State<_PageSlider> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final last = widget.pageCount.toDouble();
    final value = (_dragged ?? widget.page.toDouble()).clamp(1.0, last);
    return Slider(
      min: 1,
      max: last,
      value: value,
      label: '${value.round()}',
      divisions: widget.pageCount - 1,
      onChanged: (v) => setState(() => _dragged = v),
      onChangeEnd: (v) {
        setState(() => _dragged = null);
        widget.onSeek(v.round());
      },
    );
  }
}

/// Its child, or its child slid out of the way.
class _Slide extends StatelessWidget {
  const _Slide({required this.shown, required this.away, required this.child});

  final bool shown;
  final Offset away;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const time = Duration(milliseconds: 180);
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        excluding: !shown,
        child: AnimatedSlide(
          offset: shown ? Offset.zero : away,
          duration: time,
          curve: Curves.easeOut,
          child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: time, child: child),
        ),
      ),
    );
  }
}

class _GoToPage extends StatefulWidget {
  const _GoToPage({required this.page, required this.pageCount});

  final int page;
  final int pageCount;

  @override
  State<_GoToPage> createState() => _GoToPageState();
}

class _GoToPageState extends State<_GoToPage> {
  late final _field = TextEditingController(text: '${widget.page}');

  @override
  void initState() {
    super.initState();
    _field.selection = TextSelection(baseOffset: 0, extentOffset: _field.text.length);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(int.tryParse(_field.text));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Go to page'),
    content: TextField(
      key: const Key('go-to-page'),
      controller: _field,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(helperText: '1 to ${widget.pageCount}'),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: _done, child: const Text('Go')),
    ],
  );
}

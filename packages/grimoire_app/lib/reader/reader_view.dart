import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_host.dart';
import '../app/theme.dart';
import '../library/browse_providers.dart' show onServerProvider;
import '../library/library_providers.dart';
import '../library/reading.dart';
import '../widgets/async_body.dart';
import '../library/library_repository.dart';
import '../share/share_links.dart';
import 'contents_panel.dart';
import 'page_image.dart';
import 'phone_reader.dart';
import '../offline/offline_button.dart';
import '../offline/reachability.dart';

/// Reads a book as rendered pages in one continuous scroll: rendered by the
/// server for a remote library, on this computer for a local one. A phone turns
/// them one at a time instead.
class ReaderView extends ConsumerWidget {
  const ReaderView({super.key, required this.bookId, this.initialPage});

  final String bookId;

  /// The page asked for; otherwise the book opens where it was left.
  final int? initialPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId));
    final ready = ref.watch(readingReadyProvider).hasValue;
    return Scaffold(
      body: AsyncBody(
        value: ready ? book : const AsyncLoading<BookDetail>(),
        onRetry: () => ref.invalidate(bookProvider(bookId)),
        data: (b) => (b.pageCount ?? 0) > 0
            ? ref.watch(appHostProvider).phone
                  ? PhoneReader(book: b, initialPage: initialPage)
                  : _Reader(book: b, initialPage: initialPage)
            : _NotPaged(book: b),
      ),
    );
  }
}

class _Reader extends ConsumerStatefulWidget {
  const _Reader({required this.book, required this.initialPage});

  final BookDetail book;
  final int? initialPage;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> {
  static const _gap = 12.0;
  static const _padding = 24.0;
  static const _defaultMaxWidth = 960.0;

  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'reader');
  final _pageField = TextEditingController();

  /// Page height over width; letter-sized until page 1 says otherwise.
  double _aspect = 11 / 8.5;
  bool _aspectFromBook = false;

  /// Page width as a share of the window; null means "comfortable" (capped width).
  double? _fit;
  bool _showToc = false;
  int _page = 1;
  double _extent = 0;
  bool _jumped = false;

  int get _pageCount => widget.book.pageCount!;

  @override
  void initState() {
    super.initState();
    final reading = ref.read(readingProvider);
    _page = (widget.initialPage ?? reading.pages[widget.book.id] ?? 1).clamp(1, _pageCount);
    _pageField.text = '$_page';
    _scroll.addListener(_trackPage);
    final progress = ref.read(readingProvider.notifier);
    Future.microtask(() => progress.opened(widget.book));
  }

  /// Remembers where the book is open, so it opens there next time.
  void _remember(int page) => ref.read(readingProvider.notifier).turned(widget.book.id, page);

  @override
  void dispose() {
    _scroll.dispose();
    _focus.dispose();
    _pageField.dispose();
    super.dispose();
  }

  void _trackPage() {
    if (_extent <= 0) return;
    final page = ((_scroll.offset - _padding + _extent / 3) / _extent).floor() + 1;
    final clamped = page.clamp(1, _pageCount);
    if (clamped != _page) {
      setState(() => _page = clamped);
      _pageField.text = '$clamped';
      _remember(clamped);
    }
  }

  void _jumpTo(int page) {
    final target = page.clamp(1, _pageCount);
    if (!_scroll.hasClients || _extent <= 0) return;
    _scroll.jumpTo(math.min((target - 1) * _extent, _scroll.position.maxScrollExtent));
    setState(() => _page = target);
    _pageField.text = '$target';
    _remember(target);
  }

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    _scroll.jumpTo((pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  void _zoom(double step) {
    setState(() => _fit = ((_fit ?? 0.7) + step).clamp(0.3, 1.0));
    _keepPage();
  }

  /// After a layout change, scroll back to the page that was open.
  void _keepPage() {
    final page = _page;
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(page));
  }

  /// Learns the book's page shape from page 1, once.
  void _learnAspect(ImageProvider page1) {
    if (_aspectFromBook) return;
    _aspectFromBook = true;
    final stream = page1.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      final ratio = info.image.height / info.image.width;
      if (mounted && ratio.isFinite && ratio > 0 && (ratio - _aspect).abs() > 0.01) {
        setState(() => _aspect = ratio);
        _keepPage();
      }
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final viewport = _scroll.hasClients ? _scroll.position.viewportDimension : 600.0;
    if (key == LogicalKeyboardKey.arrowDown) {
      _scrollBy(80);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _scrollBy(-80);
    } else if (key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.space) {
      _scrollBy(viewport * 0.9);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _scrollBy(-viewport * 0.9);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _jumpTo(_page + 1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _jumpTo(_page - 1);
    } else if (key == LogicalKeyboardKey.home) {
      _jumpTo(1);
    } else if (key == LogicalKeyboardKey.end) {
      _jumpTo(_pageCount);
    } else if (key == LogicalKeyboardKey.escape) {
      _close();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      final system = widget.book.gameSystem?.id;
      context.go(system == null ? '/library' : '/system/${Uri.encodeComponent(system)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Pages come from this device once the server stops answering.
    ref.watch(reachabilityProvider);
    final library = ref.watch(activeLibraryProvider);
    final toc = ref.watch(tocProvider(widget.book.id)).value ?? const <TocEntry>[];
    final book = widget.book;
    final bookmarks = ref.watch(onServerProvider);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        children: [
          _ReaderBar(
            title: book.title,
            page: _page,
            pageCount: _pageCount,
            pageField: _pageField,
            hasContents: toc.isNotEmpty || bookmarks,
            bookmarks: bookmarks,
            tocOpen: _showToc,
            onClose: _close,
            onJump: (p) {
              _jumpTo(p);
              _focus.requestFocus();
            },
            onToggleToc: () => setState(() => _showToc = !_showToc),
            onZoomOut: () => _zoom(-0.1),
            onZoomIn: () => _zoom(0.1),
            onFitWidth: () {
              setState(() => _fit = 1.0);
              _keepPage();
            },
            share: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OfflineButton(type: 'book', id: book.id, title: book.title),
                ShareButton(type: 'book', id: book.id, title: book.title),
              ],
            ),
            externalLabel: library?.externalLinkLabel ?? '',
            onOpenExternally: () {
              final link = library?.externalLink(book);
              if (link != null) launchUrl(link);
            },
          ),
          const Divider(),
          Expanded(
            child: Row(
              children: [
                if (_showToc && (toc.isNotEmpty || bookmarks)) ...[
                  SizedBox(
                    width: 280,
                    child: ContentsPanel(
                      bookId: book.id,
                      toc: toc,
                      bookmarks: bookmarks,
                      currentPage: _page,
                      onSelect: (p) {
                        _jumpTo(p);
                        _focus.requestFocus();
                      },
                    ),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: library == null
                      ? const SizedBox.shrink()
                      : LayoutBuilder(builder: (context, box) => _pages(context, box, library)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pages(BuildContext context, BoxConstraints box, LibraryRepository library) {
    final available = math.max(200.0, box.maxWidth - _padding * 2);
    final width = _fit == null ? math.min(available, _defaultMaxWidth) : available * _fit!;
    final height = width * _aspect;
    final extent = height + _gap;
    if (extent != _extent) {
      _extent = extent;
      if (!_jumped) {
        _jumped = true;
        if (_page > 1) _keepPage();
      }
    }
    final ratio = MediaQuery.devicePixelRatioOf(context);
    _learnAspect(library.page(widget.book, 1, width: width, pixelRatio: ratio));
    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: _padding),
        itemExtent: extent,
        scrollCacheExtent: ScrollCacheExtent.pixels(extent * 2),
        itemCount: _pageCount,
        itemBuilder: (context, i) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: height,
            child: PageImage(
              image: library.page(widget.book, i + 1, width: width, pixelRatio: ratio),
              pageNumber: i + 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderBar extends StatelessWidget {
  const _ReaderBar({
    required this.title,
    required this.page,
    required this.pageCount,
    required this.pageField,
    required this.hasContents,
    required this.bookmarks,
    required this.tocOpen,
    required this.onClose,
    required this.onJump,
    required this.onToggleToc,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onFitWidth,
    required this.share,
    required this.externalLabel,
    required this.onOpenExternally,
  });

  final String title;
  final int page;
  final int pageCount;
  final TextEditingController pageField;
  final bool hasContents;
  final bool bookmarks;
  final bool tocOpen;
  final VoidCallback onClose;
  final ValueChanged<int> onJump;
  final VoidCallback onToggleToc;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onFitWidth;
  final Widget share;
  final String externalLabel;
  final VoidCallback onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      height: 48,
      color: GrimoireColors.sidebar,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back (Esc)',
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: onClose,
          ),
          if (hasContents)
            IconButton(
              tooltip: bookmarks ? 'Contents and bookmarks' : 'Contents',
              isSelected: tocOpen,
              icon: const Icon(Icons.toc, size: 20),
              onPressed: onToggleToc,
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(title, overflow: TextOverflow.ellipsis, style: text.titleSmall),
          ),
          SizedBox(
            width: 56,
            child: TextField(
              key: const Key('page-field'),
              controller: pageField,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(vertical: 6)),
              onSubmitted: (v) => onJump(int.tryParse(v) ?? page),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'of $pageCount',
              style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Smaller',
            icon: const Icon(Icons.zoom_out, size: 20),
            onPressed: onZoomOut,
          ),
          IconButton(
            tooltip: 'Larger',
            icon: const Icon(Icons.zoom_in, size: 20),
            onPressed: onZoomIn,
          ),
          IconButton(
            tooltip: 'Fit width',
            icon: const Icon(Icons.fit_screen_outlined, size: 20),
            onPressed: onFitWidth,
          ),
          share,
          IconButton(
            tooltip: externalLabel,
            icon: const Icon(Icons.open_in_new, size: 18),
            onPressed: onOpenExternally,
          ),
        ],
      ),
    );
  }
}

/// Audio, maps and other files without pages: the web app handles those for now.
class _NotPaged extends ConsumerWidget {
  const _NotPaged({required this.book});

  final BookDetail book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final library = ref.watch(activeLibraryProvider);
    final link = library?.externalLink(book);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(book.title, style: text.titleLarge),
          const SizedBox(height: 8),
          Text(
            "This file can't be read in the app yet.",
            style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton(
                onPressed: () => context.canPop() ? context.pop() : context.go('/library'),
                child: const Text('Back'),
              ),
              const SizedBox(width: 12),
              if (link != null)
                FilledButton(
                  onPressed: () => unawaited(launchUrl(link)),
                  child: Text(library!.externalLinkLabel),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

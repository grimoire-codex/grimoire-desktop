import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:pdfrx/pdfrx.dart';

/// What indexing learns from one PDF.
class PdfFacts {
  const PdfFacts({
    required this.pageCount,
    required this.pageWidth,
    required this.pageHeight,
    required this.outline,
    required this.pageTexts,
    this.thumbnailPng,
  });

  final int pageCount;

  /// The first page's size in points.
  final double pageWidth;
  final double pageHeight;
  final List<TocEntry> outline;

  /// Each page's text, page 1 first.
  final List<String> pageTexts;

  /// Page 1, rendered small, as PNG.
  final Uint8List? thumbnailPng;
}

/// Reads PDFs kept on this device: a local library's, and downloads. Tests
/// substitute a fake.
abstract interface class PdfReader {
  /// Everything indexing needs from the PDF at [path]. Throws if it can't be opened.
  Future<PdfFacts> read(String path, {required int thumbnailWidth});

  /// Just the page count, for a book opened before indexing reached it.
  Future<int> pageCount(String path);

  /// Page [page] (from 1) rendered [pixelWidth] pixels wide.
  Future<ui.Image> renderPage(String path, int page, {required int pixelWidth});
}

/// [PdfReader] on PDFium, through pdfrx. PDFium runs on pdfrx's own worker,
/// so none of this blocks the UI.
class PdfrxReader implements PdfReader {
  PdfrxReader();

  /// Recently used documents stay open, so scrolling a book doesn't reopen it per page.
  final _open = <String, Future<PdfDocument>>{};
  static const _keepOpen = 4;

  Future<PdfDocument> _document(String path) {
    final cached = _open.remove(path);
    final doc = cached ?? _openFile(path);
    _open[path] = doc; // most recent last
    while (_open.length > _keepOpen) {
      final oldest = _open.keys.first;
      _open.remove(oldest)!.then((d) => d.dispose(), onError: (_) {});
    }
    return doc;
  }

  static Future<PdfDocument> _openFile(String path) async {
    await pdfrxFlutterInitialize();
    return PdfDocument.openFile(path);
  }

  @override
  Future<PdfFacts> read(String path, {required int thumbnailWidth}) async {
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openFile(path);
    try {
      final pages = doc.pages;
      final texts = <String>[];
      for (final page in pages) {
        final text = await page.loadText();
        texts.add(text?.fullText ?? '');
      }
      Uint8List? thumb;
      if (pages.isNotEmpty) {
        final first = pages.first;
        final height = (thumbnailWidth * first.height / first.width).round();
        final image = await first.renderForDisplay(
          width: thumbnailWidth,
          height: height,
          fullWidth: thumbnailWidth.toDouble(),
          fullHeight: height.toDouble(),
          backgroundColor: 0xffffffff,
          priority: PdfPageRenderPriority.low,
        );
        if (image != null) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          thumb = png?.buffer.asUint8List();
        }
      }
      return PdfFacts(
        pageCount: pages.length,
        pageWidth: pages.isEmpty ? 612 : pages.first.width,
        pageHeight: pages.isEmpty ? 792 : pages.first.height,
        outline: _outline(await doc.loadOutline(), 1),
        pageTexts: texts,
        thumbnailPng: thumb,
      );
    } finally {
      await doc.dispose();
    }
  }

  static List<TocEntry> _outline(List<PdfOutlineNode> nodes, int level) => [
    for (final n in nodes)
      if (n.dest != null)
        TocEntry(
          title: n.title.trim(),
          page: n.dest!.pageNumber,
          level: level,
          children: _outline(n.children, level + 1),
        ),
  ];

  @override
  Future<int> pageCount(String path) async => (await _document(path)).pages.length;

  @override
  Future<ui.Image> renderPage(String path, int page, {required int pixelWidth}) async {
    final doc = await _document(path);
    if (page < 1 || page > doc.pages.length) throw RangeError.range(page, 1, doc.pages.length);
    final p = doc.pages[page - 1];
    final height = (pixelWidth * p.height / p.width).round();
    final image = await p.renderForDisplay(
      width: pixelWidth,
      height: height,
      fullWidth: pixelWidth.toDouble(),
      fullHeight: height.toDouble(),
      backgroundColor: 0xffffffff,
    );
    if (image == null) throw StateError('Page $page of $path could not be rendered');
    return image;
  }
}

final pdfReaderProvider = Provider<PdfReader>((ref) => PdfrxReader());

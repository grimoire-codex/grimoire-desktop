import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/local/pdf_reader.dart';
import 'package:path/path.dart' as p;

/// A PDF reader that "reads" files by name: `<anything>.pdf` has [pages] pages
/// of text naming the file; a file whose name contains `broken` can't be opened.
class FakePdfReader implements PdfReader {
  FakePdfReader({this.pages = 3});

  final int pages;
  final read_ = <String>[];

  @override
  Future<PdfFacts> read(String path, {required int thumbnailWidth}) async {
    read_.add(path);
    if (path.contains('broken')) throw const FormatException('Not a PDF');
    final name = p.basenameWithoutExtension(path);
    return PdfFacts(
      pageCount: pages,
      pageWidth: 612,
      pageHeight: 792,
      outline: const [TocEntry(title: 'Introduction', page: 1, level: 1)],
      pageTexts: [for (var i = 1; i <= pages; i++) 'Page $i of $name: roll a panic check'],
      thumbnailPng: Uint8List.fromList([1, 2, 3]),
    );
  }

  @override
  Future<int> pageCount(String path) async => pages;

  @override
  Future<ui.Image> renderPage(String path, int page, {required int pixelWidth}) =>
      Future.error(UnsupportedError('no rendering in tests'));
}

/// Makes `root/<relative path>` files for each entry, creating folders as needed.
Future<void> makeFiles(String root, List<String> paths) async {
  for (final rel in paths) {
    final file = File(p.join(root, rel));
    await file.parent.create(recursive: true);
    await file.writeAsString('pdf');
  }
}

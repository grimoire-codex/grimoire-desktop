import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../sources/sources_controller.dart';
import 'catalog.dart';
import 'local_library.dart';
import 'pdf_reader.dart';

/// The app's own folder in Application Support. Set in `main` (tests use a temp folder).
final appDataDirProvider = Provider<String>(
  (ref) => throw UnimplementedError('appDataDirProvider is set in main()'),
);

final pdfReaderProvider = Provider<PdfReader>((ref) => PdfrxReader());

/// Asks for a folder. Tests override it.
final folderPickerProvider = Provider<Future<String?> Function()>(
  (ref) =>
      () => file_selector.getDirectoryPath(confirmButtonText: 'Use This Folder'),
);

/// Where one local library keeps its catalog and covers.
String localDataDir(String appDataDir, String sourceId) =>
    p.join(appDataDir, 'libraries', sourceId);

/// A local library, opened (and scanned) the first time it's shown and kept open after.
final localLibraryProvider = Provider.family<LocalLibrary, String>((ref, sourceId) {
  final source = ref.read(sourcesProvider).requireValue.byId(sourceId);
  if (source == null) throw StateError('No library $sourceId');
  final dir = localDataDir(ref.read(appDataDirProvider), sourceId);
  Directory(dir).createSync(recursive: true);
  final library = LocalLibrary(
    sourceId: sourceId,
    root: source.baseUrl.toFilePath(),
    dataDir: dir,
    catalog: Catalog.open(p.join(dir, 'catalog.sqlite')),
    reader: ref.read(pdfReaderProvider),
  );
  ref.onDispose(library.dispose);
  unawaited(library.refresh());
  return library;
});

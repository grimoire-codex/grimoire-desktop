import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../app/app_host.dart';

/// Pictures from servers kept on this device, the oldest dropped first.
///
/// Only pictures whose address names their version are kept (a page of one
/// edition of a book at one width, a cover by its version), so what is found
/// here never needs checking with the server.
class DiskCache {
  DiskCache(this.root, {this.limit = 512 << 20});

  final Directory root;

  /// How large it may grow, in bytes.
  final int limit;

  int _written = 0;

  static String _safe(String part) => part.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  /// A key's file. Every part is made a plain name, so a key can't reach
  /// outside [root].
  File _file(String key) => File(
    p.joinAll([
      root.path,
      for (final part in key.split('/')) part.startsWith('.') || part.isEmpty ? '_' : _safe(part),
    ]),
  );

  /// The picture kept as [key], or [fetch]ed and kept.
  Future<Uint8List> get(String key, Future<Uint8List> Function() fetch) async {
    final kept = await read(key);
    if (kept != null) return kept;
    final bytes = await fetch();
    unawaited(write(key, bytes));
    return bytes;
  }

  Future<Uint8List?> read(String key) async {
    final file = _file(key);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      // Marked as used, so pages read lately outlast the rest.
      unawaited(file.setLastModified(DateTime.now()).catchError((_) {}));
      return bytes;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> write(String key, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    final file = _file(key);
    try {
      await file.parent.create(recursive: true);
      // Renamed into place, so a crash never leaves half a picture.
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    } on FileSystemException {
      return; // A full disk only means fetching it again.
    }
    _written += bytes.length;
    if (_written > limit ~/ 8) {
      _written = 0;
      await trim();
    }
  }

  /// Drops the least recently used pictures until the rest fit [limit].
  Future<void> trim() async {
    final files = <(File, FileStat)>[];
    var total = 0;
    try {
      await for (final e in root.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        final stat = await e.stat();
        files.add((e, stat));
        total += stat.size;
      }
    } on FileSystemException {
      return;
    }
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (file, stat) in files) {
      if (total <= limit) return;
      try {
        await file.delete();
        total -= stat.size;
      } on FileSystemException {
        // Gone already.
      }
    }
  }

  /// Forgets everything kept for one library.
  Future<void> forget(String sourceId) async {
    try {
      await _dir(sourceId).delete(recursive: true);
    } on FileSystemException {
      // Nothing was kept.
    }
  }

  Directory _dir(String sourceId) => Directory(_file(sourceId).path);
}

final diskCacheProvider = Provider<DiskCache>((ref) {
  final cache = DiskCache(Directory(p.join(ref.watch(appDataDirProvider), 'pictures')));
  // What the last run left over the limit.
  unawaited(Future<void>.delayed(Duration.zero, cache.trim));
  return cache;
});

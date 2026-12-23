import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// File types a local library holds. PDFs only, for now.
const readableExtensions = {'.pdf'};

/// A system folder found by a scan.
class ScannedSystem {
  const ScannedSystem({
    required this.id,
    required this.name,
    required this.gameType,
    required this.relPath,
  });

  final String id;
  final String name;

  /// `ttrpg` or `wargame`.
  final String gameType;

  /// Relative to the library folder.
  final String relPath;
}

/// A book file found by a scan.
class ScannedBook {
  const ScannedBook({
    required this.id,
    required this.systemId,
    required this.title,
    required this.category,
    required this.relPath,
    required this.size,
    required this.modified,
  });

  final String id;
  final String systemId;
  final String title;

  /// The folder directly under the system folder, or null for a book at its top.
  final String? category;

  /// Relative to the library folder.
  final String relPath;
  final int size;

  /// Milliseconds since the epoch.
  final int modified;
}

class ScanResult {
  const ScanResult(this.systems, this.books);

  final List<ScannedSystem> systems;
  final List<ScannedBook> books;
}

/// [path] within [root], written with `/` on every system, as the server does.
String _relative(String path, String root) => p.split(p.relative(path, from: root)).join('/');

/// A stable id for a path in the library: the same file keeps its id across scans.
String pathId(String kind, String relPath) =>
    sha1.convert(utf8.encode('$kind:$relPath')).toString().substring(0, 20);

/// Walks a library folder laid out the way Grimoire lays out its library:
/// `<System>/<Category>/<Book>.pdf`.
///
/// A folder that is already a Grimoire library (it has `books/`, and maybe
/// `armory/` for wargames) is read the same way Grimoire reads it; any other
/// folder is taken to be the books themselves.
Future<ScanResult> scanLibrary(String root) async {
  final collections = <({String dir, String gameType})>[];
  final books = Directory(p.join(root, 'books'));
  if (await books.exists()) {
    collections.add((dir: 'books', gameType: 'ttrpg'));
    if (await Directory(p.join(root, 'armory')).exists()) {
      collections.add((dir: 'armory', gameType: 'wargame'));
    }
  } else {
    collections.add((dir: '', gameType: 'ttrpg'));
  }

  final systems = <ScannedSystem>[];
  final found = <ScannedBook>[];
  for (final collection in collections) {
    final base = Directory(p.join(root, collection.dir));
    await for (final entry in base.list(followLinks: true)) {
      final name = p.basename(entry.path);
      if (entry is! Directory || _hidden(name)) continue;
      final systemRel = p.posix.join(collection.dir, name);
      final system = ScannedSystem(
        id: pathId('system', systemRel),
        name: name,
        gameType: collection.gameType,
        relPath: systemRel,
      );
      systems.add(system);
      found.addAll(await _booksIn(root, entry, system));
    }
  }
  return ScanResult(systems, found);
}

Future<List<ScannedBook>> _booksIn(String root, Directory dir, ScannedSystem system) async {
  final out = <ScannedBook>[];
  try {
    await for (final entry in dir.list(recursive: true, followLinks: true)) {
      if (entry is! File) continue;
      final ext = p.extension(entry.path).toLowerCase();
      if (!readableExtensions.contains(ext)) continue;
      final inSystem = p.split(p.relative(entry.path, from: dir.path));
      if (inSystem.any(_hidden)) continue;
      final stat = await entry.stat();
      final rel = _relative(entry.path, root);
      out.add(
        ScannedBook(
          id: pathId('book', rel),
          systemId: system.id,
          title: p.basenameWithoutExtension(entry.path),
          category: inSystem.length > 1 ? inSystem.first : null,
          relPath: rel,
          size: stat.size,
          modified: stat.modified.millisecondsSinceEpoch,
        ),
      );
    }
  } on FileSystemException {
    // An unreadable folder (permissions, a vanished mount) just contributes nothing.
  }
  return out;
}

bool _hidden(String name) => name.startsWith('.') || name.startsWith('@eaDir');

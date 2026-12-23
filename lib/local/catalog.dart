import 'dart:convert';

import 'package:grimoire_app/reader/pdf_reader.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:sqlite3/sqlite3.dart';

import 'scanner.dart';

/// A book's row, as the catalog keeps it.
class CatalogBook {
  const CatalogBook({
    required this.id,
    required this.systemId,
    required this.systemName,
    required this.gameType,
    required this.title,
    required this.category,
    required this.relPath,
    required this.size,
    required this.modified,
    required this.pageCount,
    required this.indexed,
    required this.hasThumbnail,
    required this.error,
  });

  final String id;
  final String systemId;
  final String systemName;
  final String gameType;
  final String title;
  final String? category;
  final String relPath;
  final int size;
  final int modified;
  final int? pageCount;
  final bool indexed;
  final bool hasThumbnail;
  final String? error;

  /// Changes whenever the file does; versions covers and rendered pages.
  String get version => '$modified-$size';

  BookOut toBookOut() => BookOut(
    id: id,
    title: title,
    category: category,
    filename: relPath.split('/').last,
    relativePath: relPath,
    gameSystemId: systemId,
    gameType: gameType,
    pageCount: pageCount,
    fileSize: size,
    hasThumbnail: hasThumbnail,
    coverVersion: version,
    indexed: indexed && error == null,
    indexFailed: error != null,
    mimeType: 'application/pdf',
  );

  BookDetail toBookDetail({int? pageCount}) => BookDetail(
    id: id,
    title: title,
    category: category,
    filename: relPath.split('/').last,
    relativePath: relPath,
    gameSystem: BookSystemRef(id: systemId, name: systemName, gameType: gameType),
    gameType: gameType,
    pageCount: pageCount ?? this.pageCount,
    fileSize: size,
    hasThumbnail: hasThumbnail,
    coverVersion: version,
    contentToken: version,
    indexed: indexed && error == null,
    indexFailed: error != null,
    mimeType: 'application/pdf',
  );
}

/// What a scan changed.
class ScanChanges {
  const ScanChanges(this.added, this.changed, this.removed);

  final int added;
  final int changed;
  final List<String> removed;

  bool get any => added > 0 || changed > 0 || removed.isNotEmpty;
}

/// A local library's catalog: its systems and books, and every page's text
/// for search, in one SQLite file (FTS5 for the text).
class Catalog {
  Catalog(this._db) {
    _migrate();
  }

  factory Catalog.open(String path) => Catalog(sqlite3.open(path));

  factory Catalog.inMemory() => Catalog(sqlite3.openInMemory());

  final Database _db;

  static const _schemaVersion = 1;

  /// FTS5 snippet markers, private-use characters no PDF text should contain.
  static const _markOpen = '';
  static const _markClose = '';

  void close() => _db.close();

  void _migrate() {
    _db.execute('PRAGMA journal_mode = WAL');
    final version = _db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version >= _schemaVersion) return;
    _db.execute('''
      CREATE TABLE IF NOT EXISTS systems (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        game_type TEXT NOT NULL,
        rel_path TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS books (
        id TEXT PRIMARY KEY,
        system_id TEXT NOT NULL,
        title TEXT NOT NULL,
        category TEXT,
        rel_path TEXT NOT NULL,
        size INTEGER NOT NULL,
        modified INTEGER NOT NULL,
        page_count INTEGER,
        indexed INTEGER NOT NULL DEFAULT 0,
        error TEXT,
        toc TEXT,
        has_thumb INTEGER NOT NULL DEFAULT 0
      );
      CREATE INDEX IF NOT EXISTS books_shelf ON books (system_id, category, title);
      CREATE VIRTUAL TABLE IF NOT EXISTS page_text USING fts5 (
        body, book_id UNINDEXED, page UNINDEXED,
        tokenize = 'unicode61 remove_diacritics 2'
      );
      PRAGMA user_version = $_schemaVersion;
    ''');
  }

  // ------------------------------------------------------------- scanning

  /// Brings the catalog in line with a scan: new books are added unindexed,
  /// changed ones are reset for indexing, vanished ones are dropped.
  ScanChanges applyScan(ScanResult scan) {
    final known = {
      for (final row in _db.select('SELECT id, size, modified FROM books'))
        row['id'] as String: (size: row['size'] as int, modified: row['modified'] as int),
    };
    var added = 0;
    var changed = 0;
    _transaction(() {
      _db.execute('DELETE FROM systems');
      final system = _db.prepare(
        'INSERT INTO systems (id, name, game_type, rel_path) VALUES (?, ?, ?, ?)',
      );
      for (final s in scan.systems) {
        system.execute([s.id, s.name, s.gameType, s.relPath]);
      }
      system.close();

      final insert = _db.prepare(
        'INSERT INTO books (id, system_id, title, category, rel_path, size, modified) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
      );
      final reset = _db.prepare(
        'UPDATE books SET size = ?, modified = ?, page_count = NULL, indexed = 0, '
        'error = NULL, toc = NULL, has_thumb = 0 WHERE id = ?',
      );
      final move = _db.prepare(
        'UPDATE books SET system_id = ?, title = ?, category = ?, rel_path = ? WHERE id = ?',
      );
      for (final b in scan.books) {
        final before = known.remove(b.id);
        if (before == null) {
          insert.execute([b.id, b.systemId, b.title, b.category, b.relPath, b.size, b.modified]);
          added++;
          continue;
        }
        move.execute([b.systemId, b.title, b.category, b.relPath, b.id]);
        if (before.size != b.size || before.modified != b.modified) {
          reset.execute([b.size, b.modified, b.id]);
          _db.execute('DELETE FROM page_text WHERE book_id = ?', [b.id]);
          changed++;
        }
      }
      insert.close();
      reset.close();
      move.close();
      for (final id in known.keys) {
        _db.execute('DELETE FROM books WHERE id = ?', [id]);
        _db.execute('DELETE FROM page_text WHERE book_id = ?', [id]);
      }
    });
    return ScanChanges(added, changed, known.keys.toList());
  }

  /// Books not yet indexed, a shelf at a time so covers fill in system by system.
  List<CatalogBook> pending() => _books('WHERE b.indexed = 0 ORDER BY s.name, b.category, b.title');

  /// Records what indexing learned about a book, replacing its page text.
  void saveIndexed(String id, PdfFacts facts, {required bool hasThumbnail}) {
    _transaction(() {
      _db.execute(
        'UPDATE books SET page_count = ?, indexed = 1, error = NULL, toc = ?, has_thumb = ? '
        'WHERE id = ?',
        [
          facts.pageCount,
          jsonEncode([for (final e in facts.outline) e.toJson()]),
          hasThumbnail ? 1 : 0,
          id,
        ],
      );
      _db.execute('DELETE FROM page_text WHERE book_id = ?', [id]);
      final page = _db.prepare('INSERT INTO page_text (body, book_id, page) VALUES (?, ?, ?)');
      for (var i = 0; i < facts.pageTexts.length; i++) {
        final text = facts.pageTexts[i].trim();
        if (text.isNotEmpty) page.execute([text, id, i + 1]);
      }
      page.close();
    });
  }

  /// Marks a book that couldn't be read, so it isn't retried until the file changes.
  void saveFailed(String id, String error) =>
      _db.execute('UPDATE books SET indexed = 1, error = ? WHERE id = ?', [error, id]);

  ({int books, int indexed, int failed}) counts() {
    final row = _db
        .select(
          'SELECT count(*) AS n, coalesce(sum(indexed), 0) AS i, count(error) AS f FROM books',
        )
        .first;
    return (books: row['n'] as int, indexed: row['i'] as int, failed: row['f'] as int);
  }

  // -------------------------------------------------------------- reading

  List<SystemSummary> systems(String gameType) => [
    for (final row in _db.select(
      '$_systemSelect WHERE s.game_type = ? GROUP BY s.id ORDER BY s.name COLLATE NOCASE',
      [gameType],
    ))
      _summary(row),
  ];

  SystemDetail? system(String id) {
    final rows = _db.select('$_systemSelect WHERE s.id = ? GROUP BY s.id', [id]);
    if (rows.isEmpty) return null;
    final s = _summary(rows.first);
    return SystemDetail(
      id: s.id,
      name: s.name,
      gameType: s.gameType,
      bookCount: s.bookCount,
      totalPageCount: s.totalPageCount,
      coverBookId: s.coverBookId,
    );
  }

  SystemBooksPage systemBooks(String systemId, {required int limit, required int offset}) {
    final total =
        _db.select('SELECT count(*) FROM books WHERE system_id = ?', [systemId]).first.columnAt(0)
            as int;
    final books = _books(
      'WHERE b.system_id = ? ORDER BY b.category IS NOT NULL, b.category COLLATE NOCASE, '
      'b.title COLLATE NOCASE LIMIT ? OFFSET ?',
      [systemId, limit, offset],
    );
    return SystemBooksPage(total: total, books: [for (final b in books) b.toBookOut()]);
  }

  /// Every book of a system, A to Z: a folder's shelf is grouped and paged from these.
  List<CatalogBook> systemBooksAll(String systemId) =>
      _books('WHERE b.system_id = ? ORDER BY b.title COLLATE NOCASE', [systemId]);

  CatalogBook? book(String id) {
    final rows = _books('WHERE b.id = ?', [id]);
    return rows.isEmpty ? null : rows.first;
  }

  List<TocEntry> toc(String bookId) {
    final rows = _db.select('SELECT toc FROM books WHERE id = ?', [bookId]);
    final raw = rows.isEmpty ? null : rows.first['toc'] as String?;
    if (raw == null) return const [];
    final decoded = jsonDecode(raw);
    return [
      if (decoded is List)
        for (final e in decoded)
          if (e is Map<String, Object?>) TocEntry.fromJson(e),
    ];
  }

  /// Full-text search over every indexed page, plus books whose title matches.
  SearchResponse search(String query, {int limit = 50}) {
    final match = ftsQuery(query);
    if (match == null) return SearchResponse(query: query);
    final hits = _db.select(
      '''
      SELECT p.book_id, p.page, b.title, b.category, b.page_count, s.id AS system_id,
             s.name AS system_name,
             snippet(page_text, 0, '$_markOpen', '$_markClose', '…', 16) AS snippet
      FROM page_text p
      JOIN books b ON b.id = p.book_id
      JOIN systems s ON s.id = b.system_id
      WHERE page_text MATCH ?
      ORDER BY bm25(page_text)
      LIMIT ?
      ''',
      [match, limit],
    );
    final total =
        _db
                .select('SELECT count(*) FROM page_text WHERE page_text MATCH ?', [match])
                .first
                .columnAt(0)
            as int;
    final titles = _db.select(
      '''
      SELECT b.id, b.title, b.category, b.page_count, b.has_thumb, s.id AS system_id,
             s.name AS system_name
      FROM books b JOIN systems s ON s.id = b.system_id
      WHERE b.title LIKE ? ESCAPE '\\'
      ORDER BY b.title COLLATE NOCASE
      LIMIT 20
      ''',
      ['%${_likeEscape(query.trim())}%'],
    );
    return SearchResponse(
      query: query,
      total: total,
      results: [
        for (final r in hits)
          SearchHit(
            id: r['book_id'] as String,
            title: r['title'] as String,
            category: r['category'] as String?,
            pageCount: r['page_count'] as int?,
            pageNumber: r['page'] as int,
            gameSystem: r['system_name'] as String,
            gameSystemId: r['system_id'] as String,
            snippet: markSnippet(r['snippet'] as String? ?? ''),
            mimeType: 'application/pdf',
          ),
      ],
      bookMatches: [
        for (final r in titles)
          SearchBookMatch(
            id: r['id'] as String,
            title: r['title'] as String,
            category: r['category'] as String?,
            pageCount: r['page_count'] as int? ?? 0,
            hasThumbnail: r['has_thumb'] == 1,
            gameSystem: r['system_name'] as String,
            gameSystemId: r['system_id'] as String,
          ),
      ],
    );
  }

  // ------------------------------------------------------------- helpers

  static const _systemSelect = '''
    SELECT s.id, s.name, s.game_type, count(b.id) AS book_count,
           coalesce(sum(b.page_count), 0) AS page_total,
           (SELECT c.id FROM books c WHERE c.system_id = s.id AND c.has_thumb = 1
             ORDER BY c.category IS NOT NULL, c.category COLLATE NOCASE, c.title COLLATE NOCASE
             LIMIT 1) AS cover_book
    FROM systems s LEFT JOIN books b ON b.system_id = s.id
  ''';

  static SystemSummary _summary(Row row) => SystemSummary(
    id: row['id'] as String,
    name: row['name'] as String,
    gameType: row['game_type'] as String,
    bookCount: row['book_count'] as int,
    totalPageCount: row['page_total'] as int,
    coverBookId: row['cover_book'] as String?,
  );

  List<CatalogBook> _books(String where, [List<Object?> params = const []]) => [
    for (final r in _db.select(
      'SELECT b.*, s.name AS system_name, s.game_type FROM books b '
      'JOIN systems s ON s.id = b.system_id $where',
      params,
    ))
      CatalogBook(
        id: r['id'] as String,
        systemId: r['system_id'] as String,
        systemName: r['system_name'] as String,
        gameType: r['game_type'] as String,
        title: r['title'] as String,
        category: r['category'] as String?,
        relPath: r['rel_path'] as String,
        size: r['size'] as int,
        modified: r['modified'] as int,
        pageCount: r['page_count'] as int?,
        indexed: r['indexed'] == 1,
        hasThumbnail: r['has_thumb'] == 1,
        error: r['error'] as String?,
      ),
  ];

  void _transaction(void Function() body) {
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  static String _likeEscape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');
}

/// An FTS5 query for what a person typed: every word must appear, the last as
/// a prefix (so results come while typing). Null when nothing searchable is left.
String? ftsQuery(String input) {
  final words = input
      .split(RegExp(r'\s+'))
      .map((w) => w.replaceAll('"', '').trim())
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return null;
  return [
    for (var i = 0; i < words.length; i++)
      i == words.length - 1 ? '"${words[i]}"*' : '"${words[i]}"',
  ].join(' ');
}

/// An FTS snippet in the shape Grimoire's server sends: HTML-escaped text with
/// matches in `<mark>`, so one widget shows both.
String markSnippet(String raw) =>
    const HtmlEscape(_snippetEscape)
        .convert(raw)
        .replaceAll(Catalog._markOpen, '<mark>')
        .replaceAll(Catalog._markClose, '</mark>');

const _snippetEscape = HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true);

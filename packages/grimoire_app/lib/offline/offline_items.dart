import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;

import '../app/app_host.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart' show describeError;

enum OfflineStatus { waiting, downloading, ready, failed }

/// One library item kept on this device, or on its way here: a book, map,
/// token or track.
class OfflineItem {
  const OfflineItem({
    required this.sourceId,
    required this.type,
    required this.id,
    required this.title,
    this.filename = '',
    this.detail = const {},
    this.toc = const [],
    this.status = OfflineStatus.waiting,
    this.received = 0,
    this.size = 0,
    this.error,
  });

  /// The library it came from. Each library has its own.
  final String sourceId;

  /// `book`, `map`, `token` or `audio`.
  final String type;
  final String id;
  final String title;
  final String filename;

  /// What the server says of it, as sent: its page works from this offline.
  final Map<String, Object?> detail;

  /// A book's outline.
  final List<TocEntry> toc;
  final OfflineStatus status;
  final int received;

  /// In bytes; 0 until known.
  final int size;

  /// Why it failed.
  final String? error;

  String get key => offlineKey(sourceId, type, id);
  bool get isReady => status == OfflineStatus.ready;
  bool get isBusy => status == OfflineStatus.waiting || status == OfflineStatus.downloading;
  bool get isPdf => p.extension(filename).toLowerCase() == '.pdf';

  /// 0 to 1, or null while its size is unknown.
  double? get progress => size > 0 ? (received / size).clamp(0.0, 1.0) : null;

  BookDetail get book => BookDetail.fromJson(detail);

  OfflineItem copyWith({
    String? title,
    String? filename,
    Map<String, Object?>? detail,
    List<TocEntry>? toc,
    OfflineStatus? status,
    int? received,
    int? size,
    String? error,
  }) => OfflineItem(
    sourceId: sourceId,
    type: type,
    id: id,
    title: title ?? this.title,
    filename: filename ?? this.filename,
    detail: detail ?? this.detail,
    toc: toc ?? this.toc,
    status: status ?? this.status,
    received: received ?? this.received,
    size: size ?? this.size,
    error: error,
  );

  Map<String, Object?> toJson() => {
    'source_id': sourceId,
    'type': type,
    'id': id,
    'title': title,
    'filename': filename,
    'detail': detail,
    'toc': [for (final t in toc) t.toJson()],
    'size': size,
  };

  static OfflineItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final j = json.cast<String, Object?>();
    final (source, type, id) = (j['source_id'], j['type'], j['id']);
    if (source is! String || type is! String || id is! String) return null;
    return OfflineItem(
      sourceId: source,
      type: type,
      id: id,
      title: '${j['title'] ?? id}',
      filename: '${j['filename'] ?? ''}',
      detail: (j['detail'] as Map?)?.cast<String, Object?>() ?? const {},
      toc: [
        for (final t in (j['toc'] as List?) ?? const [])
          if (t is Map) TocEntry.fromJson(t.cast<String, Object?>()),
      ],
      status: OfflineStatus.ready,
      size: j['size'] is int ? j['size']! as int : 0,
      received: j['size'] is int ? j['size']! as int : 0,
    );
  }
}

String offlineKey(String sourceId, String type, String id) => '$sourceId/$type/$id';

/// Where offline copies live, under the app's own data.
String offlineDir(String appDataDir) => p.join(appDataDir, 'offline');

String offlineManifest(String appDataDir) => p.join(offlineDir(appDataDir), 'items.json');

String _safe(String part) => part.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

/// The folder of one item. Ids come from a server, so they are made plain
/// names before they become part of a path.
String offlineItemDir(String appDataDir, String sourceId, String type, String id) =>
    p.join(offlineDir(appDataDir), _safe(sourceId), '${_safe(type)}-${_safe(id)}');

/// The item's file, named by its version and kind: `file-3fa9.pdf`. A newer
/// version is another file, so one that is open now is never written over.
String offlineFileName(String filename, Object? version) {
  final ext = p.extension(filename).toLowerCase();
  final kind = RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(ext) ? ext : '';
  return 'file-${_safe('${version ?? ''}')}$kind';
}

/// Keeps library items on this device, two downloads at a time, and remembers
/// them between runs.
///
/// A file arrives under another name and takes its own once complete, so what
/// is listed as ready can always be opened.
class OfflineItems extends Notifier<Map<String, OfflineItem>> {
  static const atOnce = 2;

  /// How long a download may bring nothing.
  @visibleForTesting
  static Duration quiet = const Duration(seconds: 60);

  final _queue = <String>[];

  /// How to stop each download under way, once its file is arriving.
  final _running = <String, void Function()?>{};

  /// Folders on their way out, for a new download of the same item to wait on.
  final _clearing = <String, Future<void>>{};

  /// Counts each item's downloads, so one cancelled and started again isn't
  /// finished by the first.
  final _tickets = <String, int>{};

  String get _root => ref.read(appDataDirProvider);

  @override
  Map<String, OfflineItem> build() {
    final manifest = File(offlineManifest(ref.watch(appDataDirProvider)));
    try {
      final saved = jsonDecode(manifest.readAsStringSync());
      final items = {
        for (final j in ((saved as Map)['items'] as List?) ?? const [])
          if (OfflineItem.fromJson(j) case final item?)
            if (File(_path(item)).existsSync()) item.key: item,
      };
      _sweep(items.values);
      return items;
    } on Object {
      return const {}; // None yet, or a file that can't be read.
    }
  }

  String _path(OfflineItem item) => p.join(
    offlineItemDir(_root, item.sourceId, item.type, item.id),
    offlineFileName(item.filename, item.detail['content_token']),
  );

  /// Deletes what the last run left behind: downloads it never finished, and
  /// copies that were open, and so couldn't be deleted, when they were removed.
  void _sweep(Iterable<OfflineItem> items) {
    // Compared by library, item and file name: how a system spells the folders
    // above them can vary.
    String place(String path) => p.joinAll(p.split(path).reversed.take(3));
    final keep = {
      for (final i in items) ...[place(_path(i)), place(cover(i).path)],
    };
    try {
      for (final library in Directory(offlineDir(_root)).listSync().whereType<Directory>()) {
        for (final item in library.listSync().whereType<Directory>()) {
          final files = item.listSync();
          final left = files.where((f) => !keep.contains(place(f.path))).toList();
          if (left.length == files.length) {
            item.deleteSync(recursive: true);
          } else {
            for (final f in left) {
              f.deleteSync(recursive: true);
            }
          }
        }
      }
    } on FileSystemException {
      // Tried again on the next run.
    }
  }

  File file(OfflineItem item) => File(_path(item));

  File cover(OfflineItem item) =>
      File(p.join(offlineItemDir(_root, item.sourceId, item.type, item.id), 'cover'));

  /// The copy of an item when it is here and whole.
  OfflineItem? ready(String sourceId, String type, String id) {
    final item = state[offlineKey(sourceId, type, id)];
    return item != null && item.isReady ? item : null;
  }

  /// Downloads an item, or downloads it again.
  void keep({
    required String sourceId,
    required String type,
    required String id,
    required String title,
  }) {
    final key = offlineKey(sourceId, type, id);
    if (state[key]?.isBusy ?? false) return;
    _set(
      (state[key] ?? OfflineItem(sourceId: sourceId, type: type, id: id, title: title)).copyWith(
        status: OfflineStatus.waiting,
        received: 0,
      ),
    );
    _queue.add(key);
    _next();
  }

  /// Takes an item off this device, stopping its download if it is on its way.
  Future<void> remove(String key) async {
    final item = state[key];
    if (item == null) return;
    _queue.remove(key);
    _tickets[key] = (_tickets[key] ?? 0) + 1;
    _running.remove(key)?.call();
    state = {...state}..remove(key);
    _save();
    final dir = Directory(offlineItemDir(_root, item.sourceId, item.type, item.id));
    final clearing = dir
        .delete(recursive: true)
        .then<void>(
          (_) {},
          // It hadn't got as far as a file, or it is open: swept on the next run.
          onError: (Object _) {},
        );
    _clearing[key] = clearing;
    _next();
    await clearing;
    if (identical(_clearing[key], clearing)) _clearing.remove(key);
  }

  /// Takes everything of one library off this device.
  Future<void> removeAll(String sourceId) async {
    final keys = [
      for (final item in state.values)
        if (item.sourceId == sourceId) item.key,
    ];
    // None of them starts as another makes room.
    _queue.removeWhere(keys.contains);
    await Future.wait(keys.map(remove));
  }

  void _next() {
    while (_running.length < atOnce && _queue.isNotEmpty) {
      final key = _queue.removeAt(0);
      _running[key] = null;
      final ticket = _tickets[key] = (_tickets[key] ?? 0) + 1;
      unawaited(
        _download(key, ticket).whenComplete(() {
          // Its place may already belong to a later download of the same item.
          if (_tickets[key] == ticket) _running.remove(key);
          if (ref.mounted) _next();
        }),
      );
    }
  }

  Future<void> _download(String key, int ticket) async {
    final item = state[key]!;
    // Removed, or removed and asked for again, since this one began.
    bool stale() => !ref.mounted || _tickets[key] != ticket;
    final dir = Directory(offlineItemDir(_root, item.sourceId, item.type, item.id));
    final part = File(p.join(dir.path, 'incoming-$ticket'));
    try {
      final client = ref.read(clientForSourceProvider(item.sourceId));
      _set(item.copyWith(status: OfflineStatus.downloading, received: 0), save: false);
      final about = await _about(client, item);
      await _clearing[key];
      if (stale()) return;
      await dir.create(recursive: true);
      if (about.picture != null) {
        try {
          await File(p.join(dir.path, 'cover')).writeAsBytes(await about.picture!());
        } on GrimoireException {
          // Shown without its cover.
        }
      }
      if (stale()) return;
      final answer = await (item.type == 'book'
          ? client.streamBookFile(item.id)
          : client.streamMediaFile(item.type, item.id));
      if (stale()) {
        unawaited(answer.bytes.listen(null).cancel());
        return;
      }
      final size = answer.length ?? 0;
      await _receive(key, answer.bytes, part, size, stale);
      if (stale()) return;
      final arrived = await part.length();
      if (size > 0 && arrived != size) {
        throw const GrimoireException('The download was cut short.');
      }
      final done = item.copyWith(
        title: about.title,
        filename: about.filename,
        detail: about.detail,
        toc: about.toc,
        status: OfflineStatus.ready,
        size: arrived,
        received: arrived,
      );
      await part.rename(file(done).path);
      if (stale()) return;
      _set(done);
      final old = file(item);
      if (item.detail.isNotEmpty && old.path != file(done).path && await old.exists()) {
        await old.delete().catchError((Object _) => old); // Open in the reader: left for later.
      }
    } on Object catch (e) {
      if (stale()) return;
      final old = file(item).existsSync() && item.filename.isNotEmpty && item.detail.isNotEmpty;
      _set(
        // A copy already here is still good when fetching it again fails.
        item.copyWith(
          status: old ? OfflineStatus.ready : OfflineStatus.failed,
          error: e is FileSystemException
              ? "Couldn't save the file: ${e.osError?.message ?? e.message}"
              : describeError(e),
        ),
      );
    } finally {
      try {
        if (await part.exists()) await part.delete();
      } on FileSystemException {
        // Its folder went with it.
      }
    }
  }

  /// Writes [bytes] to [part], saying how far it has got a few times a second.
  /// Each piece is on disk before the next is asked for, and a connection that
  /// goes quiet is given up on.
  Future<void> _receive(
    String key,
    Stream<List<int>> bytes,
    File part,
    int size,
    bool Function() stale,
  ) async {
    final RandomAccessFile out;
    try {
      out = await part.open(mode: FileMode.write);
    } on FileSystemException {
      unawaited(bytes.listen(null).cancel()); // Lets go of the connection.
      rethrow;
    }
    if (stale()) {
      // Removed as the file opened: its place is no longer this one's to take.
      unawaited(bytes.listen(null).cancel());
      await out.close();
      return;
    }
    final done = Completer<void>();
    var writing = Future<void>.value();
    var received = 0;
    final since = Stopwatch()..start();
    void fail(Object e) {
      if (!done.isCompleted) done.completeError(e);
    }

    final sub = bytes
        .timeout(
          quiet,
          onTimeout: (sink) => sink
            ..addError(const GrimoireException('The download stopped arriving.'))
            ..close(),
        )
        .listen(null, onError: fail, cancelOnError: true);
    sub
      ..onData((chunk) {
        writing = out.writeFrom(chunk).then<void>((_) {}, onError: fail);
        sub.pause(writing);
        received += chunk.length;
        final item = state[key];
        if (item != null && since.elapsedMilliseconds > 250) {
          since.reset();
          _set(item.copyWith(received: received, size: size), save: false);
        }
      })
      ..onDone(() {
        if (!done.isCompleted) done.complete();
      });
    _running[key] = () {
      unawaited(sub.cancel());
      if (!done.isCompleted) done.complete();
    };
    try {
      await done.future;
    } finally {
      unawaited(sub.cancel());
      await writing;
      await out.close();
    }
  }

  void _set(OfflineItem item, {bool save = true}) {
    if (!ref.mounted) return;
    state = {...state, item.key: item};
    if (save) _save();
  }

  void _save() {
    final file = File(offlineManifest(_root));
    try {
      file.parent.createSync(recursive: true);
      final part = File('${file.path}.part')
        ..writeAsStringSync(
          jsonEncode({
            'version': 1,
            'items': [
              for (final i in state.values)
                // A copy being fetched again is still here until it is replaced.
                if (i.isReady || (i.detail.isNotEmpty && i.filename.isNotEmpty)) i.toJson(),
            ],
          }),
          flush: true,
        );
      part.renameSync(file.path);
    } on FileSystemException {
      // The list as last saved stays.
    }
  }
}

/// What a download needs to know of its item before fetching the file.
typedef _About = ({
  String title,
  String filename,
  Map<String, Object?> detail,
  List<TocEntry> toc,
  Future<Uint8List> Function()? picture,
});

Future<_About> _about(GrimoireClient client, OfflineItem item) async {
  final id = item.id;
  switch (item.type) {
    case 'book':
      final book = await client.book(id);
      var toc = const <TocEntry>[];
      try {
        toc = (await client.toc(id)).toc;
      } on GrimoireException catch (e) {
        if (!e.isNotFound) rethrow; // Not found: it has no outline.
      }
      return (
        title: book.title,
        filename: book.filename,
        detail: book.toJson(),
        toc: toc,
        picture: book.hasThumbnail == false ? null : () => client.bookThumbnail(id),
      );
    case 'map':
      final map = await client.map(id);
      return (
        title: map.filename,
        filename: map.filename,
        detail: map.toJson(),
        toc: const <TocEntry>[],
        picture: map.hasThumbnail == true ? () => client.mapThumbnail(id) : null,
      );
    case 'token':
      final token = await client.token(id);
      return (
        title: token.filename,
        filename: token.filename,
        detail: token.toJson(),
        toc: const <TocEntry>[],
        picture: token.hasThumbnail == true ? () => client.tokenThumbnail(id) : null,
      );
    default:
      final track = await client.track(id);
      return (
        title: QueueTrack.ofDetail(track).title,
        filename: track.filename,
        detail: track.toJson(),
        toc: const <TocEntry>[],
        picture: track.hasArtwork ? () => client.audioArtwork(id) : null,
      );
  }
}

final offlineItemsProvider = NotifierProvider<OfflineItems, Map<String, OfflineItem>>(
  OfflineItems.new,
);

/// One item of the open library, if it is here or on its way.
final offlineItemProvider = Provider.autoDispose.family<OfflineItem?, ({String type, String id})>((
  ref,
  k,
) {
  final source = ref.watch(activeSourceIdProvider);
  if (source == null) return null;
  return ref.watch(offlineItemsProvider.select((s) => s[offlineKey(source, k.type, k.id)]));
});

/// The open library's items on this device, by title.
final openOfflineItemsProvider = Provider.autoDispose<List<OfflineItem>>((ref) {
  final source = ref.watch(activeSourceIdProvider);
  return [
    for (final i in ref.watch(offlineItemsProvider).values)
      if (i.sourceId == source) i,
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
});

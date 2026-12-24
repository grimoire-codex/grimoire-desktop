import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

/// Asks where to save [bytes] as [suggestedName] and writes them there.
/// Returns the path, or null when cancelled.
typedef SaveBytes = Future<String?> Function(String suggestedName, Uint8List bytes);

Future<String?> saveBytes(String suggestedName, Uint8List bytes) async {
  final location = await file_selector.getSaveLocation(suggestedName: safeFileName(suggestedName));
  if (location == null) return null;
  await File(location.path).writeAsBytes(bytes);
  return location.path;
}

/// A name safe to give a file on any system: no path separators or colons, no
/// dots or spaces at either end, and none of the names Windows keeps for
/// devices.
String safeFileName(String name, {String fallback = 'file'}) {
  final cleaned = name
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '')
      .replaceAll(RegExp(r'[/\\:*?"<>|]'), '-')
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (cleaned.isEmpty) return fallback;
  return _deviceName.hasMatch(cleaned) ? '_$cleaned' : cleaned;
}

final _deviceName = RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)', caseSensitive: false);

/// How screens save a file. Tests swap in one that keeps the bytes.
final saveBytesProvider = Provider<SaveBytes>((ref) => saveBytes);

/// Asks where to save a file named [suggestedName], then opens it with [open]
/// and writes it there as it arrives. Returns the path, or null when cancelled.
/// A download that breaks off leaves no partial file behind.
typedef SaveStream = Future<String?> Function(
  String suggestedName,
  Future<StreamedDownload> Function() open,
);

Future<String?> saveStream(String suggestedName, Future<StreamedDownload> Function() open) async {
  final location = await file_selector.getSaveLocation(suggestedName: safeFileName(suggestedName));
  if (location == null) return null;
  final file = File(location.path);
  try {
    final download = await open();
    await writeStream(file, download.bytes);
  } on Object {
    if (await file.exists()) await file.delete();
    rethrow;
  }
  return location.path;
}

/// Writes [bytes] to [file] as they arrive. When they break off, that is the
/// error thrown (closing an `IOSink` after one hides it behind "File closed").
Future<void> writeStream(File file, Stream<List<int>> bytes) async {
  final out = await file.open(mode: FileMode.write);
  try {
    await for (final chunk in bytes) {
      await out.writeFrom(chunk);
    }
  } finally {
    await out.close();
  }
}

/// How screens save a file fetched as it arrives. Tests swap in their own.
final saveStreamProvider = Provider<SaveStream>((ref) => saveStream);

import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks where to save [bytes] as [suggestedName] and writes them there.
/// Returns the path, or null when cancelled.
typedef SaveBytes = Future<String?> Function(String suggestedName, Uint8List bytes);

Future<String?> saveBytes(String suggestedName, Uint8List bytes) async {
  final location = await file_selector.getSaveLocation(suggestedName: suggestedName);
  if (location == null) return null;
  await File(location.path).writeAsBytes(bytes);
  return location.path;
}

/// A name safe to suggest for a file: no path separators or colons.
String safeFileName(String name, {String fallback = 'file'}) {
  final cleaned = name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '-').trim();
  return cleaned.isEmpty ? fallback : cleaned;
}

/// How screens save a file. Tests swap in one that keeps the bytes.
final saveBytesProvider = Provider<SaveBytes>((ref) => saveBytes);

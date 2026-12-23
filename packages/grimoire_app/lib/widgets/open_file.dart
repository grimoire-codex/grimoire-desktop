import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'save_file.dart';

/// Kinds of file the app hands to another app to open: documents, pictures,
/// sound and video. Anything else (a script, an installer, a web page) can
/// only be saved, so a click can never run what someone uploaded.
const openableExtensions = {
  'pdf', 'txt', 'md', 'rtf', 'csv', 'epub', //
  'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'tif', 'tiff', 'heic',
  'mp3', 'm4a', 'm4b', 'aac', 'wav', 'aif', 'aiff', 'flac', 'ogg', 'oga', 'opus',
  'mp4', 'm4v', 'mov',
};

bool canOpenFile(String name) =>
    openableExtensions.contains(p.extension(name).toLowerCase().replaceFirst('.', ''));

/// Writes [bytes] to a fresh temporary file named [name] and opens it in the
/// app the system picks for it. False when it was not opened.
typedef OpenFile = Future<bool> Function(String name, Uint8List bytes);

Future<bool> openFile(String name, Uint8List bytes) async {
  if (!canOpenFile(name)) return false;
  final base = await getTemporaryDirectory();
  final dir = await Directory(p.join(base.path, 'grimoire-open')).createTemp();
  final file = File(p.join(dir.path, safeFileName(name)));
  await file.writeAsBytes(bytes);
  return launchUrl(Uri.file(file.path));
}

/// How screens open a downloaded file. Tests swap in one that records it.
final openFileProvider = Provider<OpenFile>((ref) => openFile);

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
  final file = await passingFile(name);
  await file.writeAsBytes(bytes); // Kept: the other app reads it from here.
  return launchUrl(Uri.file(file.path));
}

Future<Directory> _passingFolder() async =>
    Directory(p.join((await getTemporaryDirectory()).path, 'grimoire-open'));

/// A place for a file on its way to another app, in a folder of its own so it
/// can keep its [name].
Future<File> passingFile(String name) async {
  final folder = await (await _passingFolder()).create(recursive: true);
  return File(p.join((await folder.createTemp()).path, safeFileName(name)));
}

/// Deletes the files handed to other apps. Done as the app starts, and when a
/// library is removed or someone else signs in to it.
Future<void> forgetPassingFiles() async {
  try {
    await (await _passingFolder()).delete(recursive: true);
  } on Object {
    // Nothing was handed over, or another app still has one open.
  }
}

/// How screens open a downloaded file. Tests swap in one that records it.
final openFileProvider = Provider<OpenFile>((ref) => openFile);

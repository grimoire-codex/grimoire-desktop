import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;

const _imageTypes = file_selector.XTypeGroup(
  label: 'Images',
  extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif'],
  uniformTypeIdentifiers: [
    'public.png',
    'public.jpeg',
    'org.webmproject.webp',
    'com.compuserve.gif',
  ],
);

typedef PickImage = Future<Upload?> Function();

/// Asks for a picture file; null when cancelled.
Future<Upload?> pickImage() async {
  final file = await file_selector.openFile(acceptedTypeGroups: const [_imageTypes]);
  if (file == null) return null;
  final ext = p.extension(file.name).toLowerCase().replaceFirst('.', '');
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    contentType: switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/png',
    },
  );
}

/// How screens ask for a picture. Tests swap in a file of their own.
final imagePickerProvider = Provider<PickImage>((ref) => pickImage);

const _iconTypes = file_selector.XTypeGroup(
  label: 'Images',
  extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'svg'],
  uniformTypeIdentifiers: [
    'public.png',
    'public.jpeg',
    'org.webmproject.webp',
    'com.compuserve.gif',
    'public.svg-image',
  ],
);

/// Asks for an icon, which may also be an SVG; null when cancelled.
Future<Upload?> pickIconFile() async {
  final file = await file_selector.openFile(acceptedTypeGroups: const [_iconTypes]);
  if (file == null) return null;
  final ext = p.extension(file.name).toLowerCase().replaceFirst('.', '');
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    contentType: switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'svg' => 'image/svg+xml',
      _ => 'image/png',
    },
  );
}

/// How screens ask for an icon. Tests swap in a file of their own.
final iconPickerProvider = Provider<PickImage>((ref) => pickIconFile);

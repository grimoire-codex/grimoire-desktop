import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import 'package:grimoire_app/sources/source.dart';
import 'package:grimoire_app/sources/sources_controller.dart';

import 'local_providers.dart';

/// Asks for a folder and opens it as a local library (or reopens it, if it's
/// one already). Nothing in the folder is changed: the catalog lives in the
/// app's own Application Support folder.
Future<void> addLocalFolder(BuildContext context, WidgetRef ref) async {
  final path = await ref.read(folderPickerProvider)();
  if (path == null || !context.mounted) return;
  final folder = Uri.directory(path);
  final controller = ref.read(sourcesProvider.notifier);
  final existing = ref
      .read(sourcesProvider)
      .value
      ?.sources
      .where((s) => s.kind == SourceKind.local && s.baseUrl == folder)
      .firstOrNull;
  if (existing != null) {
    await controller.select(existing.id);
  } else {
    await controller.add(
      Source(
        id: SourcesController.newId(),
        name: p.basename(p.normalize(path)),
        kind: SourceKind.local,
        baseUrl: folder,
      ),
    );
  }
  if (context.mounted) context.go('/library');
}

/// A local library's folder for display, with the home folder as `~`.
String displayFolder(Source source, {String? home}) {
  final path = p.normalize(source.baseUrl.toFilePath());
  final h = home ?? Platform.environment['HOME'] ?? '';
  return h.isNotEmpty && p.isWithin(h, path) ? '~/${p.relative(path, from: h)}' : path;
}

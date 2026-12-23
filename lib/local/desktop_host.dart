import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/sources/source.dart';

import 'add_folder.dart';
import 'local_providers.dart';
import 'local_status.dart';

/// The desktop app: a window with a sidebar, able to open a folder of PDFs
/// with no server.
const desktopHost = AppHost(
  userAgent: 'GrimoireDesktop/0.1 (macOS)',
  device: 'computer',
  localLibraries: FolderLibraries(),
);

class FolderLibraries implements LocalLibraries {
  const FolderLibraries();

  @override
  RevisedLibrary open(Ref ref, String sourceId) => ref.watch(localLibraryProvider(sourceId));

  @override
  Widget status() => const LocalStatus();

  @override
  Future<void> add(BuildContext context, WidgetRef ref) => addLocalFolder(context, ref);

  @override
  String describe(Source source) => displayFolder(source);

  @override
  Future<void> discard(WidgetRef ref, String sourceId) async {
    ref.invalidate(localLibraryProvider(sourceId)); // closes its catalog
    final dir = Directory(localDataDir(ref.read(appDataDirProvider), sourceId));
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

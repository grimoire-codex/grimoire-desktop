import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/open_file.dart';
import 'disk_cache.dart';
import 'offline_items.dart';

/// Forgets everything kept here from one library: its downloads, its pictures,
/// and the files opened in other apps. Nothing waits on it.
void forgetFiles(WidgetRef ref, String sourceId) {
  unawaited(ref.read(offlineItemsProvider.notifier).removeAll(sourceId));
  unawaited(ref.read(diskCacheProvider).forget(sourceId));
  unawaited(forgetPassingFiles());
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
}

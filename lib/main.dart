import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_app/app/app.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:path_provider/path_provider.dart';

import 'local/desktop_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Rendered pages are large once decoded (a 1600px page is ~10 MB); keep a
  // few dozen around so scrolling back doesn't render them again.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 400 << 20;
  final appData = await getApplicationSupportDirectory();
  runApp(
    ProviderScope(
      // Screens offer their own "Try again"; don't retry failed requests behind
      // the user's back (an expired sign-in would just fail again).
      retry: (_, _) => null,
      overrides: [
        appHostProvider.overrideWithValue(desktopHost),
        appDataDirProvider.overrideWithValue(appData.path),
      ],
      child: const GrimoireApp(),
    ),
  );
}

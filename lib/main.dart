import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Rendered pages are large once decoded (a 1600px page is ~10 MB); keep a
  // few dozen around so scrolling back doesn't refetch.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 400 << 20;
  runApp(
    ProviderScope(
      // Screens offer their own "Try again"; don't retry failed requests behind
      // the user's back (an expired sign-in would just fail again).
      retry: (_, _) => null,
      child: const GrimoireDesktopApp(),
    ),
  );
}

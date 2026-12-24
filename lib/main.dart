import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:grimoire_app/app/app.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/campaigns/time_zone.dart';
import 'package:grimoire_app/widgets/open_file.dart';
import 'package:path_provider/path_provider.dart';

import 'local/desktop_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Rendered pages are large once decoded (a 1600px page is ~10 MB); keep a
  // few dozen around so scrolling back doesn't render them again.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 400 << 20;
  unawaited(forgetPassingFiles()); // Whatever the last run opened elsewhere.
  final appData = await getApplicationSupportDirectory();
  final zone = detectTimeZone() ?? await _systemTimeZone();
  runApp(
    ProviderScope(
      // Screens offer their own "Try again"; don't retry failed requests behind
      // the user's back (an expired sign-in would just fail again).
      retry: (_, _) => null,
      overrides: [
        appHostProvider.overrideWithValue(desktopHost),
        appDataDirProvider.overrideWithValue(appData.path),
        localTimeZoneProvider.overrideWithValue(zone),
      ],
      child: const GrimoireApp(),
    ),
  );
}

/// Asked of the system where no file names the time zone (Windows).
Future<String?> _systemTimeZone() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } on PlatformException {
    return null;
  }
}

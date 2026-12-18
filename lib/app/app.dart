import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sources/sources_controller.dart';
import '../widgets/async_body.dart';
import 'router.dart';
import 'theme.dart';

class GrimoireDesktopApp extends ConsumerWidget {
  const GrimoireDesktopApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    final theme = grimoireTheme();
    if (!sources.hasValue) {
      // Reading the saved libraries (and their Keychain entries) takes a moment.
      return MaterialApp(
        title: 'Grimoire',
        theme: theme,
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: sources.hasError
              ? ErrorMessage(error: sources.error!, onRetry: () => ref.invalidate(sourcesProvider))
              : const SizedBox.shrink(),
        ),
      );
    }
    return MaterialApp.router(
      title: 'Grimoire',
      theme: theme,
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
    );
  }
}

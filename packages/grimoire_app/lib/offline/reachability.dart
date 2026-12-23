import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../library/browse_providers.dart' show onServerProvider;
import '../sources/client_providers.dart';

/// Whether the open library's server can be reached.
///
/// Taken to be so until a request finds otherwise; every answer keeps it up to
/// date. While it can't be reached it is asked again now and then, and at once
/// when the app comes back to the front.
class Reachability extends Notifier<bool> {
  static const retryEvery = Duration(seconds: 20);

  Timer? _retry;
  bool _asking = false;

  @override
  bool build() {
    final client = ref.watch(onServerProvider) ? ref.watch(activeClientProvider) : null;
    if (client == null) return true;
    client.onReached = _report;
    final life = AppLifecycleListener(
      onResume: () {
        if (!state) unawaited(check());
      },
    );
    ref.onDispose(() {
      client.onReached = null;
      life.dispose();
      _retry?.cancel();
      _retry = null;
    });
    return true;
  }

  void _report(bool reached) {
    if (!ref.mounted) return;
    if (reached) {
      _retry?.cancel();
      _retry = null;
    } else {
      _retry ??= Timer.periodic(retryEvery, (_) => unawaited(check()));
    }
    if (state != reached) state = reached;
  }

  /// Asks the server now; the answer reports itself.
  Future<void> check() async {
    final client = ref.read(activeClientProvider);
    if (client == null || _asking) return;
    _asking = true;
    try {
      await client.health();
    } on GrimoireException {
      // Reported.
    } finally {
      _asking = false;
    }
  }
}

final reachabilityProvider = NotifierProvider<Reachability, bool>(Reachability.new);

/// Counts the times the server came back, so what failed to load meanwhile
/// loads again.
final reconnectsProvider = NotifierProvider<Reconnects, int>(Reconnects.new);

class Reconnects extends Notifier<int> {
  @override
  int build() {
    ref.listen(reachabilityProvider, (was, now) {
      if (was == false && now) state = state + 1;
    });
    return 0;
  }
}

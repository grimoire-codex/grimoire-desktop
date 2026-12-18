import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'source.dart';
import 'sources_controller.dart';

/// Sent as User-Agent, so the server's list of sign-ins names this app.
const desktopUserAgent = 'GrimoireDesktop/0.1 (macOS)';

typedef ClientFactory = GrimoireClient Function(
  Uri baseUrl,
  Credentials credentials,
  CredentialsListener? onChanged,
);

typedef CredentialsListener = void Function(Credentials credentials);

/// Makes the HTTP clients. Tests override it to talk to a mock server.
final clientFactoryProvider = Provider<ClientFactory>(
  (ref) =>
      (baseUrl, credentials, onChanged) => GrimoireClient(
        baseUrl: baseUrl,
        credentials: credentials,
        userAgent: desktopUserAgent,
        onCredentialsChanged: onChanged,
      ),
);

/// The client for one saved source, kept for as long as the app runs.
///
/// Credential changes the client makes itself (a refresh, a sign-in through
/// it, a rejected refresh) are written back to the source, so they reach the
/// Keychain and the UI notices a sign-out.
final clientForSourceProvider = Provider.family<GrimoireClient, String>((ref, sourceId) {
  final source = ref.read(sourcesProvider).requireValue.byId(sourceId);
  if (source == null) throw StateError('No source $sourceId');
  final controller = ref.read(sourcesProvider.notifier);
  final client = ref.read(clientFactoryProvider)(
    source.baseUrl,
    source.credentials,
    (credentials) => controller.updateCredentials(sourceId, credentials),
  );
  ref.onDispose(client.close);
  return client;
});

final activeSourceIdProvider = Provider<String?>(
  (ref) => ref.watch(sourcesProvider.select((s) => s.value?.activeId)),
);

/// The open source, rebuilt when its name, sign-in or user changes.
final activeSourceProvider = Provider<Source?>(
  (ref) => ref.watch(sourcesProvider.select((s) => s.value?.active)),
);

/// The client for the open source; everything library-related reads through it.
final activeClientProvider = Provider<GrimoireClient?>((ref) {
  final id = ref.watch(activeSourceIdProvider);
  return id == null ? null : ref.watch(clientForSourceProvider(id));
});

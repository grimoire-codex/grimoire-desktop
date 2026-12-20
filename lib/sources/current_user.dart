import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import 'client_providers.dart';
import 'source.dart';

/// Who is signed in to the open server: their id, role and campaign access.
/// Null for a local library or while signed out. Fetched again when the
/// source, or who is signed in to it, changes; not on every token refresh.
final currentUserProvider = FutureProvider<AuthMeResponse?>((ref) async {
  final key = ref.watch(
    activeSourceProvider.select((s) => (s?.id, s?.kind, s?.isSignedIn, s?.username)),
  );
  if (key.$1 == null || key.$2 != SourceKind.remote || key.$3 != true) return null;
  final client = ref.read(activeClientProvider);
  return client?.me();
});

/// Whether the open server is signed in to as a campaign's guest: saved with
/// the sign-in, and confirmed by the role the server reports.
final isGuestProvider = Provider<bool>(
  (ref) =>
      ref.watch(activeSourceProvider.select((s) => s?.guest == true)) ||
      ref.watch(currentUserProvider.select((u) => u.value?.role == guestRole)),
);

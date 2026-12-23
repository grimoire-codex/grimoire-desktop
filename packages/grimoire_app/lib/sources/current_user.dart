import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../library/library_prefs.dart' show libraryPrefsStoreProvider;
import '../offline/reachability.dart' show reconnectsProvider;
import 'client_providers.dart';
import 'source.dart';

/// Who is signed in to the open server: their id, role and campaign access.
/// Null for a local library or while signed out. Fetched again when the
/// source, or who is signed in to it, changes; not on every token refresh.
/// While the server can't be reached it is who they were last time, so reading
/// progress and preferences are still theirs.
final currentUserProvider = FutureProvider<AuthMeResponse?>((ref) async {
  final key = ref.watch(
    activeSourceProvider.select((s) => (s?.id, s?.kind, s?.isSignedIn, s?.username)),
  );
  if (key.$1 == null || key.$2 != SourceKind.remote || key.$3 != true) return null;
  ref.watch(reconnectsProvider);
  final client = ref.read(activeClientProvider);
  if (client == null) return null;
  final store = ref.read(libraryPrefsStoreProvider);
  final slot = 'user:${key.$1}:${key.$4 ?? ''}';
  final saved = await store.read(slot);
  final known = saved.isEmpty ? null : AuthMeResponse.fromJson(saved);
  try {
    // Someone known isn't kept waiting on a server that may not answer.
    final me = known == null ? await client.me() : await client.me().timeout(_patience);
    await store.write(slot, me.toJson());
    return me;
  } on GrimoireException catch (e) {
    if (known == null || !e.isUnreachable) rethrow;
    return known;
  } on TimeoutException {
    return known;
  }
});

const _patience = Duration(seconds: 5);

/// Whether the open server is signed in to as a campaign's guest: saved with
/// the sign-in, and confirmed by the role the server reports.
final isGuestProvider = Provider<bool>(
  (ref) =>
      ref.watch(activeSourceProvider.select((s) => s?.guest == true)) ||
      ref.watch(currentUserProvider.select((u) => u.value?.role == guestRole)),
);

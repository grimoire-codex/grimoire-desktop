import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';

GrimoireClient _client(Ref ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) throw StateError('Characters live on a server; no server library is open');
  return client;
}

/// Every character the user can read: their own, and their parties'.
final charactersProvider = FutureProvider.autoDispose<List<CharacterSummary>>(
  (ref) async => (await _client(ref).characters()).characters,
);

/// The sheets the user can make characters with.
final characterSchemasProvider = FutureProvider.autoDispose<List<SchemaSummary>>(
  (ref) async => (await _client(ref).characterSchemas()).schemas,
);

/// The campaigns a character can be placed in. Optional everywhere it is
/// offered, so a list that will not load is just empty.
final placeableCampaignsProvider = FutureProvider.autoDispose<List<CampaignOut>>((ref) async {
  try {
    return placeableCampaigns(await _client(ref).campaigns());
  } on GrimoireException {
    return const [];
  }
});

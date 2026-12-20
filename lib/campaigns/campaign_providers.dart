import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../characters/character_providers.dart';
import '../sources/client_providers.dart';

GrimoireClient campaignClient(Ref ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) throw StateError('Campaigns live on a server; no server library is open');
  return client;
}

/// The user's campaigns and open invitations; archived ones too with `true`.
final campaignsProvider = FutureProvider.autoDispose.family<List<CampaignOut>, bool>(
  (ref, includeArchived) => campaignClient(ref).campaigns(includeArchived: includeArchived),
);

final campaignProvider = FutureProvider.autoDispose.family<CampaignOut, String>(
  (ref, id) => campaignClient(ref).campaign(id),
);

/// Every character played in a campaign, the viewer's and their party's.
final campaignCharactersProvider = FutureProvider.autoDispose
    .family<List<CharacterSummary>, String>(
      (ref, id) async => (await campaignClient(ref).characters(campaignId: id)).characters,
    );

/// The systems a campaign can be set in, containers left out.
final playableSystemsProvider = FutureProvider.autoDispose<List<SystemSummary>>(
  (ref) async => playableSystems(await campaignClient(ref).systems(includeChildren: true)),
);

final eligibleMembersProvider = FutureProvider.autoDispose.family<List<EligibleMemberOut>, String>(
  (ref, id) => campaignClient(ref).eligibleCampaignMembers(id),
);

/// The campaign's schedule and its next ten sessions.
final campaignScheduleProvider = FutureProvider.autoDispose.family<ScheduleOut, String>(
  (ref, id) => campaignClient(ref).campaignSchedule(id),
);

/// Everyone's answers for the next sessions.
final campaignAvailabilityProvider = FutureProvider.autoDispose.family<AvailabilityOut, String>(
  (ref, id) => campaignClient(ref).campaignAvailability(id),
);

/// The user's calendar feed links; with a campaign id, that campaign's too.
final calendarSubscriptionProvider = FutureProvider.autoDispose
    .family<CalendarSubscriptionOut, String?>(
      (ref, campaignId) => campaignClient(ref).calendarSubscription(campaignId: campaignId),
    );

/// After a change to campaign [id]: its page, the lists that show it, and the
/// character screens that name campaigns.
void campaignChanged(WidgetRef ref, [String? id]) {
  if (id != null) {
    ref.invalidate(campaignProvider(id));
    ref.invalidate(campaignCharactersProvider(id));
    ref.invalidate(campaignScheduleProvider(id));
    ref.invalidate(campaignAvailabilityProvider(id));
  }
  ref.invalidate(campaignsProvider);
  ref.invalidate(placeableCampaignsProvider);
  ref.invalidate(charactersProvider);
}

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

/// The library items and files linked to a campaign that the user may see.
final campaignResourcesProvider = FutureProvider.autoDispose
    .family<List<LinkedResourceOut>, String>(
      (ref, id) => campaignClient(ref).campaignResources(id),
    );

/// The GM's categories for a campaign's resources.
final campaignCategoriesProvider = FutureProvider.autoDispose
    .family<List<CampaignCategoryOut>, String>(
      (ref, id) => campaignClient(ref).campaignCategories(id),
    );

/// Settings every user reads: which library sections are hidden, and
/// whether campaign uploads are turned off.
final uiSettingsProvider = FutureProvider.autoDispose<UISettingsResponse>(
  (ref) => campaignClient(ref).uiSettings(),
);

/// The library's tags, for picking everything that carries one.
final libraryTagsProvider = FutureProvider.autoDispose<List<TagListItem>>(
  (ref) => campaignClient(ref).tags(),
);

/// One search of the resource picker: a type, a query, and for books a system.
typedef ResourceQuery = ({String type, String query, String? systemId});

final resourceSearchProvider = FutureProvider.autoDispose
    .family<List<ResourceSearchHit>, ResourceQuery>(
      (ref, q) =>
          campaignClient(ref)
              .searchResources(query: q.query, resourceType: q.type, systemId: q.systemId),
    );

/// A system's books for a new campaign, its core ones suggested.
final suggestedResourcesProvider = FutureProvider.autoDispose
    .family<List<SuggestedResourceOut>, String>(
      (ref, systemId) => campaignClient(ref).suggestedResources(systemId),
    );

/// After a change to campaign [id]: its page, the lists that show it, and the
/// character screens that name campaigns.
void campaignChanged(WidgetRef ref, [String? id]) {
  if (id != null) {
    ref.invalidate(campaignProvider(id));
    ref.invalidate(campaignCharactersProvider(id));
    ref.invalidate(campaignScheduleProvider(id));
    ref.invalidate(campaignAvailabilityProvider(id));
    ref.invalidate(campaignResourcesProvider(id));
    ref.invalidate(campaignCategoriesProvider(id));
  }
  ref.invalidate(campaignsProvider);
  ref.invalidate(placeableCampaignsProvider);
  ref.invalidate(charactersProvider);
}

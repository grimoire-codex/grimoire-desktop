import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// A session date (`YYYY-MM-DD`) as "Fri, Jan 3"; the raw text if it is not a date.
String sessionDate(String? date) {
  if (date == null || date.isEmpty) return '';
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  return '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
}

/// The campaign's banner, keyed on `updated_at` so a replaced one is fetched again.
GrimoireImage? bannerImage(GrimoireClient client, CampaignOut campaign) => campaign.hasBanner
    ? GrimoireImage(
        'campaign/${campaign.id}/banner/${campaign.updatedAt}',
        () => client.campaignBanner(campaign.id, version: campaign.updatedAt),
      )
    : null;

/// A member's character art; [version] changes when it is replaced.
GrimoireImage? memberArtImage(
  GrimoireClient client,
  String campaignId,
  CampaignMemberOut member, {
  String version = '',
}) => member.hasArt == true && member.id != null
    ? GrimoireImage(
        'campaign/$campaignId/art/${member.id}/$version',
        () => client.campaignMemberArt(
          campaignId,
          member.id!,
          version: version.isEmpty ? null : version,
        ),
      )
    : null;

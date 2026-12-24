import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../widgets/grimoire_image.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// A session date (`YYYY-MM-DD`) as "Fri, Jan 3", with the year when
/// [withYear]; the raw text if it is not a date.
String sessionDate(String? date, {bool withYear = false}) {
  if (date == null || date.isEmpty) return '';
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  final day = '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
  return withYear ? '$day, ${d.year}' : day;
}

/// A schedule's `HH:MM` as the computer shows times ("7:30 PM" or "19:30").
String? sessionTime(BuildContext context, String? clock) {
  final c = parseClock(clock);
  if (c == null) return null;
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: c.hour, minute: c.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

/// A schedule in one line: "Weekly - Friday · 7:30 PM (America/Vancouver)".
String scheduleLine(BuildContext context, ScheduleDraft schedule) {
  final time = sessionTime(context, schedule.timeLocal);
  final zone = (schedule.timezone ?? '').isEmpty ? '' : ' (${schedule.timezone})';
  return time == null ? schedule.description : '${schedule.description} · $time$zone';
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

/// A moment as "Jan 3, 2026, 7:30 PM".
String formatDateTime(DateTime at) {
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minute = at.minute.toString().padLeft(2, '0');
  return '${_months[at.month - 1]} ${at.day}, ${at.year}, $hour:$minute ${at.hour < 12 ? 'AM' : 'PM'}';
}

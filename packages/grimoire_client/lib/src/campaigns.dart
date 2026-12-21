/// Rules about campaigns the screens share: how the list is grouped, what the
/// viewer may do on a campaign's page, and how its characters are grouped.
/// Mirrors the web's `CampaignsView.tsx`, `CampaignDetailView.tsx`,
/// `CampaignEditor.tsx` and `campaignCharacterGroups.ts`. The server enforces
/// every rule here; these only decide what the screens offer.
library;

import 'characters.dart';
import 'generated/models.g.dart';

/// The campaigns list as the web lays it out.
typedef CampaignGroups = ({
  List<CampaignOut> invitations,
  List<CampaignOut> running,
  List<CampaignOut> joined,
  List<CampaignOut> personal,
  List<CampaignOut> archived,
});

/// [campaigns] split into open invitations, the group campaigns [userId] runs,
/// the ones they joined, their personal ones, and the archived ones. Each list
/// but the invitations leads with the campaign anyone opened last.
CampaignGroups groupCampaigns(List<CampaignOut> campaigns, String? userId) {
  final invitations = [
    for (final c in campaigns)
      if (c.invitationStatus == 'invited') c,
  ];
  final accepted = [
    for (final c in campaigns)
      if (c.invitationStatus != 'invited') c,
  ]..sort((a, b) => (b.lastAccessedAt ?? '').compareTo(a.lastAccessedAt ?? ''));
  final active = [
    for (final c in accepted)
      if (!c.isArchived) c,
  ];
  bool mine(CampaignOut c) => c.ownerId == userId;
  return (
    invitations: invitations,
    running: [
      for (final c in active)
        if (mine(c) && c.isGmCampaign == true) c,
    ],
    joined: [
      for (final c in active)
        if (!mine(c)) c,
    ],
    personal: [
      for (final c in active)
        if (mine(c) && c.isGmCampaign != true) c,
    ],
    archived: [
      for (final c in accepted)
        if (c.isArchived) c,
    ],
  );
}

/// Players who have joined, not counting the GM.
int acceptedPlayers(CampaignOut campaign) =>
    campaign.members.where((m) => m.status == 'accepted' && m.isOwner != true).length;

/// What the signed-in user may do on one campaign's page.
class CampaignRights {
  CampaignRights(this.campaign, {required this.userId, this.role, this.campaignAccess});

  final CampaignOut campaign;
  final String? userId;

  /// The user's server role: admin, gm, player or guest.
  final String? role;

  /// False when an admin has turned the user's campaign access off.
  final bool? campaignAccess;

  /// Only the owner runs the campaign. An admin who joined it is a player here.
  bool get isOwner => campaign.ownerId == userId;
  bool get isGroup => campaign.isGmCampaign == true;
  bool get selfDisabled => campaignAccess == false;
  bool get isArchived => campaign.isArchived;

  /// Editing the campaign, its banner and its people.
  bool get canManage => isOwner && !campaign.locked && !selfDisabled;

  /// Inviting needs the owner to be a GM or an admin as well.
  bool get canAddPeople => canManage && isGroup && (role == 'gm' || role == 'admin');

  /// Seeing, sharing, re-coding and removing a group campaign's guests: the
  /// owner's, whatever their role now. Shown only while the server allows guests.
  bool get canManageGuests => canManage && isGroup;

  /// Making new guests needs what inviting does.
  bool get canAddGuests => canAddPeople;

  /// A guest takes part in their campaign but never creates one.
  bool get isGuest => role == 'guest';

  /// Archiving stays open while archived: it is the only way back out.
  bool get canArchive => isOwner && !selfDisabled && campaign.ownerHasCampaignAccess;

  bool get isAcceptedMember => campaign.members.any(
    (m) => m.userId == userId && m.status == 'accepted' && m.isOwner != true,
  );

  /// Leaving is the member's own call, archived or not. Owners delete instead.
  bool get canLeave => !isOwner && isAcceptedMember;

  /// Bringing one of your characters to the table, while it is writable.
  bool get canAddCharacter =>
      (isOwner || isAcceptedMember) && !campaign.locked && !isArchived && !selfDisabled;

  /// Writing notes, for anyone at the table while the campaign is writable.
  /// Each note says besides whether this user may edit or delete it.
  bool get canWriteNotes => !campaign.locked && !isArchived && !selfDisabled;

  /// Why the campaign is read-only, naming first the cause the owner can act on.
  String? get readOnlyNotice {
    if (isArchived) return 'This campaign is archived, so it is read-only.';
    if (campaign.locked) {
      return "This campaign is read-only: its owner's campaign access is turned off.";
    }
    if (selfDisabled && isOwner) {
      return 'Your campaign access is turned off, so this campaign is read-only.';
    }
    return null;
  }

  /// Whether the user may change [member]'s character name: the GM, or themselves.
  bool canRename(CampaignMemberOut member) =>
      member.isOwner != true && (canManage || member.userId == userId) && !campaign.locked;

  /// Whether the user may change [member]'s art, token and sheet: their own,
  /// or, for the GM, their players'. The owner row has no membership to hold
  /// them. Locked covers archived too.
  bool canEditMedia(CampaignMemberOut member) =>
      member.id != null &&
      member.isOwner != true &&
      (member.userId == userId || canManage) &&
      !campaign.locked;

  /// A personal campaign's owner keeps their token on the campaign, and only
  /// they set it. A group campaign's GM has no token there, as on the web.
  bool get canEditOwnerToken => isOwner && !isGroup && !campaign.locked && !selfDisabled;

  bool canRemove(CampaignMemberOut member) =>
      canManage && member.userId != userId && member.isOwner != true;

  /// Setting up, pausing or removing the schedule. Only group campaigns keep one.
  bool get canEditSchedule => canManage && isGroup;

  /// Calling a session off, or back on: the GM's, like the schedule.
  bool get canCancelSessions => canManage && isGroup;

  /// Whether the user may answer for [rowUserId] on the availability chart:
  /// for themselves, or, as the GM, for anyone at the table. An admin who
  /// joined is a player here too.
  bool canAnswerFor(String rowUserId) =>
      !campaign.locked && !isArchived && (rowUserId == userId || isOwner);
}

/// The members a campaign's page lists, GM apart from the players and guests.
typedef CampaignRoster = ({
  CampaignMemberOut? gm,
  List<CampaignMemberOut> players,
  List<CampaignMemberOut> guests,
});

CampaignRoster campaignRoster(CampaignOut campaign) => (
  gm: campaign.members.where((m) => m.isOwner == true).firstOrNull,
  players: [
    for (final m in campaign.members)
      if (m.isOwner != true && m.isGuest != true) m,
  ],
  guests: [
    for (final m in campaign.members)
      if (m.isGuest == true) m,
  ],
);

String memberName(CampaignMemberOut m) =>
    (m.displayName ?? '').trim().isNotEmpty ? m.displayName!.trim() : m.username;

/// One player's characters in a campaign: who they play now, and who came before.
class CharacterGroup {
  CharacterGroup({required this.userId, required this.name, required this.isGm});

  final String userId;
  final String name;
  final bool isGm;
  final active = <CharacterSummary>[];
  final inactive = <CharacterSummary>[];
}

/// A campaign's characters grouped by player: the GM first (their sheets are
/// the table's NPCs, or a solo game's party), then the viewer, then everyone
/// else by name. The retired and the dead are kept apart and keep the server's
/// order, most recently changed first.
List<CharacterGroup> groupCharactersByOwner(
  List<CharacterSummary> characters, {
  String? gmId,
  String? viewerId,
}) {
  final groups = <String, CharacterGroup>{};
  for (final c in characters) {
    final group = groups.putIfAbsent(
      c.userId,
      () => CharacterGroup(
        userId: c.userId,
        name: c.ownerName,
        isGm: gmId != null && c.userId == gmId,
      ),
    );
    (isActiveStatus(c.status) ? group.active : group.inactive).add(c);
  }
  int rank(CharacterGroup g) => g.isGm ? 0 : (g.userId == viewerId ? 1 : 2);
  final sorted = groups.values.toList()
    ..sort((a, b) {
      final byRank = rank(a) - rank(b);
      return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  for (final g in sorted) {
    g.active.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
  return sorted;
}

/// The user's own characters not yet in [campaignId], playing ones first, to
/// bring one to the table. Only their own: a character is placed by its owner.
List<CharacterSummary> attachableCharacters(List<CharacterSummary> all, String campaignId) {
  final mine = [
    for (final c in all)
      if (c.owned && c.campaignId != campaignId) c,
  ];
  return [
    ...mine.where((c) => isActiveStatus(c.status)),
    ...mine.where((c) => !isActiveStatus(c.status)),
  ];
}

/// The systems a campaign can be played in. A container ("Dungeons & Dragons")
/// is a folder grouping whose books live on its children, so it is left out.
List<SystemSummary> playableSystems(List<SystemSummary> systems) => [
  for (final s in systems)
    if (s.containerKind.isEmpty) s,
];

/// The editor's system choice: none, a library system, or a name typed in for
/// a system the library does not have.
sealed class SystemChoice {
  const SystemChoice();
}

class NoSystem extends SystemChoice {
  const NoSystem();
}

class LibrarySystem extends SystemChoice {
  const LibrarySystem(this.id);
  final String id;
}

class TypedSystem extends SystemChoice {
  const TypedSystem(this.name);
  final String name;
}

SystemChoice systemChoiceOf(CampaignOut? campaign) {
  if (campaign == null) return const NoSystem();
  if ((campaign.systemId ?? '').isNotEmpty) return LibrarySystem(campaign.systemId!);
  if ((campaign.systemName ?? '').isNotEmpty) return TypedSystem(campaign.systemName!);
  return const NoSystem();
}

/// [choice] as the two fields the server stores. An empty string clears a
/// field on an edit, where null would leave it as it was.
({String systemId, String systemName}) systemFields(SystemChoice choice) => switch (choice) {
  NoSystem() => (systemId: '', systemName: ''),
  LibrarySystem(:final id) => (systemId: id, systemName: ''),
  TypedSystem(:final name) => (systemId: '', systemName: name.trim()),
};

// The admin's People area: accounts, guests and access grants, as the web's
// UsersTab, GuestsSection and UserAccessGrantsSection show them.

import 'generated/models.g.dart';

/// The roles an account can have, in the order the pickers list them.
const accountRoles = ['player', 'gm', 'admin'];

const _roleLabels = {'player': 'Player', 'gm': 'GM', 'admin': 'Admin'};

String roleLabel(String? role) => _roleLabels[role] ?? role ?? 'Player';

const _levelLabels = {'gm': 'GMs and admins only', 'admin': 'Admins only'};

String accessLevelLabel(String level) => _levelLabels[level] ?? level;

/// Whether a GM can be granted past [level]. A GM already sees what is kept
/// to GMs and admins, so only admin-only systems and books are worth a grant,
/// and a grant is always at the admin level (a "gm" one changes nothing).
bool grantable(String? level) => level == 'admin';

/// The level every grant is made at.
const grantLevel = 'admin';

/// Whether [user] may hold API keys: admins always, anyone else once granted.
bool holdsApiKeys(UserOut user) => user.role == 'admin' || user.apiKeysEnabled;

/// The permissions [user] has, as the users list labels them, in its order.
/// API keys and share links only count while the server allows them at all.
List<String> permissionBadges(
  UserOut user, {
  required bool apiKeysOn,
  required bool shareLinksOn,
}) => [
  if (user.campaignAccess) 'Campaigns',
  if (apiKeysOn && holdsApiKeys(user)) 'API keys',
  if (shareLinksOn && user.shareLinksAllowed) 'Share links',
  if (user.allowExplicit) 'Explicit',
];

/// The share-link overrides an admin can pick for one account.
const shareLinkChoices = {'role': 'Follow role', 'allow': 'Allow', 'deny': 'Deny'};

const _shareSources = {
  'role': '(from role)',
  'user': '(set for this user)',
  'disabled': '(turned off on this server)',
  'guest': "(guests can't share)",
};

/// What an account's share-link permission comes to, and which layer said so:
/// "Allowed (from role)".
String shareLinksStatus(UserOut user) =>
    '${user.shareLinksAllowed ? 'Allowed' : 'Not allowed'} '
            '${_shareSources[user.shareLinksSource] ?? ''}'
        .trim();

/// [user] with an update's answer laid over it. The answer always carries
/// every field it has (a null email is a cleared one), and leaves out what an
/// update doesn't change (owned campaigns, activity), so those are kept.
UserOut withUpdate(UserOut user, UserUpdateResponse update) =>
    UserOut.fromJson({...user.toJson(), ...update.toJson()});

/// A server time, which comes without its zone (it is UTC), or null.
DateTime? utcTime(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final zoned = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(iso) ? iso : '${iso}Z';
  return DateTime.tryParse(zoned);
}

/// How long ago [at] was, as the web words it: "just now", "5 minutes ago",
/// "yesterday", "3 months ago". A time ahead of [now] reads as now.
String timeAgo(DateTime at, DateTime now) {
  final seconds = now.difference(at).inSeconds;
  if (seconds < 60) return 'just now';
  const steps = [('minute', 60), ('hour', 24), ('day', 30), ('month', 12)];
  var value = seconds / 60;
  for (final (unit, size) in steps) {
    if (value < size) return _ago(value.round(), unit);
    value /= size;
  }
  return _ago(value.round(), 'year');
}

String _ago(int n, String unit) => switch ((n, unit)) {
  (1, 'day') => 'yesterday',
  (1, 'month' || 'year') => 'last $unit',
  (1, _) => '1 $unit ago',
  _ => '$n ${unit}s ago',
};

/// How fresh activity is, for fading the people who have drifted away.
enum Recency { never, day, month, older }

Recency recency(DateTime? at, DateTime now) {
  if (at == null) return Recency.never;
  final age = now.difference(at);
  if (age < const Duration(days: 1)) return Recency.day;
  if (age < const Duration(days: 30)) return Recency.month;
  return Recency.older;
}

/// Where a guest belongs: its campaign, or its league marked as one; null once
/// that was deleted.
String? guestPlace(GuestAccountOut guest) => guest.guestScope == 'wargame'
    ? (guest.leagueName == null ? null : '${guest.leagueName} (league)')
    : guest.campaignName;

/// What a guest is called in lists: its nickname, or its id when it has none.
String guestAccountName(GuestAccountOut guest) => guest.displayName ?? guest.id;

/// The guests a merge into [target] folds in: everyone selected but the target.
List<String> mergeSources(Iterable<String> selected, String? target) => [
  for (final id in selected)
    if (id != target) id,
];

/// The accounts [selected] guests can be merged into: one of themselves when
/// two or more are picked, or any permanent account.
({List<GuestAccountOut> guests, List<UserOut> users}) mergeTargets(
  List<GuestAccountOut> guests,
  Set<String> selected,
  List<UserOut> users,
) => (
  guests: selected.length > 1
      ? [
          for (final g in guests)
            if (selected.contains(g.id)) g,
        ]
      : const [],
  users: users,
);

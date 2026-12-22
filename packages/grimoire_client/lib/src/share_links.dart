// Share links: what one item's public link looks like, and what can be done
// with it. Mirrors the web's components/share.

import 'generated/models.g.dart';

/// The expiry choices for a new link, in days; null never expires.
const shareExpiryChoices = <({int? days, String label})>[
  (days: 1, label: '1 day'),
  (days: 7, label: '7 days'),
  (days: 30, label: '30 days'),
  (days: 90, label: '90 days'),
  (days: 365, label: '365 days'),
  (days: null, label: 'Never'),
];

/// A new link's expiry until the sharer picks another: a week.
const defaultShareExpiry = 7;

/// What a link can point at, by its `resource_type`.
const shareTypeLabels = {
  'book': 'Book',
  'map': 'Map',
  'token': 'Token',
  'audio': 'Audio',
  'model': '3D model',
};

/// Each link state's name. Only `active` works; the rest say why not.
const shareStateLabels = {
  'active': 'Active',
  'disabled': 'Off',
  'revoked': 'Revoked',
  'expired': 'Expired',
  'suspended': 'Suspended',
  'unavailable': 'Unavailable',
  'lost': 'Lost',
};

/// Why a link is in its state, for the badge's tooltip.
const shareStateHints = {
  'active': 'Anyone with the link can open it.',
  'disabled': 'Share links are turned off on this server.',
  'revoked': 'This link was revoked and no longer works.',
  'expired': 'This link has expired.',
  'suspended': "Not working while its owner isn't allowed to share. It works again if they are.",
  'unavailable':
      'Not working: the item is gone or missing on disk, or its owner can no longer open it.',
  'lost':
      "This link no longer works because the server's secret key changed. Revoke it and make "
      'a new one.',
};

/// Whether the signed-in user may make share links: the server has them on,
/// and its answer for this user (their role, any override, never a guest).
bool canShareLinks(AuthMeResponse? me, UISettingsResponse? ui) =>
    me != null && me.role != 'guest' && (ui?.shareLinksEnabled ?? false) && me.shareLinksAllowed;

/// Why a password can't be used, or null: empty is fine (no password).
String? sharePasswordProblem(String password, int minLength) =>
    password.isNotEmpty && password.length < minLength ? 'At least $minLength characters.' : null;

/// A link's heading: the item's name in lists spanning many items
/// ([showItem]), otherwise its label, falling back to the file's name.
String shareLinkTitle(ShareLinkOut link, {bool showItem = false}) {
  if (showItem) return link.resourceName.isNotEmpty ? link.resourceName : link.filename;
  return link.label.isNotEmpty ? link.label : link.filename;
}

/// The line under a link's heading: its type (in lists of many items), when
/// it expires, how often it was opened and when last. [when] formats a time.
String shareLinkFacts(
  ShareLinkOut link, {
  bool showItem = false,
  required String? Function(String? iso) when,
}) {
  final expires = when(link.expiresAt);
  final lastUsed = when(link.lastUsedAt);
  return [
    if (showItem) shareTypeLabels[link.resourceType] ?? link.resourceType,
    expires == null ? 'Never expires' : 'Expires $expires',
    link.useCount == 1 ? '1 use' : '${link.useCount} uses',
    if (lastUsed != null) 'last used $lastUsed',
  ].join(' · ');
}

/// Whether the file itself can be handed out: not for a revoked link, and not
/// behind a password, which a VTT or chat loading the file can't type.
bool canCopyShareFile(ShareLinkOut link) =>
    link.state != 'revoked' && !link.hasPassword && (link.fileUrl?.isNotEmpty ?? false);

/// Whether the share page's link can be copied: any link not revoked.
bool canCopyShareLink(ShareLinkOut link) =>
    link.state != 'revoked' && (link.url?.isNotEmpty ?? false);

const _loopback = {'localhost', '127.0.0.1', '::1', '[::1]'};

/// The address to hand out for a link the server built from its BASE_URL.
///
/// BASE_URL defaults to http://localhost:9481, and a server that never set it
/// would give out links pointing at the recipient's own machine. When the
/// link's host is a loopback one but this app reached the server elsewhere,
/// the address this app uses is the better guess. A configured BASE_URL (the
/// public address behind a reverse proxy) is used as it is.
String publicShareUrl(String url, Uri server) {
  final parsed = Uri.tryParse(url);
  if (parsed == null || !parsed.hasScheme) return url;
  if (_loopback.contains(parsed.host) && !_loopback.contains(server.host)) {
    return server
        .replace(path: parsed.path, query: parsed.hasQuery ? parsed.query : null)
        .toString();
  }
  return url;
}

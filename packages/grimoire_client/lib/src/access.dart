import 'generated/models.g.dart';

// What the admin's Access and Sign-in settings need beyond the models: the
// library's categories, folder rules, and the single sign-on form's rules.
// Mirrors the web's CategoryAccessSection, FolderAccessSection and oidc/.

/// The role-playing categories, in shelf order, and their names.
const categoryLabels = {
  'core': 'Core Rulebooks',
  'starter-set': 'Starter Set',
  'supplement': 'Supplements & Sourcebooks',
  'adventure': 'Adventures & Modules',
  'handout': 'Handouts & Reference',
  'character-sheet': 'Character Sheets',
  'map': 'Maps',
  'magazine': 'Magazines & Zines',
  'homebrew': 'Homebrew',
};

/// Everyone at the table needs the core rules and their character sheet, so
/// the server refuses to restrict those two.
const unrestrictableCategories = {'core', 'character-sheet'};

/// The level that restricts nobody; stored as the absence of an entry.
const openLevel = 'open';

/// The levels a category can be given, least strict first.
const categoryLevels = {openLevel: 'Everyone', 'gm': 'GMs and admins only', 'admin': 'Admins only'};

/// The categories that can be restricted, in shelf order, then any other the
/// server has a restriction stored for, so it can be seen and lifted.
List<String> restrictableCategories(Map<String, Object?> stored) => [
  for (final c in categoryLabels.keys)
    if (!unrestrictableCategories.contains(c)) c,
  for (final c in stored.keys.toList()..sort())
    if (!categoryLabels.containsKey(c) && !unrestrictableCategories.contains(c)) c,
];

String categoryLabel(String slug) => categoryLabels[slug] ?? slug;

/// [category]'s level in [stored], `open` when it has none.
String categoryLevel(Map<String, Object?> stored, String category) => switch (stored[category]) {
  final String level when categoryLevels.containsKey(level) => level,
  _ => openLevel,
};

/// [stored] with [category] at [level], as the server takes the whole map.
Map<String, String> withCategoryLevel(Map<String, Object?> stored, String category, String level) =>
    {
      for (final e in stored.entries)
        if (e.key != category && e.value is String) e.key: e.value! as String,
      if (level != openLevel) category: level,
    };

/// The collections that hold books. A folder restriction goes on a folder
/// inside one: the collection itself would restrict a whole shelf. Mirrors
/// the server's `services/folder_access.validate`.
const bookCollections = {'books', 'armory', 'armoury'};

/// Whether [path] is a folder inside a book collection, so it can be restricted.
bool inBookCollection(String path) {
  final parts = path.split('/');
  return parts.length > 1 &&
      parts.last.isNotEmpty &&
      bookCollections.contains(parts.first.toLowerCase());
}

/// The levels a folder can be restricted to.
const folderLevels = {'gm': 'GMs and admins only', 'admin': 'Admins only'};

// ------------------------------------------------------------ single sign-on

/// ID tokens are checked against the provider's published keys, so only
/// public-key algorithms are offered; the server refuses anything else.
const signingAlgs = [
  'RS256',
  'RS384',
  'RS512',
  'ES256',
  'ES384',
  'ES512',
  'PS256',
  'PS384',
  'PS512',
];

/// How a first sign-in finds an existing account to link.
const matchByOptions = {'none': 'Do not match', 'email': 'Email', 'username': 'Username'};

/// A setting by its JSON name, as the single sign-on form addresses them.
Object? settingValue(SettingsResponse s, String key) => s.toJson()[key];

/// A text setting by name, empty when unset.
String settingText(SettingsResponse s, String key) => '${settingValue(s, key) ?? ''}';

/// The flag saying an environment variable pins setting [key]: its name with
/// `_env_locked`, but for three switches named after what they turn on.
String pinKey(String key) => switch (key) {
  'password_auth_enabled' => 'password_auth_env_locked',
  'guest_access_enabled' => 'guest_access_env_locked',
  'library_watch_enabled' => 'library_watch_env_locked',
  _ => '${key}_env_locked',
};

/// Whether an environment variable pins setting [key].
bool settingLocked(SettingsResponse s, String key) => settingValue(s, pinKey(key)) == true;

/// The longest corner radius the sign-in button may have, in pixels.
const maxButtonRadius = 40;

final _hexColor = RegExp(
  r'^#(?:[0-9a-f]{3}|[0-9a-f]{4}|[0-9a-f]{6}|[0-9a-f]{8})$',
  caseSensitive: false,
);

/// [value] (`#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`, alpha last as in CSS)
/// as 0xAARRGGBB; null for an empty or malformed value.
int? hexColor(String value) {
  final v = value.trim();
  if (!_hexColor.hasMatch(v)) return null;
  var hex = v.substring(1);
  if (hex.length <= 4) hex = [for (final c in hex.split('')) '$c$c'].join();
  final rgb = hex.substring(0, 6);
  final alpha = hex.length == 8 ? hex.substring(6) : 'ff';
  return int.parse('$alpha$rgb', radix: 16);
}

/// The corner radius [value] gives, or null for an empty or out-of-range one.
int? buttonRadius(String value) {
  final v = value.trim();
  if (!RegExp(r'^\d+$').hasMatch(v)) return null;
  final n = int.parse(v);
  return n <= maxButtonRadius ? n : null;
}

/// Why [value] can't be saved as sign-in button setting [key], or null when
/// it can. Empty is always fine: it means the theme's own look.
String? buttonValueError(String key, String value) {
  final v = value.trim();
  if (v.isEmpty || key == 'oidc_button_text') return null;
  if (key == 'oidc_button_radius') {
    return buttonRadius(v) == null ? 'Use a whole number from 0 to 40, or leave it empty.' : null;
  }
  return hexColor(v) == null ? 'Use a hex color such as #1a2b3c, or leave it empty.' : null;
}

/// What Autopopulate saves from discovery document [doc]: the issuer always
/// (sign-ins must match the provider's own spelling of it), and each endpoint
/// only where [current] has none. Fields the environment pins are left alone.
Map<String, String> discoveryChanges(
  DiscoverResponse doc,
  String Function(String key) current,
  bool Function(String key) locked,
) {
  final changes = <String, String>{};
  final issuer = doc.issuer ?? '';
  if (issuer.isNotEmpty && !locked('oidc_issuer_url')) changes['oidc_issuer_url'] = issuer;
  void fill(String key, String? value) {
    if (value == null || value.isEmpty || locked(key) || current(key).trim().isNotEmpty) return;
    changes[key] = value;
  }

  fill('oidc_token_issuer', doc.issuer);
  fill('oidc_authorization_endpoint', doc.authorizationEndpoint);
  fill('oidc_token_endpoint', doc.tokenEndpoint);
  fill('oidc_userinfo_endpoint', doc.userinfoEndpoint);
  fill('oidc_jwks_uri', doc.jwksUri);
  fill('oidc_end_session_endpoint', doc.endSessionEndpoint);
  return changes;
}

/// What the server takes to clear the client secret; an empty one changes nothing.
const clearSecret = '__CLEAR__';

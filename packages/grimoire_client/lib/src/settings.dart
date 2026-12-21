import 'generated/models.g.dart';

// Settings: a user's devices, API keys and sidebar stats, named as the web
// names them.

// ------------------------------------------------------------- devices

/// A signed-in device, named so its owner knows it: `Chrome on macOS`, the
/// desktop app, or null when nothing is recognised. Mirrors the web's
/// `describeClient`, which knows browsers only.
String? describeDevice(String? userAgent) {
  final ua = userAgent ?? '';
  if (ua.isEmpty) return null;
  if (ua.contains('GrimoireDesktop')) {
    final os = RegExp(r'\((\w+)').firstMatch(ua)?.group(1);
    return os == null ? 'Grimoire Desktop' : 'Grimoire Desktop on $os';
  }
  if (ua.contains('GrimoireMobile')) return 'Grimoire Mobile';
  // Edge and Chrome both claim Chrome; Chrome claims Safari.
  final browser = ua.contains('Edg/')
      ? 'Edge'
      : RegExp('OPR/|Opera').hasMatch(ua)
      ? 'Opera'
      : ua.contains('Firefox/')
      ? 'Firefox'
      : ua.contains('Chrome/')
      ? 'Chrome'
      : ua.contains('Safari/')
      ? 'Safari'
      : null;
  final platform = RegExp('iPhone|iPad|iPod').hasMatch(ua)
      ? 'iOS'
      : ua.contains('Android')
      ? 'Android'
      : ua.contains('Mac OS X')
      ? 'macOS'
      : ua.contains('Windows')
      ? 'Windows'
      : ua.contains('Linux')
      ? 'Linux'
      : null;
  if (browser != null && platform != null) return '$browser on $platform';
  return browser ?? platform;
}

/// How a session was signed in.
String sessionOrigin(String origin) => switch (origin) {
  'oidc' => 'Single sign-on',
  'guest' => 'Guest code',
  _ => 'Password',
};

// ------------------------------------------------------------ API keys

/// The permission standing for every area, current and future.
const allPermissions = '*';

/// The access levels a key can have to an area, lowest first.
const apiKeyLevels = {'none': 'No access', 'read': 'Read', 'write': 'Read and write'};

const _rank = {'none': 0, 'read': 1, 'write': 2};

int levelRank(String? level) => _rank[level] ?? 0;

/// How the server's permission groups are headed.
const permissionGroups = {
  'library': 'Library',
  'media': 'Media',
  'campaigns': 'Campaigns & personal',
  'admin': 'Administration',
};

/// The web's names for each area, by permission id; others show their id.
const permissionLabels = {
  'stats': 'Statistics',
  'library': 'Library',
  'books': 'Books',
  'systems': 'Game systems',
  'search': 'Search',
  'tags': 'Tags',
  'lookups': 'Lookup lists',
  'maps': 'Maps',
  'tokens': 'Tokens',
  'audio': 'Audio',
  'models': 'Models',
  'downloads': 'Downloads',
  'files': 'File manager',
  'duplicates': 'Duplicates',
  'backups': 'Backups',
  'logs': 'Logs',
  'campaigns': 'Campaigns',
  'addons': 'Add-ons',
  'codex': 'Grimoire Codex DB',
  'maintenance': 'Maintenance',
  'settings': 'Settings',
  'users': 'Users',
  'personal': 'Personal',
  'armies': 'Armies and leagues',
  'share-links': 'Share links',
};

String permissionLabel(String id) =>
    id == allPermissions ? 'All permissions' : permissionLabels[id] ?? id;

/// The level a key really has to [perm]: its own, raised to the All
/// permissions floor, and no higher than [perm] offers.
String effectiveLevel(Map<String, String> levels, ApiKeyPermissionOut perm) {
  final own = levels[perm.id] ?? 'none';
  final floor = levels[allPermissions] ?? 'none';
  final wanted = levelRank(own) >= levelRank(floor) ? own : floor;
  return perm.levels.reversed.firstWhere(
    (l) => levelRank(l) <= levelRank(wanted),
    orElse: () => 'none',
  );
}

/// What a key was given, as its row lists it: All permissions first, then
/// each area above that floor.
List<({String id, String level})> grantedPermissions(
  Map<String, String> granted,
  List<ApiKeyPermissionOut> permissions,
) {
  final floor = granted[allPermissions] ?? 'none';
  return [
    if (floor != 'none') (id: allPermissions, level: floor),
    for (final p in permissions)
      if (levelRank(granted[p.id]) > levelRank(floor)) (id: p.id, level: granted[p.id]!),
  ];
}

/// [levels] without the areas left at No access, as the server stores them.
Map<String, String> storedLevels(Map<String, String> levels) => {
  for (final e in levels.entries)
    if (e.value != 'none') e.key: e.value,
};

/// When a key made [now] expires after [days], in the server's form; null for
/// a key that never does.
String? expiryAfter(int? days, DateTime now) =>
    days == null ? null : now.toUtc().add(Duration(days: days)).toIso8601String();

/// The lengths a new key may be given, in days; null for never.
const keyLifetimes = <int?>[30, 90, 365, null];

/// A key's lifetime in words.
String lifetimeLabel(int? days) => switch (days) {
  null => 'Never expires',
  365 => '1 year',
  _ => '$days days',
};

// ------------------------------------------------------- sidebar stats

/// How many stats the web's sidebar shows at most.
const maxSidebarStats = 10;

/// Every stat the web's sidebar can show, by group, with its name.
const sidebarStatGroups = <({String name, Map<String, String> stats})>[
  (
    name: 'Systems',
    stats: {
      'game_systems': 'Systems',
      'ttrpg_systems': 'TTRPG Systems',
      'wargame_systems': 'Wargame Systems',
    },
  ),
  (
    name: 'Books',
    stats: {
      'books': 'Books',
      'ttrpg_books': 'TTRPG Books',
      'wargame_books': 'Wargame Books',
      'indexed_books': 'Indexed Books',
    },
  ),
  (
    name: 'Pages',
    stats: {'total_pages': 'Pages', 'ttrpg_pages': 'TTRPG Pages', 'wargame_pages': 'Wargame Pages'},
  ),
  (
    name: 'Collections',
    stats: {'maps': 'Maps', 'tokens': 'Tokens', 'models': 'Models', 'audio': 'Audio'},
  ),
  (
    name: 'Variants',
    stats: {
      'book_variants': 'Book Variants',
      'map_variants': 'Map Variants',
      'token_variants': 'Token Variants',
      'model_variants': 'Model Variants',
      'audio_variants': 'Audio Variants',
    },
  ),
  (
    name: 'Sizes',
    stats: {
      'total_size_mb': 'Books Size',
      'ttrpg_size_mb': 'TTRPG Books Size',
      'wargame_size_mb': 'Wargame Books Size',
      'maps_size_mb': 'Maps Size',
      'tokens_size_mb': 'Tokens Size',
      'models_size_mb': 'Models Size',
      'audio_size_mb': 'Audio Size',
      'library_size_mb': 'Library Size',
    },
  ),
];

/// A stat's name, or its id when it's one this client doesn't know.
String statLabel(String id) {
  for (final g in sidebarStatGroups) {
    final name = g.stats[id];
    if (name != null) return name;
  }
  return id;
}

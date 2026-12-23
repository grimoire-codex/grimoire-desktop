// GENERATED FILE - do not edit by hand.
//
// Grimoire's OpenAPI schemas as Dart classes, produced by
// tool/generate_models.py from the schemas listed in tool/models.txt.
// Regenerate after the Grimoire API changes; `--check` fails while stale.

import '../json.dart';

/// Grant a user access to one restricted system or book (issue #258).
class AccessGrantCreate {
  const AccessGrantCreate({this.level = 'gm', this.scopeId = '', this.scopeType = ''});

  factory AccessGrantCreate.fromJson(Map<String, Object?> json) => AccessGrantCreate(
    level: readString(json['level']) ?? 'gm',
    scopeId: readString(json['scope_id']) ?? '',
    scopeType: readString(json['scope_type']) ?? '',
  );

  final String level;
  final String scopeId;
  final String scopeType;

  Map<String, Object?> toJson() => {'level': level, 'scope_id': scopeId, 'scope_type': scopeType};
}

class AccessGrantOut {
  const AccessGrantOut({
    this.id = '',
    this.level = '',
    this.scopeId = '',
    this.scopeName = '',
    this.scopeType = '',
    this.userId = '',
  });

  factory AccessGrantOut.fromJson(Map<String, Object?> json) => AccessGrantOut(
    id: readString(json['id']) ?? '',
    level: readString(json['level']) ?? '',
    scopeId: readString(json['scope_id']) ?? '',
    scopeName: readString(json['scope_name']) ?? '',
    scopeType: readString(json['scope_type']) ?? '',
    userId: readString(json['user_id']) ?? '',
  );

  final String id;
  final String level;
  final String scopeId;
  final String scopeName;
  final String scopeType;
  final String userId;

  Map<String, Object?> toJson() => {
    'id': id,
    'level': level,
    'scope_id': scopeId,
    'scope_name': scopeName,
    'scope_type': scopeType,
    'user_id': userId,
  };
}

/// Install/update request.
///
/// ``approve_script`` is the operator's explicit consent to run third-party
/// code, collected per add-on at install time. It is meaningless for YAML-only
/// add-ons and ignored for them.
class AddonInstall {
  const AddonInstall({this.approveScript = false, this.indexUrl});

  factory AddonInstall.fromJson(Map<String, Object?> json) => AddonInstall(
    approveScript: readBool(json['approve_script']) ?? false,
    indexUrl: readString(json['index_url']),
  );

  final bool approveScript;
  final String? indexUrl;

  Map<String, Object?> toJson() => {'approve_script': approveScript, 'index_url': indexUrl};
}

class AddonListResponse {
  const AddonListResponse({
    this.allowScripts = false,
    this.available = const [],
    this.defaultIndexUrl = '',
    this.indexGenerated,
    this.indexUrl,
    this.indexUrls,
    this.installed = const [],
    this.sourceContents,
    this.sourceCredentials,
    this.trustedIndexUrls,
  });

  factory AddonListResponse.fromJson(Map<String, Object?> json) => AddonListResponse(
    allowScripts: readBool(json['allow_scripts']) ?? false,
    available:
        readList(json['available'], (e) => readObject(e, AvailableAddon.fromJson)) ?? const [],
    defaultIndexUrl: readString(json['default_index_url']) ?? '',
    indexGenerated: readString(json['index_generated']),
    indexUrl: readString(json['index_url']),
    indexUrls: readList(json['index_urls'], (e) => readString(e)),
    installed:
        readList(json['installed'], (e) => readObject(e, InstalledAddon.fromJson)) ?? const [],
    sourceContents: readMap(json['source_contents'], (e) => readList(e, (e) => readString(e))),
    sourceCredentials: readMap(
      json['source_credentials'],
      (e) => readObject(e, SourceCredentialInfo.fromJson),
    ),
    trustedIndexUrls: readList(json['trusted_index_urls'], (e) => readString(e)),
  );

  final bool allowScripts;
  final List<AvailableAddon> available;
  final String defaultIndexUrl;
  final String? indexGenerated;
  final String? indexUrl;
  final List<String>? indexUrls;
  final List<InstalledAddon> installed;
  final Map<String, List<String>>? sourceContents;
  final Map<String, SourceCredentialInfo>? sourceCredentials;
  final List<String>? trustedIndexUrls;

  Map<String, Object?> toJson() => {
    'allow_scripts': allowScripts,
    'available': available.map((e) => e.toJson()).toList(),
    'default_index_url': defaultIndexUrl,
    'index_generated': indexGenerated,
    'index_url': indexUrl,
    'index_urls': indexUrls?.map((e) => e).toList(),
    'installed': installed.map((e) => e.toJson()).toList(),
    'source_contents': sourceContents,
    'source_credentials': sourceCredentials,
    'trusted_index_urls': trustedIndexUrls?.map((e) => e).toList(),
  };
}

class AddonSettingsUpdate {
  const AddonSettingsUpdate({this.allowScripts, this.indexUrl, this.indexUrls});

  factory AddonSettingsUpdate.fromJson(Map<String, Object?> json) => AddonSettingsUpdate(
    allowScripts: readBool(json['allow_scripts']),
    indexUrl: readString(json['index_url']),
    indexUrls: readList(json['index_urls'], (e) => readString(e)),
  );

  final bool? allowScripts;
  final String? indexUrl;
  final List<String>? indexUrls;

  Map<String, Object?> toJson() => {
    'allow_scripts': allowScripts,
    'index_url': indexUrl,
    'index_urls': indexUrls?.map((e) => e).toList(),
  };
}

class AddonUpdate {
  const AddonUpdate({this.enabled, this.scriptApproved});

  factory AddonUpdate.fromJson(Map<String, Object?> json) => AddonUpdate(
    enabled: readBool(json['enabled']),
    scriptApproved: readBool(json['script_approved']),
  );

  final bool? enabled;
  final bool? scriptApproved;

  Map<String, Object?> toJson() => {'enabled': enabled, 'script_approved': scriptApproved};
}

class AddonUpdateFailure {
  const AddonUpdateFailure({this.error = '', this.id = ''});

  factory AddonUpdateFailure.fromJson(Map<String, Object?> json) =>
      AddonUpdateFailure(error: readString(json['error']) ?? '', id: readString(json['id']) ?? '');

  final String error;
  final String id;

  Map<String, Object?> toJson() => {'error': error, 'id': id};
}

/// One add-on that updated cleanly. `from`/`to` are the two versions.
class AddonUpdated {
  const AddonUpdated({this.from = '', this.id = '', this.to = ''});

  factory AddonUpdated.fromJson(Map<String, Object?> json) => AddonUpdated(
    from: readString(json['from']) ?? '',
    id: readString(json['id']) ?? '',
    to: readString(json['to']) ?? '',
  );

  final String from;
  final String id;
  final String to;

  Map<String, Object?> toJson() => {'from': from, 'id': id, 'to': to};
}

/// The minimal read-only campaign view for the admin user page.
class AdminCampaignOut {
  const AdminCampaignOut({
    this.description,
    this.id = '',
    this.isGmCampaign,
    this.name = '',
    this.systemId,
    this.systemName,
  });

  factory AdminCampaignOut.fromJson(Map<String, Object?> json) => AdminCampaignOut(
    description: readString(json['description']),
    id: readString(json['id']) ?? '',
    isGmCampaign: readBool(json['is_gm_campaign']),
    name: readString(json['name']) ?? '',
    systemId: readString(json['system_id']),
    systemName: readString(json['system_name']),
  );

  final String? description;
  final String id;
  final bool? isGmCampaign;
  final String name;
  final String? systemId;
  final String? systemName;

  Map<String, Object?> toJson() => {
    'description': description,
    'id': id,
    'is_gm_campaign': isGmCampaign,
    'name': name,
    'system_id': systemId,
    'system_name': systemName,
  };
}

class ApiKeyCreate {
  const ApiKeyCreate({this.expiresAt, this.name = '', this.permissions});

  factory ApiKeyCreate.fromJson(Map<String, Object?> json) => ApiKeyCreate(
    expiresAt: readString(json['expires_at']),
    name: readString(json['name']) ?? '',
    permissions: readMap(json['permissions'], (e) => readString(e)),
  );

  final String? expiresAt;
  final String name;
  final Map<String, String>? permissions;

  Map<String, Object?> toJson() => {
    'expires_at': expiresAt,
    'name': name,
    'permissions': permissions,
  };
}

/// A key as listed: everything but the secret, which is never stored.
class ApiKeyOut {
  const ApiKeyOut({
    this.clientName,
    this.createdAt,
    this.expired = false,
    this.expiresAt,
    this.id = '',
    this.kind = 'key',
    this.lastUsedAt,
    this.name = '',
    this.permissions = const {},
    this.prefix = '',
    this.redirectHost,
    this.userId = '',
    this.username,
  });

  factory ApiKeyOut.fromJson(Map<String, Object?> json) => ApiKeyOut(
    clientName: readString(json['client_name']),
    createdAt: readString(json['created_at']),
    expired: readBool(json['expired']) ?? false,
    expiresAt: readString(json['expires_at']),
    id: readString(json['id']) ?? '',
    kind: readString(json['kind']) ?? 'key',
    lastUsedAt: readString(json['last_used_at']),
    name: readString(json['name']) ?? '',
    permissions: readMap(json['permissions'], (e) => readString(e)) ?? const {},
    prefix: readString(json['prefix']) ?? '',
    redirectHost: readString(json['redirect_host']),
    userId: readString(json['user_id']) ?? '',
    username: readString(json['username']),
  );

  final String? clientName;
  final String? createdAt;
  final bool expired;
  final String? expiresAt;
  final String id;
  final String kind;
  final String? lastUsedAt;
  final String name;
  final Map<String, String> permissions;
  final String prefix;
  final String? redirectHost;
  final String userId;
  final String? username;

  Map<String, Object?> toJson() => {
    'client_name': clientName,
    'created_at': createdAt,
    'expired': expired,
    'expires_at': expiresAt,
    'id': id,
    'kind': kind,
    'last_used_at': lastUsedAt,
    'name': name,
    'permissions': permissions,
    'prefix': prefix,
    'redirect_host': redirectHost,
    'user_id': userId,
    'username': username,
  };
}

class ApiKeyPermissionOut {
  const ApiKeyPermissionOut({
    this.description = '',
    this.group = '',
    this.id = '',
    this.levels = const [],
    this.mcpLevels = const [],
    this.tags = const [],
  });

  factory ApiKeyPermissionOut.fromJson(Map<String, Object?> json) => ApiKeyPermissionOut(
    description: readString(json['description']) ?? '',
    group: readString(json['group']) ?? '',
    id: readString(json['id']) ?? '',
    levels: readList(json['levels'], (e) => readString(e)) ?? const [],
    mcpLevels: readList(json['mcp_levels'], (e) => readString(e)) ?? const [],
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String description;
  final String group;
  final String id;
  final List<String> levels;
  final List<String> mcpLevels;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'description': description,
    'group': group,
    'id': id,
    'levels': levels.map((e) => e).toList(),
    'mcp_levels': mcpLevels.map((e) => e).toList(),
    'tags': tags.map((e) => e).toList(),
  };
}

/// Every field optional; send ``expires_at: null`` to make a key never expire.
class ApiKeyUpdate {
  const ApiKeyUpdate({this.expiresAt, this.name, this.permissions});

  factory ApiKeyUpdate.fromJson(Map<String, Object?> json) => ApiKeyUpdate(
    expiresAt: readString(json['expires_at']),
    name: readString(json['name']),
    permissions: readMap(json['permissions'], (e) => readString(e)),
  );

  final String? expiresAt;
  final String? name;
  final Map<String, String>? permissions;

  Map<String, Object?> toJson() => {
    'expires_at': expiresAt,
    'name': name,
    'permissions': permissions,
  };
}

/// Create/regenerate response: the only time the full key is returned.
class ApiKeyWithSecret {
  const ApiKeyWithSecret({this.apiKey = const ApiKeyOut(), this.key = ''});

  factory ApiKeyWithSecret.fromJson(Map<String, Object?> json) => ApiKeyWithSecret(
    apiKey: readObject(json['api_key'], ApiKeyOut.fromJson) ?? const ApiKeyOut(),
    key: readString(json['key']) ?? '',
  );

  final ApiKeyOut apiKey;
  final String key;

  Map<String, Object?> toJson() => {'api_key': apiKey.toJson(), 'key': key};
}

/// The one-time code an app was sent back with, and the PKCE verifier
/// behind the challenge it gave `/login`.
class AppTokenRequest {
  const AppTokenRequest({this.code = '', this.codeVerifier = ''});

  factory AppTokenRequest.fromJson(Map<String, Object?> json) => AppTokenRequest(
    code: readString(json['code']) ?? '',
    codeVerifier: readString(json['code_verifier']) ?? '',
  );

  final String code;
  final String codeVerifier;

  Map<String, Object?> toJson() => {'code': code, 'code_verifier': codeVerifier};
}

class ApplyRequest {
  const ApplyRequest({this.ids = const [], this.path = ''});

  factory ApplyRequest.fromJson(Map<String, Object?> json) => ApplyRequest(
    ids: readList(json['ids'], (e) => readString(e)) ?? const [],
    path: readString(json['path']) ?? '',
  );

  final List<String> ids;
  final String path;

  Map<String, Object?> toJson() => {'ids': ids.map((e) => e).toList(), 'path': path};
}

class ApplyTitlesResponse {
  const ApplyTitlesResponse({this.skipped = const [], this.updated = const []});

  factory ApplyTitlesResponse.fromJson(Map<String, Object?> json) => ApplyTitlesResponse(
    skipped: readList(json['skipped'], (e) => readObject(e, SkippedItem.fromJson)) ?? const [],
    updated: readList(json['updated'], (e) => readString(e)) ?? const [],
  );

  final List<SkippedItem> skipped;
  final List<String> updated;

  Map<String, Object?> toJson() => {
    'skipped': skipped.map((e) => e.toJson()).toList(),
    'updated': updated.map((e) => e).toList(),
  };
}

class AudioChapterOut {
  const AudioChapterOut({this.start = 0, this.title = ''});

  factory AudioChapterOut.fromJson(Map<String, Object?> json) => AudioChapterOut(
    start: readDouble(json['start']) ?? 0,
    title: readString(json['title']) ?? '',
  );

  final double start;
  final String title;

  Map<String, Object?> toJson() => {'start': start, 'title': title};
}

/// `GET /audio/{id}/chapters` - empty for a track without chapter markers.
class AudioChaptersResponse {
  const AudioChaptersResponse({this.chapters = const []});

  factory AudioChaptersResponse.fromJson(Map<String, Object?> json) => AudioChaptersResponse(
    chapters:
        readList(json['chapters'], (e) => readObject(e, AudioChapterOut.fromJson)) ?? const [],
  );

  final List<AudioChapterOut> chapters;

  Map<String, Object?> toJson() => {'chapters': chapters.map((e) => e.toJson()).toList()};
}

class AudioCoverResponse {
  const AudioCoverResponse({this.coverImage = ''});

  factory AudioCoverResponse.fromJson(Map<String, Object?> json) =>
      AudioCoverResponse(coverImage: readString(json['cover_image']) ?? '');

  final String coverImage;

  Map<String, Object?> toJson() => {'cover_image': coverImage};
}

/// `GET /audio/{id}` — the serialized track plus its folder context.
class AudioDetailResponse {
  const AudioDetailResponse({
    this.addedAt,
    this.album = '',
    this.artist = '',
    this.description,
    this.discNumber,
    this.duration = 0,
    this.fileSize,
    this.filename = '',
    this.folderPath = '',
    this.folderTags = const [],
    this.hasArtwork = false,
    this.hasCover = false,
    this.id = '',
    this.isArchive = false,
    this.isMissing = false,
    this.relativePath = '',
    this.sourceSystemId,
    this.tags = const [],
    this.title = '',
    this.trackNumber,
    this.variantCount = 0,
    this.variantKind = '',
    this.variantKinds,
    this.variantLabel = '',
    this.variantMainFilename = '',
    this.variantMainId,
    this.variantMainKind = '',
    this.variantMainLabel = '',
    this.variantParentId,
    this.variants = const [],
  });

  factory AudioDetailResponse.fromJson(Map<String, Object?> json) => AudioDetailResponse(
    addedAt: readString(json['added_at']),
    album: readString(json['album']) ?? '',
    artist: readString(json['artist']) ?? '',
    description: readString(json['description']),
    discNumber: readInt(json['disc_number']),
    duration: readDouble(json['duration']) ?? 0,
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    folderPath: readString(json['folder_path']) ?? '',
    folderTags: readList(json['folder_tags'], (e) => readString(e)) ?? const [],
    hasArtwork: readBool(json['has_artwork']) ?? false,
    hasCover: readBool(json['has_cover']) ?? false,
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    relativePath: readString(json['relative_path']) ?? '',
    sourceSystemId: readString(json['source_system_id']),
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
    trackNumber: readInt(json['track_number']),
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKind: readString(json['variant_kind']) ?? '',
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
    variantLabel: readString(json['variant_label']) ?? '',
    variantMainFilename: readString(json['variant_main_filename']) ?? '',
    variantMainId: readString(json['variant_main_id']),
    variantMainKind: readString(json['variant_main_kind']) ?? '',
    variantMainLabel: readString(json['variant_main_label']) ?? '',
    variantParentId: readString(json['variant_parent_id']),
    variants: readList(json['variants'], (e) => readObject(e, VariantEntry.fromJson)) ?? const [],
  );

  final String? addedAt;
  final String album;
  final String artist;
  final String? description;
  final int? discNumber;
  final double duration;
  final int? fileSize;
  final String filename;
  final String folderPath;
  final List<String> folderTags;
  final bool hasArtwork;
  final bool hasCover;
  final String id;
  final bool isArchive;
  final bool isMissing;
  final String relativePath;
  final String? sourceSystemId;
  final List<String> tags;
  final String title;
  final int? trackNumber;
  final int variantCount;
  final String variantKind;
  final List<String>? variantKinds;
  final String variantLabel;
  final String variantMainFilename;
  final String? variantMainId;
  final String variantMainKind;
  final String variantMainLabel;
  final String? variantParentId;
  final List<VariantEntry> variants;

  Map<String, Object?> toJson() => {
    'added_at': addedAt,
    'album': album,
    'artist': artist,
    'description': description,
    'disc_number': discNumber,
    'duration': duration,
    'file_size': fileSize,
    'filename': filename,
    'folder_path': folderPath,
    'folder_tags': folderTags.map((e) => e).toList(),
    'has_artwork': hasArtwork,
    'has_cover': hasCover,
    'id': id,
    'is_archive': isArchive,
    'is_missing': isMissing,
    'relative_path': relativePath,
    'source_system_id': sourceSystemId,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'track_number': trackNumber,
    'variant_count': variantCount,
    'variant_kind': variantKind,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
    'variant_label': variantLabel,
    'variant_main_filename': variantMainFilename,
    'variant_main_id': variantMainId,
    'variant_main_kind': variantMainKind,
    'variant_main_label': variantMainLabel,
    'variant_parent_id': variantParentId,
    'variants': variants.map((e) => e.toJson()).toList(),
  };
}

class AudioFoldersResponse {
  const AudioFoldersResponse({this.folders = const []});

  factory AudioFoldersResponse.fromJson(Map<String, Object?> json) => AudioFoldersResponse(
    folders: readList(json['folders'], (e) => readObject(e, FolderTagsOut.fromJson)) ?? const [],
  );

  final List<FolderTagsOut> folders;

  Map<String, Object?> toJson() => {'folders': folders.map((e) => e.toJson()).toList()};
}

class AudioListResponse {
  const AudioListResponse({this.audio = const [], this.total = 0});

  factory AudioListResponse.fromJson(Map<String, Object?> json) => AudioListResponse(
    audio: readList(json['audio'], (e) => readObject(e, AudioOut.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<AudioOut> audio;
  final int total;

  Map<String, Object?> toJson() => {'audio': audio.map((e) => e.toJson()).toList(), 'total': total};
}

/// One audio track, as built by `core._serialize`.
///
/// Columns declared `default=...` rather than `nullable=False` can still hold
/// NULL (the default only applies at insert, and rows predating a column
/// migration keep NULL), so those are Optional. `duration`/`title`/`artist`/
/// `album`/`has_artwork`/`is_missing` are coalesced by the serializer
/// (`a.duration or 0.0`, `bool(...)`) and so stay required.
class AudioOut {
  const AudioOut({
    this.addedAt,
    this.album = '',
    this.artist = '',
    this.description,
    this.discNumber,
    this.duration = 0,
    this.fileSize,
    this.filename = '',
    this.hasArtwork = false,
    this.hasCover = false,
    this.id = '',
    this.isArchive = false,
    this.isMissing = false,
    this.relativePath = '',
    this.tags = const [],
    this.title = '',
    this.trackNumber,
    this.variantCount = 0,
    this.variantKinds,
  });

  factory AudioOut.fromJson(Map<String, Object?> json) => AudioOut(
    addedAt: readString(json['added_at']),
    album: readString(json['album']) ?? '',
    artist: readString(json['artist']) ?? '',
    description: readString(json['description']),
    discNumber: readInt(json['disc_number']),
    duration: readDouble(json['duration']) ?? 0,
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasArtwork: readBool(json['has_artwork']) ?? false,
    hasCover: readBool(json['has_cover']) ?? false,
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
    trackNumber: readInt(json['track_number']),
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
  );

  final String? addedAt;
  final String album;
  final String artist;
  final String? description;
  final int? discNumber;
  final double duration;
  final int? fileSize;
  final String filename;
  final bool hasArtwork;
  final bool hasCover;
  final String id;
  final bool isArchive;
  final bool isMissing;
  final String relativePath;
  final List<String> tags;
  final String title;
  final int? trackNumber;
  final int variantCount;
  final List<String>? variantKinds;

  Map<String, Object?> toJson() => {
    'added_at': addedAt,
    'album': album,
    'artist': artist,
    'description': description,
    'disc_number': discNumber,
    'duration': duration,
    'file_size': fileSize,
    'filename': filename,
    'has_artwork': hasArtwork,
    'has_cover': hasCover,
    'id': id,
    'is_archive': isArchive,
    'is_missing': isMissing,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'track_number': trackNumber,
    'variant_count': variantCount,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
  };
}

class AudioSetCreate {
  const AudioSetCreate({this.entries = const [], this.kind = '', this.layout, this.name = ''});

  factory AudioSetCreate.fromJson(Map<String, Object?> json) => AudioSetCreate(
    entries: readList(json['entries'], (e) => readObject(e, SetEntryIn.fromJson)) ?? const [],
    kind: readString(json['kind']) ?? '',
    layout: readObject(json['layout'], LayoutIn.fromJson),
    name: readString(json['name']) ?? '',
  );

  final List<SetEntryIn> entries;
  final String kind;
  final LayoutIn? layout;
  final String name;

  Map<String, Object?> toJson() => {
    'entries': entries.map((e) => e.toJson()).toList(),
    'kind': kind,
    'layout': layout?.toJson(),
    'name': name,
  };
}

/// One saved set, as built by `core._serialize`.
///
/// ``entries`` lists only what the user can still play; ``missing`` counts the
/// saved entries dropped because the track is gone from the library or is no
/// longer shared with them. ``layout`` is null for a playlist.
class AudioSetOut {
  const AudioSetOut({
    this.entries = const [],
    this.id = '',
    this.kind = '',
    this.layout,
    this.missing = 0,
    this.name = '',
    this.updatedAt,
  });

  factory AudioSetOut.fromJson(Map<String, Object?> json) => AudioSetOut(
    entries: readList(json['entries'], (e) => readObject(e, SetEntryOut.fromJson)) ?? const [],
    id: readString(json['id']) ?? '',
    kind: readString(json['kind']) ?? '',
    layout: readMap(json['layout'], (e) => e),
    missing: readInt(json['missing']) ?? 0,
    name: readString(json['name']) ?? '',
    updatedAt: readString(json['updated_at']),
  );

  final List<SetEntryOut> entries;
  final String id;
  final String kind;
  final Map<String, Object?>? layout;
  final int missing;
  final String name;
  final String? updatedAt;

  Map<String, Object?> toJson() => {
    'entries': entries.map((e) => e.toJson()).toList(),
    'id': id,
    'kind': kind,
    'layout': layout,
    'missing': missing,
    'name': name,
    'updated_at': updatedAt,
  };
}

/// A set as listed: everything but the entries, plus a count of them.
///
/// The list view only needs a name and a size, and a user with many large sets
/// should not pay for every track's metadata to render it.
class AudioSetSummary {
  const AudioSetSummary({
    this.count = 0,
    this.id = '',
    this.kind = '',
    this.layout,
    this.name = '',
    this.updatedAt,
  });

  factory AudioSetSummary.fromJson(Map<String, Object?> json) => AudioSetSummary(
    count: readInt(json['count']) ?? 0,
    id: readString(json['id']) ?? '',
    kind: readString(json['kind']) ?? '',
    layout: readMap(json['layout'], (e) => e),
    name: readString(json['name']) ?? '',
    updatedAt: readString(json['updated_at']),
  );

  final int count;
  final String id;
  final String kind;
  final Map<String, Object?>? layout;
  final String name;
  final String? updatedAt;

  Map<String, Object?> toJson() => {
    'count': count,
    'id': id,
    'kind': kind,
    'layout': layout,
    'name': name,
    'updated_at': updatedAt,
  };
}

/// Rename and/or re-save. ``kind`` is fixed once created.
class AudioSetUpdate {
  const AudioSetUpdate({this.entries, this.layout, this.name});

  factory AudioSetUpdate.fromJson(Map<String, Object?> json) => AudioSetUpdate(
    entries: readList(json['entries'], (e) => readObject(e, SetEntryIn.fromJson)),
    layout: readObject(json['layout'], LayoutIn.fromJson),
    name: readString(json['name']),
  );

  final List<SetEntryIn>? entries;
  final LayoutIn? layout;
  final String? name;

  Map<String, Object?> toJson() => {
    'entries': entries?.map((e) => e.toJson()).toList(),
    'layout': layout?.toJson(),
    'name': name,
  };
}

class AudioSetsResponse {
  const AudioSetsResponse({this.sets = const []});

  factory AudioSetsResponse.fromJson(Map<String, Object?> json) => AudioSetsResponse(
    sets: readList(json['sets'], (e) => readObject(e, AudioSetSummary.fromJson)) ?? const [],
  );

  final List<AudioSetSummary> sets;

  Map<String, Object?> toJson() => {'sets': sets.map((e) => e.toJson()).toList()};
}

class AudioUpdate {
  const AudioUpdate({this.description, this.tags});

  factory AudioUpdate.fromJson(Map<String, Object?> json) => AudioUpdate(
    description: readString(json['description']),
    tags: readList(json['tags'], (e) => readString(e)),
  );

  final String? description;
  final List<String>? tags;

  Map<String, Object?> toJson() => {
    'description': description,
    'tags': tags?.map((e) => e).toList(),
  };
}

class AuthConfigResponse {
  const AuthConfigResponse({
    this.customLoginMessage = '',
    this.customLoginMessageEnabled = false,
    this.guestAccessEnabled = false,
    this.oidcAppSignIn = false,
    this.oidcAutoLaunch = false,
    this.oidcButtonBgColor = '',
    this.oidcButtonBorderColor = '',
    this.oidcButtonIconUrl = '',
    this.oidcButtonRadius,
    this.oidcButtonText = '',
    this.oidcButtonTextColor = '',
    this.oidcEnabled = false,
    this.passwordAuthEnabled = false,
  });

  factory AuthConfigResponse.fromJson(Map<String, Object?> json) => AuthConfigResponse(
    customLoginMessage: readString(json['custom_login_message']) ?? '',
    customLoginMessageEnabled: readBool(json['custom_login_message_enabled']) ?? false,
    guestAccessEnabled: readBool(json['guest_access_enabled']) ?? false,
    oidcAppSignIn: readBool(json['oidc_app_sign_in']) ?? false,
    oidcAutoLaunch: readBool(json['oidc_auto_launch']) ?? false,
    oidcButtonBgColor: readString(json['oidc_button_bg_color']) ?? '',
    oidcButtonBorderColor: readString(json['oidc_button_border_color']) ?? '',
    oidcButtonIconUrl: readString(json['oidc_button_icon_url']) ?? '',
    oidcButtonRadius: readInt(json['oidc_button_radius']),
    oidcButtonText: readString(json['oidc_button_text']) ?? '',
    oidcButtonTextColor: readString(json['oidc_button_text_color']) ?? '',
    oidcEnabled: readBool(json['oidc_enabled']) ?? false,
    passwordAuthEnabled: readBool(json['password_auth_enabled']) ?? false,
  );

  final String customLoginMessage;
  final bool customLoginMessageEnabled;
  final bool guestAccessEnabled;
  final bool oidcAppSignIn;
  final bool oidcAutoLaunch;
  final String oidcButtonBgColor;
  final String oidcButtonBorderColor;
  final String oidcButtonIconUrl;
  final int? oidcButtonRadius;
  final String oidcButtonText;
  final String oidcButtonTextColor;
  final bool oidcEnabled;
  final bool passwordAuthEnabled;

  Map<String, Object?> toJson() => {
    'custom_login_message': customLoginMessage,
    'custom_login_message_enabled': customLoginMessageEnabled,
    'guest_access_enabled': guestAccessEnabled,
    'oidc_app_sign_in': oidcAppSignIn,
    'oidc_auto_launch': oidcAutoLaunch,
    'oidc_button_bg_color': oidcButtonBgColor,
    'oidc_button_border_color': oidcButtonBorderColor,
    'oidc_button_icon_url': oidcButtonIconUrl,
    'oidc_button_radius': oidcButtonRadius,
    'oidc_button_text': oidcButtonText,
    'oidc_button_text_color': oidcButtonTextColor,
    'oidc_enabled': oidcEnabled,
    'password_auth_enabled': passwordAuthEnabled,
  };
}

class AuthMeResponse {
  const AuthMeResponse({
    this.allowExplicit = false,
    this.apiKeysAllowed = false,
    this.campaignAccess = false,
    this.displayName,
    this.email,
    this.explicitLocked = false,
    this.guestScope,
    this.id = '',
    this.oidcLinked = false,
    this.role,
    this.shareLinksAllowed = false,
    this.sidebarStats,
    this.username = '',
  });

  factory AuthMeResponse.fromJson(Map<String, Object?> json) => AuthMeResponse(
    allowExplicit: readBool(json['allow_explicit']) ?? false,
    apiKeysAllowed: readBool(json['api_keys_allowed']) ?? false,
    campaignAccess: readBool(json['campaign_access']) ?? false,
    displayName: readString(json['display_name']),
    email: readString(json['email']),
    explicitLocked: readBool(json['explicit_locked']) ?? false,
    guestScope: readString(json['guest_scope']),
    id: readString(json['id']) ?? '',
    oidcLinked: readBool(json['oidc_linked']) ?? false,
    role: readString(json['role']),
    shareLinksAllowed: readBool(json['share_links_allowed']) ?? false,
    sidebarStats: readList(json['sidebar_stats'], (e) => readString(e)),
    username: readString(json['username']) ?? '',
  );

  final bool allowExplicit;
  final bool apiKeysAllowed;
  final bool campaignAccess;
  final String? displayName;
  final String? email;
  final bool explicitLocked;
  final String? guestScope;
  final String id;
  final bool oidcLinked;
  final String? role;
  final bool shareLinksAllowed;
  final List<String>? sidebarStats;
  final String username;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'api_keys_allowed': apiKeysAllowed,
    'campaign_access': campaignAccess,
    'display_name': displayName,
    'email': email,
    'explicit_locked': explicitLocked,
    'guest_scope': guestScope,
    'id': id,
    'oidc_linked': oidcLinked,
    'role': role,
    'share_links_allowed': shareLinksAllowed,
    'sidebar_stats': sidebarStats?.map((e) => e).toList(),
    'username': username,
  };
}

class AuthStatusResponse {
  const AuthStatusResponse({
    this.initialized = false,
    this.passwordMinLength = 0,
    this.shareLinkPasswordMinLength = 0,
  });

  factory AuthStatusResponse.fromJson(Map<String, Object?> json) => AuthStatusResponse(
    initialized: readBool(json['initialized']) ?? false,
    passwordMinLength: readInt(json['password_min_length']) ?? 0,
    shareLinkPasswordMinLength: readInt(json['share_link_password_min_length']) ?? 0,
  );

  final bool initialized;
  final int passwordMinLength;
  final int shareLinkPasswordMinLength;

  Map<String, Object?> toJson() => {
    'initialized': initialized,
    'password_min_length': passwordMinLength,
    'share_link_password_min_length': shareLinkPasswordMinLength,
  };
}

/// One member's answer for one date. Both keys are null/False when they have
/// not responded (the handler substitutes ``{"status": None, ...}``).
class AvailabilityCell {
  const AvailabilityCell({this.isCancelled, this.status});

  factory AvailabilityCell.fromJson(Map<String, Object?> json) => AvailabilityCell(
    isCancelled: readBool(json['is_cancelled']),
    status: readString(json['status']),
  );

  final bool? isCancelled;
  final String? status;

  Map<String, Object?> toJson() => {'is_cancelled': isCancelled, 'status': status};
}

class AvailabilityOut {
  const AvailabilityOut({
    this.cancelledDates = const [],
    this.nextSessions = const [],
    this.rows = const [],
  });

  factory AvailabilityOut.fromJson(Map<String, Object?> json) => AvailabilityOut(
    cancelledDates: readList(json['cancelled_dates'], (e) => readString(e)) ?? const [],
    nextSessions: readList(json['next_sessions'], (e) => readString(e)) ?? const [],
    rows: readList(json['rows'], (e) => readObject(e, AvailabilityRow.fromJson)) ?? const [],
  );

  final List<String> cancelledDates;
  final List<String> nextSessions;
  final List<AvailabilityRow> rows;

  Map<String, Object?> toJson() => {
    'cancelled_dates': cancelledDates.map((e) => e).toList(),
    'next_sessions': nextSessions.map((e) => e).toList(),
    'rows': rows.map((e) => e.toJson()).toList(),
  };
}

class AvailabilityRow {
  const AvailabilityRow({
    this.dates = const {},
    this.displayName,
    this.isGm = false,
    this.isOwner = false,
    this.userId = '',
    this.username = '',
  });

  factory AvailabilityRow.fromJson(Map<String, Object?> json) => AvailabilityRow(
    dates: readMap(json['dates'], (e) => readObject(e, AvailabilityCell.fromJson)) ?? const {},
    displayName: readString(json['display_name']),
    isGm: readBool(json['is_gm']) ?? false,
    isOwner: readBool(json['is_owner']) ?? false,
    userId: readString(json['user_id']) ?? '',
    username: readString(json['username']) ?? '',
  );

  final Map<String, AvailabilityCell> dates;
  final String? displayName;
  final bool isGm;
  final bool isOwner;
  final String userId;
  final String username;

  Map<String, Object?> toJson() => {
    'dates': dates,
    'display_name': displayName,
    'is_gm': isGm,
    'is_owner': isOwner,
    'user_id': userId,
    'username': username,
  };
}

class AvailabilitySetOut {
  const AvailabilitySetOut({this.isCancelled, this.sessionDate = '', this.status});

  factory AvailabilitySetOut.fromJson(Map<String, Object?> json) => AvailabilitySetOut(
    isCancelled: readBool(json['is_cancelled']),
    sessionDate: readString(json['session_date']) ?? '',
    status: readString(json['status']),
  );

  final bool? isCancelled;
  final String sessionDate;
  final String? status;

  Map<String, Object?> toJson() => {
    'is_cancelled': isCancelled,
    'session_date': sessionDate,
    'status': status,
  };
}

class AvailabilityUpdate {
  const AvailabilityUpdate({this.isCancelled, this.status = '', this.userId});

  factory AvailabilityUpdate.fromJson(Map<String, Object?> json) => AvailabilityUpdate(
    isCancelled: readBool(json['is_cancelled']),
    status: readString(json['status']) ?? '',
    userId: readString(json['user_id']),
  );

  final bool? isCancelled;
  final String status;
  final String? userId;

  Map<String, Object?> toJson() => {
    'is_cancelled': isCancelled,
    'status': status,
    'user_id': userId,
  };
}

/// One row of the cached community index, as offered to the admin UI.
///
/// Mirrors `addons.manifest.IndexEntry`, whose optional fields all default to
/// `""`/`False`, so none can be null.
class AvailableAddon {
  const AvailableAddon({
    this.author = '',
    this.authorUrl = '',
    this.availableIn,
    this.changelog,
    this.description = '',
    this.homepage = '',
    this.id = '',
    this.indexUrl,
    this.installed = false,
    this.kind = '',
    this.name = '',
    this.requiresScript = false,
    this.scriptEnv,
    this.scriptSha256 = '',
    this.sourceUrl,
    this.target = '',
    this.updateAvailable = false,
    this.version = '',
  });

  factory AvailableAddon.fromJson(Map<String, Object?> json) => AvailableAddon(
    author: readString(json['author']) ?? '',
    authorUrl: readString(json['author_url']) ?? '',
    availableIn: readList(json['available_in'], (e) => readMap(e, (e) => e)),
    changelog: readList(json['changelog'], (e) => readObject(e, ChangelogEntry.fromJson)),
    description: readString(json['description']) ?? '',
    homepage: readString(json['homepage']) ?? '',
    id: readString(json['id']) ?? '',
    indexUrl: readString(json['index_url']),
    installed: readBool(json['installed']) ?? false,
    kind: readString(json['kind']) ?? '',
    name: readString(json['name']) ?? '',
    requiresScript: readBool(json['requires_script']) ?? false,
    scriptEnv: readList(json['script_env'], (e) => readString(e)),
    scriptSha256: readString(json['script_sha256']) ?? '',
    sourceUrl: readString(json['source_url']),
    target: readString(json['target']) ?? '',
    updateAvailable: readBool(json['update_available']) ?? false,
    version: readString(json['version']) ?? '',
  );

  final String author;
  final String authorUrl;
  final List<Map<String, Object?>>? availableIn;
  final List<ChangelogEntry>? changelog;
  final String description;
  final String homepage;
  final String id;
  final String? indexUrl;
  final bool installed;
  final String kind;
  final String name;
  final bool requiresScript;
  final List<String>? scriptEnv;
  final String scriptSha256;
  final String? sourceUrl;
  final String target;
  final bool updateAvailable;
  final String version;

  Map<String, Object?> toJson() => {
    'author': author,
    'author_url': authorUrl,
    'available_in': availableIn?.map((e) => e).toList(),
    'changelog': changelog?.map((e) => e.toJson()).toList(),
    'description': description,
    'homepage': homepage,
    'id': id,
    'index_url': indexUrl,
    'installed': installed,
    'kind': kind,
    'name': name,
    'requires_script': requiresScript,
    'script_env': scriptEnv?.map((e) => e).toList(),
    'script_sha256': scriptSha256,
    'source_url': sourceUrl,
    'target': target,
    'update_available': updateAvailable,
    'version': version,
  };
}

/// An importer the catalogue offers that the caller does not have.
class AvailableImporter {
  const AvailableImporter({
    this.author = '',
    this.authorUrl = '',
    this.description = '',
    this.homepage = '',
    this.id = '',
    this.indexUrl = '',
    this.installAs = '',
    this.name = '',
    this.requiresScript = false,
    this.sheet = '',
    this.sheetName = '',
    this.version = '',
  });

  factory AvailableImporter.fromJson(Map<String, Object?> json) => AvailableImporter(
    author: readString(json['author']) ?? '',
    authorUrl: readString(json['author_url']) ?? '',
    description: readString(json['description']) ?? '',
    homepage: readString(json['homepage']) ?? '',
    id: readString(json['id']) ?? '',
    indexUrl: readString(json['index_url']) ?? '',
    installAs: readString(json['install_as']) ?? '',
    name: readString(json['name']) ?? '',
    requiresScript: readBool(json['requires_script']) ?? false,
    sheet: readString(json['sheet']) ?? '',
    sheetName: readString(json['sheet_name']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final String author;
  final String authorUrl;
  final String description;
  final String homepage;
  final String id;
  final String indexUrl;
  final String installAs;
  final String name;
  final bool requiresScript;
  final String sheet;
  final String sheetName;
  final String version;

  Map<String, Object?> toJson() => {
    'author': author,
    'author_url': authorUrl,
    'description': description,
    'homepage': homepage,
    'id': id,
    'index_url': indexUrl,
    'install_as': installAs,
    'name': name,
    'requires_script': requiresScript,
    'sheet': sheet,
    'sheet_name': sheetName,
    'version': version,
  };
}

/// One backup archive on disk.
class BackupItem {
  const BackupItem({
    this.createdAt = '',
    this.filename = '',
    this.id = '',
    this.sizeBytes = 0,
    this.version = '',
  });

  factory BackupItem.fromJson(Map<String, Object?> json) => BackupItem(
    createdAt: readString(json['created_at']) ?? '',
    filename: readString(json['filename']) ?? '',
    id: readString(json['id']) ?? '',
    sizeBytes: readInt(json['size_bytes']) ?? 0,
    version: readString(json['version']) ?? '',
  );

  final String createdAt;
  final String filename;
  final String id;
  final int sizeBytes;
  final String version;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'filename': filename,
    'id': id,
    'size_bytes': sizeBytes,
    'version': version,
  };
}

/// The backup listing, newest first, plus where they are stored.
class BackupListResponse {
  const BackupListResponse({
    this.backups = const [],
    this.directory = '',
    this.includesDatabase = false,
    this.totalBytes = 0,
  });

  factory BackupListResponse.fromJson(Map<String, Object?> json) => BackupListResponse(
    backups: readList(json['backups'], (e) => readObject(e, BackupItem.fromJson)) ?? const [],
    directory: readString(json['directory']) ?? '',
    includesDatabase: readBool(json['includes_database']) ?? false,
    totalBytes: readInt(json['total_bytes']) ?? 0,
  );

  final List<BackupItem> backups;
  final String directory;
  final bool includesDatabase;
  final int totalBytes;

  Map<String, Object?> toJson() => {
    'backups': backups.map((e) => e.toJson()).toList(),
    'directory': directory,
    'includes_database': includesDatabase,
    'total_bytes': totalBytes,
  };
}

/// Partial update of backup settings. Omitted fields are left alone.
class BackupSettingsPatch {
  const BackupSettingsPatch({
    this.backupDir,
    this.backupRetentionCount,
    this.backupRetentionGb,
    this.backupSchedule,
    this.backupScheduleHour,
    this.backupScheduleMinute,
    this.backupScheduleWeekday,
  });

  factory BackupSettingsPatch.fromJson(Map<String, Object?> json) => BackupSettingsPatch(
    backupDir: readString(json['backup_dir']),
    backupRetentionCount: readInt(json['backup_retention_count']),
    backupRetentionGb: readInt(json['backup_retention_gb']),
    backupSchedule: readString(json['backup_schedule']),
    backupScheduleHour: readInt(json['backup_schedule_hour']),
    backupScheduleMinute: readInt(json['backup_schedule_minute']),
    backupScheduleWeekday: readInt(json['backup_schedule_weekday']),
  );

  final String? backupDir;
  final int? backupRetentionCount;
  final int? backupRetentionGb;
  final String? backupSchedule;
  final int? backupScheduleHour;
  final int? backupScheduleMinute;
  final int? backupScheduleWeekday;

  Map<String, Object?> toJson() => {
    'backup_dir': backupDir,
    'backup_retention_count': backupRetentionCount,
    'backup_retention_gb': backupRetentionGb,
    'backup_schedule': backupSchedule,
    'backup_schedule_hour': backupScheduleHour,
    'backup_schedule_minute': backupScheduleMinute,
    'backup_schedule_weekday': backupScheduleWeekday,
  };
}

/// Effective backup settings. `*_env_locked` marks fields pinned by env vars
/// and therefore read-only in the admin UI.
class BackupSettingsResponse {
  const BackupSettingsResponse({
    this.backupDir = '',
    this.backupRetentionCount = 0,
    this.backupRetentionGb = 0,
    this.backupSchedule = '',
    this.backupScheduleHour = 0,
    this.backupScheduleMinute = 0,
    this.backupScheduleWeekday = 0,
    this.dirEnvLocked = false,
    this.retentionCountEnvLocked = false,
    this.retentionGbEnvLocked = false,
    this.scheduleEnvLocked = false,
  });

  factory BackupSettingsResponse.fromJson(Map<String, Object?> json) => BackupSettingsResponse(
    backupDir: readString(json['backup_dir']) ?? '',
    backupRetentionCount: readInt(json['backup_retention_count']) ?? 0,
    backupRetentionGb: readInt(json['backup_retention_gb']) ?? 0,
    backupSchedule: readString(json['backup_schedule']) ?? '',
    backupScheduleHour: readInt(json['backup_schedule_hour']) ?? 0,
    backupScheduleMinute: readInt(json['backup_schedule_minute']) ?? 0,
    backupScheduleWeekday: readInt(json['backup_schedule_weekday']) ?? 0,
    dirEnvLocked: readBool(json['dir_env_locked']) ?? false,
    retentionCountEnvLocked: readBool(json['retention_count_env_locked']) ?? false,
    retentionGbEnvLocked: readBool(json['retention_gb_env_locked']) ?? false,
    scheduleEnvLocked: readBool(json['schedule_env_locked']) ?? false,
  );

  final String backupDir;
  final int backupRetentionCount;
  final int backupRetentionGb;
  final String backupSchedule;
  final int backupScheduleHour;
  final int backupScheduleMinute;
  final int backupScheduleWeekday;
  final bool dirEnvLocked;
  final bool retentionCountEnvLocked;
  final bool retentionGbEnvLocked;
  final bool scheduleEnvLocked;

  Map<String, Object?> toJson() => {
    'backup_dir': backupDir,
    'backup_retention_count': backupRetentionCount,
    'backup_retention_gb': backupRetentionGb,
    'backup_schedule': backupSchedule,
    'backup_schedule_hour': backupScheduleHour,
    'backup_schedule_minute': backupScheduleMinute,
    'backup_schedule_weekday': backupScheduleWeekday,
    'dir_env_locked': dirEnvLocked,
    'retention_count_env_locked': retentionCountEnvLocked,
    'retention_gb_env_locked': retentionGbEnvLocked,
    'schedule_env_locked': scheduleEnvLocked,
  };
}

class BannerFocusOut {
  const BannerFocusOut({this.bannerFocusY = 0});

  factory BannerFocusOut.fromJson(Map<String, Object?> json) =>
      BannerFocusOut(bannerFocusY: readInt(json['banner_focus_y']) ?? 0);

  final int bannerFocusY;

  Map<String, Object?> toJson() => {'banner_focus_y': bannerFocusY};
}

/// Set the banner from an image Grimoire already holds (issue #286).
///
/// `source_type` is one of the kinds `services.image_source.SOURCE_TYPES`
/// accepts; `campaign_file` resolves against this campaign's own uploads.
class BannerSourceIn {
  const BannerSourceIn({this.sourceId = '', this.sourceType = ''});

  factory BannerSourceIn.fromJson(Map<String, Object?> json) => BannerSourceIn(
    sourceId: readString(json['source_id']) ?? '',
    sourceType: readString(json['source_type']) ?? '',
  );

  final String sourceId;
  final String sourceType;

  Map<String, Object?> toJson() => {'source_id': sourceId, 'source_type': sourceType};
}

class BannerUploadOut {
  const BannerUploadOut({this.bannerPath = ''});

  factory BannerUploadOut.fromJson(Map<String, Object?> json) =>
      BannerUploadOut(bannerPath: readString(json['banner_path']) ?? '');

  final String bannerPath;

  Map<String, Object?> toJson() => {'banner_path': bannerPath};
}

/// ``POST /books/bulk``: the bulk result plus the files it moved.
///
/// ``moved`` lists every book whose file a category change moved to another
/// folder, with its new library-relative path; empty when nothing moved.
class BookBulkResult {
  const BookBulkResult({this.errors = const [], this.moved, this.updated = const []});

  factory BookBulkResult.fromJson(Map<String, Object?> json) => BookBulkResult(
    errors: readList(json['errors'], (e) => readObject(e, BulkItemError.fromJson)) ?? const [],
    moved: readList(json['moved'], (e) => readObject(e, BookMove.fromJson)),
    updated: readList(json['updated'], (e) => readString(e)) ?? const [],
  );

  final List<BulkItemError> errors;
  final List<BookMove>? moved;
  final List<String> updated;

  Map<String, Object?> toJson() => {
    'errors': errors.map((e) => e.toJson()).toList(),
    'moved': moved?.map((e) => e.toJson()).toList(),
    'updated': updated.map((e) => e).toList(),
  };
}

/// One book, as built by `core.get_book`.
class BookDetail {
  const BookDetail({
    this.accessLevel,
    this.addedAt,
    this.artists = const [],
    this.authors = const [],
    this.canReocr = false,
    this.category,
    this.codexId,
    this.contentToken,
    this.coverVersion,
    this.day,
    this.description,
    this.effectiveAccessLevel = '',
    this.factions = const [],
    this.fileSize,
    this.filename = '',
    this.gameSystem,
    this.gameType = 'ttrpg',
    this.genres = const [],
    this.hasCustomCover = false,
    this.hasThumbnail,
    this.id = '',
    this.indexFailed,
    this.indexed,
    this.isExplicit = false,
    this.isMissing = false,
    this.isbn = '',
    this.language = '',
    this.license = '',
    this.linkedSystems = const [],
    this.mimeType,
    this.month,
    this.ocrDpi,
    this.ocrIndexed = false,
    this.ocrPagesSkipped = 0,
    this.ocrPending = false,
    this.pageCount,
    this.productCode = '',
    this.publisher,
    this.publisherUrl,
    this.relativePath,
    this.tags = const [],
    this.title = '',
    this.urls = const [],
    this.variantKind = '',
    this.variantLabel = '',
    this.variantMainFilename = '',
    this.variantMainId,
    this.variantMainKind = '',
    this.variantMainLabel = '',
    this.variantParentId,
    this.variants = const [],
    this.version = '',
    this.year,
  });

  factory BookDetail.fromJson(Map<String, Object?> json) => BookDetail(
    accessLevel: readString(json['access_level']),
    addedAt: readString(json['added_at']),
    artists: readList(json['artists'], (e) => readString(e)) ?? const [],
    authors: readList(json['authors'], (e) => readString(e)) ?? const [],
    canReocr: readBool(json['can_reocr']) ?? false,
    category: readString(json['category']),
    codexId: readString(json['codex_id']),
    contentToken: readString(json['content_token']),
    coverVersion: readString(json['cover_version']),
    day: readInt(json['day']),
    description: readString(json['description']),
    effectiveAccessLevel: readString(json['effective_access_level']) ?? '',
    factions: readList(json['factions'], (e) => readObject(e, BookFactionRef.fromJson)) ?? const [],
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    gameSystem: readObject(json['game_system'], BookSystemRef.fromJson),
    gameType: readString(json['game_type']) ?? 'ttrpg',
    genres: readList(json['genres'], (e) => readString(e)) ?? const [],
    hasCustomCover: readBool(json['has_custom_cover']) ?? false,
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    indexFailed: readBool(json['index_failed']),
    indexed: readBool(json['indexed']),
    isExplicit: readBool(json['is_explicit']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    isbn: readString(json['isbn']) ?? '',
    language: readString(json['language']) ?? '',
    license: readString(json['license']) ?? '',
    linkedSystems:
        readList(json['linked_systems'], (e) => readObject(e, BookSystemLinkRef.fromJson)) ??
        const [],
    mimeType: readString(json['mime_type']),
    month: readInt(json['month']),
    ocrDpi: readInt(json['ocr_dpi']),
    ocrIndexed: readBool(json['ocr_indexed']) ?? false,
    ocrPagesSkipped: readInt(json['ocr_pages_skipped']) ?? 0,
    ocrPending: readBool(json['ocr_pending']) ?? false,
    pageCount: readInt(json['page_count']),
    productCode: readString(json['product_code']) ?? '',
    publisher: readString(json['publisher']),
    publisherUrl: readString(json['publisher_url']),
    relativePath: readString(json['relative_path']),
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
    urls: readList(json['urls'], (e) => readObject(e, LinkRef.fromJson)) ?? const [],
    variantKind: readString(json['variant_kind']) ?? '',
    variantLabel: readString(json['variant_label']) ?? '',
    variantMainFilename: readString(json['variant_main_filename']) ?? '',
    variantMainId: readString(json['variant_main_id']),
    variantMainKind: readString(json['variant_main_kind']) ?? '',
    variantMainLabel: readString(json['variant_main_label']) ?? '',
    variantParentId: readString(json['variant_parent_id']),
    variants: readList(json['variants'], (e) => readObject(e, VariantEntry.fromJson)) ?? const [],
    version: readString(json['version']) ?? '',
    year: readInt(json['year']),
  );

  final String? accessLevel;
  final String? addedAt;
  final List<String> artists;
  final List<String> authors;
  final bool canReocr;
  final String? category;
  final String? codexId;
  final String? contentToken;
  final String? coverVersion;
  final int? day;
  final String? description;
  final String effectiveAccessLevel;
  final List<BookFactionRef> factions;
  final int? fileSize;
  final String filename;
  final BookSystemRef? gameSystem;
  final String gameType;
  final List<String> genres;
  final bool hasCustomCover;
  final bool? hasThumbnail;
  final String id;
  final bool? indexFailed;
  final bool? indexed;
  final bool isExplicit;
  final bool isMissing;
  final String isbn;
  final String language;
  final String license;
  final List<BookSystemLinkRef> linkedSystems;
  final String? mimeType;
  final int? month;
  final int? ocrDpi;
  final bool ocrIndexed;
  final int ocrPagesSkipped;
  final bool ocrPending;
  final int? pageCount;
  final String productCode;
  final String? publisher;
  final String? publisherUrl;
  final String? relativePath;
  final List<String> tags;
  final String title;
  final List<LinkRef> urls;
  final String variantKind;
  final String variantLabel;
  final String variantMainFilename;
  final String? variantMainId;
  final String variantMainKind;
  final String variantMainLabel;
  final String? variantParentId;
  final List<VariantEntry> variants;
  final String version;
  final int? year;

  Map<String, Object?> toJson() => {
    'access_level': accessLevel,
    'added_at': addedAt,
    'artists': artists.map((e) => e).toList(),
    'authors': authors.map((e) => e).toList(),
    'can_reocr': canReocr,
    'category': category,
    'codex_id': codexId,
    'content_token': contentToken,
    'cover_version': coverVersion,
    'day': day,
    'description': description,
    'effective_access_level': effectiveAccessLevel,
    'factions': factions.map((e) => e.toJson()).toList(),
    'file_size': fileSize,
    'filename': filename,
    'game_system': gameSystem?.toJson(),
    'game_type': gameType,
    'genres': genres.map((e) => e).toList(),
    'has_custom_cover': hasCustomCover,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'index_failed': indexFailed,
    'indexed': indexed,
    'is_explicit': isExplicit,
    'is_missing': isMissing,
    'isbn': isbn,
    'language': language,
    'license': license,
    'linked_systems': linkedSystems.map((e) => e.toJson()).toList(),
    'mime_type': mimeType,
    'month': month,
    'ocr_dpi': ocrDpi,
    'ocr_indexed': ocrIndexed,
    'ocr_pages_skipped': ocrPagesSkipped,
    'ocr_pending': ocrPending,
    'page_count': pageCount,
    'product_code': productCode,
    'publisher': publisher,
    'publisher_url': publisherUrl,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'urls': urls.map((e) => e.toJson()).toList(),
    'variant_kind': variantKind,
    'variant_label': variantLabel,
    'variant_main_filename': variantMainFilename,
    'variant_main_id': variantMainId,
    'variant_main_kind': variantMainKind,
    'variant_main_label': variantMainLabel,
    'variant_parent_id': variantParentId,
    'variants': variants.map((e) => e.toJson()).toList(),
    'version': version,
    'year': year,
  };
}

/// A wargame faction the book is filed under.
class BookFactionRef {
  const BookFactionRef({this.id = '', this.name = '', this.parentId});

  factory BookFactionRef.fromJson(Map<String, Object?> json) => BookFactionRef(
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    parentId: readString(json['parent_id']),
  );

  final String id;
  final String name;
  final String? parentId;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'parent_id': parentId};
}

class BookFolderOut {
  const BookFolderOut({this.path = '', this.tags = const []});

  factory BookFolderOut.fromJson(Map<String, Object?> json) => BookFolderOut(
    path: readString(json['path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String path;
  final List<String> tags;

  Map<String, Object?> toJson() => {'path': path, 'tags': tags.map((e) => e).toList()};
}

class BookFoldersResponse {
  const BookFoldersResponse({this.folders = const []});

  factory BookFoldersResponse.fromJson(Map<String, Object?> json) => BookFoldersResponse(
    folders: readList(json['folders'], (e) => readObject(e, BookFolderOut.fromJson)) ?? const [],
  );

  final List<BookFolderOut> folders;

  Map<String, Object?> toJson() => {'folders': folders.map((e) => e.toJson()).toList()};
}

/// One row of `list_books` — a deliberately smaller shape than `get_book`.
class BookListItem {
  const BookListItem({
    this.accessLevel,
    this.addedAt,
    this.canReocr = false,
    this.category,
    this.coverVersion,
    this.effectiveAccessLevel = '',
    this.fileSize,
    this.filename = '',
    this.gameSystemId,
    this.hasThumbnail,
    this.id = '',
    this.indexFailed,
    this.indexed,
    this.isExplicit = false,
    this.isMissing = false,
    this.mimeType,
    this.ocrIndexed = false,
    this.pageCount,
    this.shelfCategory,
    this.title = '',
    this.variantCount = 0,
  });

  factory BookListItem.fromJson(Map<String, Object?> json) => BookListItem(
    accessLevel: readString(json['access_level']),
    addedAt: readString(json['added_at']),
    canReocr: readBool(json['can_reocr']) ?? false,
    category: readString(json['category']),
    coverVersion: readString(json['cover_version']),
    effectiveAccessLevel: readString(json['effective_access_level']) ?? '',
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    gameSystemId: readString(json['game_system_id']),
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    indexFailed: readBool(json['index_failed']),
    indexed: readBool(json['indexed']),
    isExplicit: readBool(json['is_explicit']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    mimeType: readString(json['mime_type']),
    ocrIndexed: readBool(json['ocr_indexed']) ?? false,
    pageCount: readInt(json['page_count']),
    shelfCategory: readString(json['shelf_category']),
    title: readString(json['title']) ?? '',
    variantCount: readInt(json['variant_count']) ?? 0,
  );

  final String? accessLevel;
  final String? addedAt;
  final bool canReocr;
  final String? category;
  final String? coverVersion;
  final String effectiveAccessLevel;
  final int? fileSize;
  final String filename;
  final String? gameSystemId;
  final bool? hasThumbnail;
  final String id;
  final bool? indexFailed;
  final bool? indexed;
  final bool isExplicit;
  final bool isMissing;
  final String? mimeType;
  final bool ocrIndexed;
  final int? pageCount;
  final String? shelfCategory;
  final String title;
  final int variantCount;

  Map<String, Object?> toJson() => {
    'access_level': accessLevel,
    'added_at': addedAt,
    'can_reocr': canReocr,
    'category': category,
    'cover_version': coverVersion,
    'effective_access_level': effectiveAccessLevel,
    'file_size': fileSize,
    'filename': filename,
    'game_system_id': gameSystemId,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'index_failed': indexFailed,
    'indexed': indexed,
    'is_explicit': isExplicit,
    'is_missing': isMissing,
    'mime_type': mimeType,
    'ocr_indexed': ocrIndexed,
    'page_count': pageCount,
    'shelf_category': shelfCategory,
    'title': title,
    'variant_count': variantCount,
  };
}

class BookListResponse {
  const BookListResponse({this.books = const [], this.total = 0});

  factory BookListResponse.fromJson(Map<String, Object?> json) => BookListResponse(
    books: readList(json['books'], (e) => readObject(e, BookListItem.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<BookListItem> books;
  final int total;

  Map<String, Object?> toJson() => {'books': books.map((e) => e.toJson()).toList(), 'total': total};
}

/// A file a bulk category change moved: the book and its new path.
class BookMove {
  const BookMove({this.id = '', this.relativePath = ''});

  factory BookMove.fromJson(Map<String, Object?> json) => BookMove(
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
  );

  final String id;
  final String relativePath;

  Map<String, Object?> toJson() => {'id': id, 'relative_path': relativePath};
}

/// One book, as built by `_serializers.serialize_book`.
///
/// The variant count comes from the mixin, so this row carries the same
/// "has other versions" signal as the /books list rows do.
class BookOut {
  const BookOut({
    this.accessLevel,
    this.addedAt,
    this.artists = const [],
    this.authors = const [],
    this.canReocr = false,
    this.category,
    this.codexId,
    this.coverVersion,
    this.day,
    this.description,
    this.factions = const [],
    this.fileSize,
    this.filename = '',
    this.gameSystemId,
    this.gameType = 'ttrpg',
    this.genres = const [],
    this.hasCustomCover = false,
    this.hasThumbnail,
    this.id = '',
    this.indexError,
    this.indexFailed,
    this.indexed,
    this.isExplicit = false,
    this.isLinked = false,
    this.isMissing = false,
    this.isbn = '',
    this.language = '',
    this.license = '',
    this.linkedFrom,
    this.mimeType,
    this.month,
    this.ocrDpi,
    this.ocrIndexed = false,
    this.ocrPagesSkipped = 0,
    this.pageCount,
    this.productCode = '',
    this.publisher,
    this.publisherUrl,
    this.relativePath = '',
    this.shelfCategory,
    this.tags = const [],
    this.title = '',
    this.urls = const [],
    this.variantCount = 0,
    this.variantKinds,
    this.version = '',
    this.year,
  });

  factory BookOut.fromJson(Map<String, Object?> json) => BookOut(
    accessLevel: readString(json['access_level']),
    addedAt: readString(json['added_at']),
    artists: readList(json['artists'], (e) => readString(e)) ?? const [],
    authors: readList(json['authors'], (e) => readString(e)) ?? const [],
    canReocr: readBool(json['can_reocr']) ?? false,
    category: readString(json['category']),
    codexId: readString(json['codex_id']),
    coverVersion: readString(json['cover_version']),
    day: readInt(json['day']),
    description: readString(json['description']),
    factions: readList(json['factions'], (e) => readObject(e, FactionRef.fromJson)) ?? const [],
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    gameSystemId: readString(json['game_system_id']),
    gameType: readString(json['game_type']) ?? 'ttrpg',
    genres: readList(json['genres'], (e) => readString(e)) ?? const [],
    hasCustomCover: readBool(json['has_custom_cover']) ?? false,
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    indexError: readString(json['index_error']),
    indexFailed: readBool(json['index_failed']),
    indexed: readBool(json['indexed']),
    isExplicit: readBool(json['is_explicit']) ?? false,
    isLinked: readBool(json['is_linked']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    isbn: readString(json['isbn']) ?? '',
    language: readString(json['language']) ?? '',
    license: readString(json['license']) ?? '',
    linkedFrom: readObject(json['linked_from'], LinkedSystemRef.fromJson),
    mimeType: readString(json['mime_type']),
    month: readInt(json['month']),
    ocrDpi: readInt(json['ocr_dpi']),
    ocrIndexed: readBool(json['ocr_indexed']) ?? false,
    ocrPagesSkipped: readInt(json['ocr_pages_skipped']) ?? 0,
    pageCount: readInt(json['page_count']),
    productCode: readString(json['product_code']) ?? '',
    publisher: readString(json['publisher']),
    publisherUrl: readString(json['publisher_url']),
    relativePath: readString(json['relative_path']) ?? '',
    shelfCategory: readString(json['shelf_category']),
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
    urls: readList(json['urls'], (e) => readObject(e, LinkRef.fromJson)) ?? const [],
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
    version: readString(json['version']) ?? '',
    year: readInt(json['year']),
  );

  final String? accessLevel;
  final String? addedAt;
  final List<String> artists;
  final List<String> authors;
  final bool canReocr;
  final String? category;
  final String? codexId;
  final String? coverVersion;
  final int? day;
  final String? description;
  final List<FactionRef> factions;
  final int? fileSize;
  final String filename;
  final String? gameSystemId;
  final String gameType;
  final List<String> genres;
  final bool hasCustomCover;
  final bool? hasThumbnail;
  final String id;
  final String? indexError;
  final bool? indexFailed;
  final bool? indexed;
  final bool isExplicit;
  final bool isLinked;
  final bool isMissing;
  final String isbn;
  final String language;
  final String license;
  final LinkedSystemRef? linkedFrom;
  final String? mimeType;
  final int? month;
  final int? ocrDpi;
  final bool ocrIndexed;
  final int ocrPagesSkipped;
  final int? pageCount;
  final String productCode;
  final String? publisher;
  final String? publisherUrl;
  final String relativePath;
  final String? shelfCategory;
  final List<String> tags;
  final String title;
  final List<LinkRef> urls;
  final int variantCount;
  final List<String>? variantKinds;
  final String version;
  final int? year;

  Map<String, Object?> toJson() => {
    'access_level': accessLevel,
    'added_at': addedAt,
    'artists': artists.map((e) => e).toList(),
    'authors': authors.map((e) => e).toList(),
    'can_reocr': canReocr,
    'category': category,
    'codex_id': codexId,
    'cover_version': coverVersion,
    'day': day,
    'description': description,
    'factions': factions.map((e) => e.toJson()).toList(),
    'file_size': fileSize,
    'filename': filename,
    'game_system_id': gameSystemId,
    'game_type': gameType,
    'genres': genres.map((e) => e).toList(),
    'has_custom_cover': hasCustomCover,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'index_error': indexError,
    'index_failed': indexFailed,
    'indexed': indexed,
    'is_explicit': isExplicit,
    'is_linked': isLinked,
    'is_missing': isMissing,
    'isbn': isbn,
    'language': language,
    'license': license,
    'linked_from': linkedFrom?.toJson(),
    'mime_type': mimeType,
    'month': month,
    'ocr_dpi': ocrDpi,
    'ocr_indexed': ocrIndexed,
    'ocr_pages_skipped': ocrPagesSkipped,
    'page_count': pageCount,
    'product_code': productCode,
    'publisher': publisher,
    'publisher_url': publisherUrl,
    'relative_path': relativePath,
    'shelf_category': shelfCategory,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'urls': urls.map((e) => e.toJson()).toList(),
    'variant_count': variantCount,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
    'version': version,
    'year': year,
  };
}

/// A system a book is linked onto, and the category it stands under there.
class BookSystemLinkRef {
  const BookSystemLinkRef({
    this.category,
    this.gameType = 'ttrpg',
    this.id = '',
    this.isOnePage = false,
    this.name = '',
  });

  factory BookSystemLinkRef.fromJson(Map<String, Object?> json) => BookSystemLinkRef(
    category: readString(json['category']),
    gameType: readString(json['game_type']) ?? 'ttrpg',
    id: readString(json['id']) ?? '',
    isOnePage: readBool(json['is_one_page']) ?? false,
    name: readString(json['name']) ?? '',
  );

  final String? category;
  final String gameType;
  final String id;
  final bool isOnePage;
  final String name;

  Map<String, Object?> toJson() => {
    'category': category,
    'game_type': gameType,
    'id': id,
    'is_one_page': isOnePage,
    'name': name,
  };
}

/// The book's game system, or null when it belongs to none.
class BookSystemRef {
  const BookSystemRef({
    this.gameType = 'ttrpg',
    this.id = '',
    this.isOnePage = false,
    this.isSystemAgnostic = false,
    this.name = '',
    this.slug = '',
  });

  factory BookSystemRef.fromJson(Map<String, Object?> json) => BookSystemRef(
    gameType: readString(json['game_type']) ?? 'ttrpg',
    id: readString(json['id']) ?? '',
    isOnePage: readBool(json['is_one_page']) ?? false,
    isSystemAgnostic: readBool(json['is_system_agnostic']) ?? false,
    name: readString(json['name']) ?? '',
    slug: readString(json['slug']) ?? '',
  );

  final String gameType;
  final String id;
  final bool isOnePage;
  final bool isSystemAgnostic;
  final String name;
  final String slug;

  Map<String, Object?> toJson() => {
    'game_type': gameType,
    'id': id,
    'is_one_page': isOnePage,
    'is_system_agnostic': isSystemAgnostic,
    'name': name,
    'slug': slug,
  };
}

/// One bookmark, as built by `_helpers._serialize`.
class BookmarkOut {
  const BookmarkOut({
    this.bookId = '',
    this.createdAt = '',
    this.id = '',
    this.label,
    this.notes = '',
    this.pageNumber = 0,
    this.selectedText,
  });

  factory BookmarkOut.fromJson(Map<String, Object?> json) => BookmarkOut(
    bookId: readString(json['book_id']) ?? '',
    createdAt: readString(json['created_at']) ?? '',
    id: readString(json['id']) ?? '',
    label: readString(json['label']),
    notes: readString(json['notes']) ?? '',
    pageNumber: readInt(json['page_number']) ?? 0,
    selectedText: readString(json['selected_text']),
  );

  final String bookId;
  final String createdAt;
  final String id;
  final String? label;
  final String notes;
  final int pageNumber;
  final String? selectedText;

  Map<String, Object?> toJson() => {
    'book_id': bookId,
    'created_at': createdAt,
    'id': id,
    'label': label,
    'notes': notes,
    'page_number': pageNumber,
    'selected_text': selectedText,
  };
}

/// One row in a folder listing — a folder or an indexed/unindexed file.
class BrowseEntry {
  const BrowseEntry({
    this.acceptsContainerKind = false,
    this.acceptsFramesMarker = false,
    this.brokenLink = false,
    this.categoryHost = false,
    this.childCount,
    this.collection,
    this.containerKind,
    this.framesContainer = false,
    this.hasThumbnail = false,
    this.isDir = false,
    this.isMissing = false,
    this.linkTarget,
    this.linked = false,
    this.name = '',
    this.nsfw = false,
    this.path = '',
    this.recordId,
    this.size,
    this.title,
    this.unreadableName = false,
  });

  factory BrowseEntry.fromJson(Map<String, Object?> json) => BrowseEntry(
    acceptsContainerKind: readBool(json['accepts_container_kind']) ?? false,
    acceptsFramesMarker: readBool(json['accepts_frames_marker']) ?? false,
    brokenLink: readBool(json['broken_link']) ?? false,
    categoryHost: readBool(json['category_host']) ?? false,
    childCount: readInt(json['child_count']),
    collection: readString(json['collection']),
    containerKind: readString(json['container_kind']),
    framesContainer: readBool(json['frames_container']) ?? false,
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    isDir: readBool(json['is_dir']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    linkTarget: readString(json['link_target']),
    linked: readBool(json['linked']) ?? false,
    name: readString(json['name']) ?? '',
    nsfw: readBool(json['nsfw']) ?? false,
    path: readString(json['path']) ?? '',
    recordId: readString(json['record_id']),
    size: readInt(json['size']),
    title: readString(json['title']),
    unreadableName: readBool(json['unreadable_name']) ?? false,
  );

  final bool acceptsContainerKind;
  final bool acceptsFramesMarker;
  final bool brokenLink;
  final bool categoryHost;
  final int? childCount;
  final String? collection;
  final String? containerKind;
  final bool framesContainer;
  final bool hasThumbnail;
  final bool isDir;
  final bool isMissing;
  final String? linkTarget;
  final bool linked;
  final String name;
  final bool nsfw;
  final String path;
  final String? recordId;
  final int? size;
  final String? title;
  final bool unreadableName;

  Map<String, Object?> toJson() => {
    'accepts_container_kind': acceptsContainerKind,
    'accepts_frames_marker': acceptsFramesMarker,
    'broken_link': brokenLink,
    'category_host': categoryHost,
    'child_count': childCount,
    'collection': collection,
    'container_kind': containerKind,
    'frames_container': framesContainer,
    'has_thumbnail': hasThumbnail,
    'is_dir': isDir,
    'is_missing': isMissing,
    'link_target': linkTarget,
    'linked': linked,
    'name': name,
    'nsfw': nsfw,
    'path': path,
    'record_id': recordId,
    'size': size,
    'title': title,
    'unreadable_name': unreadableName,
  };
}

class BrowseResponse {
  const BrowseResponse({
    this.categoryHost = false,
    this.childrenAcceptContainerKind = false,
    this.childrenAcceptFramesMarker = false,
    this.entries = const [],
    this.linked = false,
    this.parent,
    this.path = '',
    this.singletonsTaken,
    this.total = 0,
    this.truncated = false,
    this.writable = false,
  });

  factory BrowseResponse.fromJson(Map<String, Object?> json) => BrowseResponse(
    categoryHost: readBool(json['category_host']) ?? false,
    childrenAcceptContainerKind: readBool(json['children_accept_container_kind']) ?? false,
    childrenAcceptFramesMarker: readBool(json['children_accept_frames_marker']) ?? false,
    entries: readList(json['entries'], (e) => readObject(e, BrowseEntry.fromJson)) ?? const [],
    linked: readBool(json['linked']) ?? false,
    parent: readString(json['parent']),
    path: readString(json['path']) ?? '',
    singletonsTaken: readMap(json['singletons_taken'], (e) => readString(e)),
    total: readInt(json['total']) ?? 0,
    truncated: readBool(json['truncated']) ?? false,
    writable: readBool(json['writable']) ?? false,
  );

  final bool categoryHost;
  final bool childrenAcceptContainerKind;
  final bool childrenAcceptFramesMarker;
  final List<BrowseEntry> entries;
  final bool linked;
  final String? parent;
  final String path;
  final Map<String, String>? singletonsTaken;
  final int total;
  final bool truncated;
  final bool writable;

  Map<String, Object?> toJson() => {
    'category_host': categoryHost,
    'children_accept_container_kind': childrenAcceptContainerKind,
    'children_accept_frames_marker': childrenAcceptFramesMarker,
    'entries': entries.map((e) => e.toJson()).toList(),
    'linked': linked,
    'parent': parent,
    'path': path,
    'singletons_taken': singletonsTaken,
    'total': total,
    'truncated': truncated,
    'writable': writable,
  };
}

class BulkItemError {
  const BulkItemError({this.detail = '', this.id = ''});

  factory BulkItemError.fromJson(Map<String, Object?> json) =>
      BulkItemError(detail: readString(json['detail']) ?? '', id: readString(json['id']) ?? '');

  final String detail;
  final String id;

  Map<String, Object?> toJson() => {'detail': detail, 'id': id};
}

/// ``run_bulk_update``'s response: no ``tags`` key.
///
/// Kept separate from :class:`BulkTagResult` rather than carrying an optional
/// ``tags`` field, because an ``Optional`` field is *materialised* as an
/// explicit ``tags: null`` by the response serializer — adding a key these
/// endpoints never returned. Use :class:`BulkTagResult` for the add-tags
/// routes, which really do return it.
class BulkResult {
  const BulkResult({this.errors = const [], this.updated = const []});

  factory BulkResult.fromJson(Map<String, Object?> json) => BulkResult(
    errors: readList(json['errors'], (e) => readObject(e, BulkItemError.fromJson)) ?? const [],
    updated: readList(json['updated'], (e) => readString(e)) ?? const [],
  );

  final List<BulkItemError> errors;
  final List<String> updated;

  Map<String, Object?> toJson() => {
    'errors': errors.map((e) => e.toJson()).toList(),
    'updated': updated.map((e) => e).toList(),
  };
}

/// ``run_bulk_add_tags``'s response: the base shape plus per-id display tags.
class BulkTagResult {
  const BulkTagResult({this.errors = const [], this.tags = const {}, this.updated = const []});

  factory BulkTagResult.fromJson(Map<String, Object?> json) => BulkTagResult(
    errors: readList(json['errors'], (e) => readObject(e, BulkItemError.fromJson)) ?? const [],
    tags: readMap(json['tags'], (e) => readList(e, (e) => readString(e))) ?? const {},
    updated: readList(json['updated'], (e) => readString(e)) ?? const [],
  );

  final List<BulkItemError> errors;
  final Map<String, List<String>> tags;
  final List<String> updated;

  Map<String, Object?> toJson() => {
    'errors': errors.map((e) => e.toJson()).toList(),
    'tags': tags,
    'updated': updated.map((e) => e).toList(),
  };
}

/// The caller's ICS subscription state.
///
/// Every URL is null unless the user has minted a token *and* BASE_URL names a
/// real public origin — a feed URL built from the localhost default would be
/// unreachable from the calendar app that has to poll it.
class CalendarSubscriptionOut {
  const CalendarSubscriptionOut({
    this.baseUrlConfigured = false,
    this.campaignFeedUrl,
    this.feedUrl,
    this.hasToken = false,
    this.webcalUrl,
  });

  factory CalendarSubscriptionOut.fromJson(Map<String, Object?> json) => CalendarSubscriptionOut(
    baseUrlConfigured: readBool(json['base_url_configured']) ?? false,
    campaignFeedUrl: readString(json['campaign_feed_url']),
    feedUrl: readString(json['feed_url']),
    hasToken: readBool(json['has_token']) ?? false,
    webcalUrl: readString(json['webcal_url']),
  );

  final bool baseUrlConfigured;
  final String? campaignFeedUrl;
  final String? feedUrl;
  final bool hasToken;
  final String? webcalUrl;

  Map<String, Object?> toJson() => {
    'base_url_configured': baseUrlConfigured,
    'campaign_feed_url': campaignFeedUrl,
    'feed_url': feedUrl,
    'has_token': hasToken,
    'webcal_url': webcalUrl,
  };
}

/// One GM-defined category, from ``categories._serialize``.
class CampaignCategoryOut {
  const CampaignCategoryOut({
    this.icon,
    this.iconColor,
    this.id = '',
    this.kind = '',
    this.name = '',
    this.sortOrder,
  });

  factory CampaignCategoryOut.fromJson(Map<String, Object?> json) => CampaignCategoryOut(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    kind: readString(json['kind']) ?? '',
    name: readString(json['name']) ?? '',
    sortOrder: readInt(json['sort_order']),
  );

  final String? icon;
  final String? iconColor;
  final String id;
  final String kind;
  final String name;
  final int? sortOrder;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'kind': kind,
    'name': name,
    'sort_order': sortOrder,
  };
}

class CampaignCreate {
  const CampaignCreate({
    this.description = '',
    this.gmTitle = 'Game Master',
    this.isGmCampaign = false,
    this.labels,
    this.name = '',
    this.parentCampaignId,
    this.resources,
    this.systemId,
    this.systemName,
  });

  factory CampaignCreate.fromJson(Map<String, Object?> json) => CampaignCreate(
    description: readString(json['description']) ?? '',
    gmTitle: readString(json['gm_title']) ?? 'Game Master',
    isGmCampaign: readBool(json['is_gm_campaign']) ?? false,
    labels: readList(json['labels'], (e) => readString(e)),
    name: readString(json['name']) ?? '',
    parentCampaignId: readString(json['parent_campaign_id']),
    resources: readList(json['resources'], (e) => readObject(e, CampaignResourceInput.fromJson)),
    systemId: readString(json['system_id']),
    systemName: readString(json['system_name']),
  );

  final String description;
  final String gmTitle;
  final bool isGmCampaign;
  final List<String>? labels;
  final String name;
  final String? parentCampaignId;
  final List<CampaignResourceInput>? resources;
  final String? systemId;
  final String? systemName;

  Map<String, Object?> toJson() => {
    'description': description,
    'gm_title': gmTitle,
    'is_gm_campaign': isGmCampaign,
    'labels': labels?.map((e) => e).toList(),
    'name': name,
    'parent_campaign_id': parentCampaignId,
    'resources': resources?.map((e) => e.toJson()).toList(),
    'system_id': systemId,
    'system_name': systemName,
  };
}

class CampaignGmOut {
  const CampaignGmOut({this.displayName = '', this.userId = ''});

  factory CampaignGmOut.fromJson(Map<String, Object?> json) => CampaignGmOut(
    displayName: readString(json['display_name']) ?? '',
    userId: readString(json['user_id']) ?? '',
  );

  final String displayName;
  final String userId;

  Map<String, Object?> toJson() => {'display_name': displayName, 'user_id': userId};
}

/// One row of ``_helpers.build_members`` / ``core._members``.
///
/// Three shapes share this model: the GM owner row, a player row, and the
/// lighter row ``list_campaigns`` builds. Only the keys common to all of them
/// are required; everything a single shape omits is Optional.
class CampaignMemberOut {
  const CampaignMemberOut({
    this.campaignAccess,
    this.canOwn,
    this.characterName,
    this.characterSheetFilename,
    this.characterSheetUrl,
    this.displayName,
    this.guestCode,
    this.hasArt,
    this.hasSheet,
    this.hasToken,
    this.id,
    this.isGuest,
    this.isOwner,
    this.role,
    this.status,
    this.tokenEditable,
    this.userId = '',
    this.username = '',
  });

  factory CampaignMemberOut.fromJson(Map<String, Object?> json) => CampaignMemberOut(
    campaignAccess: readBool(json['campaign_access']),
    canOwn: readBool(json['can_own']),
    characterName: readString(json['character_name']),
    characterSheetFilename: readString(json['character_sheet_filename']),
    characterSheetUrl: readString(json['character_sheet_url']),
    displayName: readString(json['display_name']),
    guestCode: readString(json['guest_code']),
    hasArt: readBool(json['has_art']),
    hasSheet: readBool(json['has_sheet']),
    hasToken: readBool(json['has_token']),
    id: readString(json['id']),
    isGuest: readBool(json['is_guest']),
    isOwner: readBool(json['is_owner']),
    role: readString(json['role']),
    status: readString(json['status']),
    tokenEditable: readBool(json['token_editable']),
    userId: readString(json['user_id']) ?? '',
    username: readString(json['username']) ?? '',
  );

  final bool? campaignAccess;
  final bool? canOwn;
  final String? characterName;
  final String? characterSheetFilename;
  final String? characterSheetUrl;
  final String? displayName;
  final String? guestCode;
  final bool? hasArt;
  final bool? hasSheet;
  final bool? hasToken;
  final String? id;
  final bool? isGuest;
  final bool? isOwner;
  final String? role;
  final String? status;
  final bool? tokenEditable;
  final String userId;
  final String username;

  Map<String, Object?> toJson() => {
    'campaign_access': campaignAccess,
    'can_own': canOwn,
    'character_name': characterName,
    'character_sheet_filename': characterSheetFilename,
    'character_sheet_url': characterSheetUrl,
    'display_name': displayName,
    'guest_code': guestCode,
    'has_art': hasArt,
    'has_sheet': hasSheet,
    'has_token': hasToken,
    'id': id,
    'is_guest': isGuest,
    'is_owner': isOwner,
    'role': role,
    'status': status,
    'token_editable': tokenEditable,
    'user_id': userId,
    'username': username,
  };
}

/// A campaign as built by ``_helpers.serialize_campaign``.
///
/// ``invitation_status`` and ``resources`` are added by individual handlers
/// (``list_campaigns`` and ``get_campaign`` respectively) rather than by the
/// serializer, so both are Optional.
class CampaignOut {
  const CampaignOut({
    this.archivedAt,
    this.bannerFocusY = 50,
    this.createdAt = '',
    this.description,
    this.gmTitle,
    this.gms = const [],
    this.hasBanner = false,
    this.hasSchedule = false,
    this.id = '',
    this.invitationStatus,
    this.isArchived = false,
    this.isGmCampaign,
    this.labels = const [],
    this.lastAccessedAt,
    this.locked = false,
    this.members = const [],
    this.name = '',
    this.nextSession,
    this.ownerDisplayName = '',
    this.ownerHasCampaignAccess = false,
    this.ownerId = '',
    this.parentCampaignId,
    this.resourceGroupOrder = const [],
    this.resources,
    this.systemDisplayName = '',
    this.systemId,
    this.systemName,
    this.updatedAt = '',
    this.viewerCanManage = false,
    this.viewerIsGm = false,
    this.viewerIsOwner = false,
  });

  factory CampaignOut.fromJson(Map<String, Object?> json) => CampaignOut(
    archivedAt: readString(json['archived_at']),
    bannerFocusY: readInt(json['banner_focus_y']) ?? 50,
    createdAt: readString(json['created_at']) ?? '',
    description: readString(json['description']),
    gmTitle: readString(json['gm_title']),
    gms: readList(json['gms'], (e) => readObject(e, CampaignGmOut.fromJson)) ?? const [],
    hasBanner: readBool(json['has_banner']) ?? false,
    hasSchedule: readBool(json['has_schedule']) ?? false,
    id: readString(json['id']) ?? '',
    invitationStatus: readString(json['invitation_status']),
    isArchived: readBool(json['is_archived']) ?? false,
    isGmCampaign: readBool(json['is_gm_campaign']),
    labels: readList(json['labels'], (e) => readString(e)) ?? const [],
    lastAccessedAt: readString(json['last_accessed_at']),
    locked: readBool(json['locked']) ?? false,
    members:
        readList(json['members'], (e) => readObject(e, CampaignMemberOut.fromJson)) ?? const [],
    name: readString(json['name']) ?? '',
    nextSession: readString(json['next_session']),
    ownerDisplayName: readString(json['owner_display_name']) ?? '',
    ownerHasCampaignAccess: readBool(json['owner_has_campaign_access']) ?? false,
    ownerId: readString(json['owner_id']) ?? '',
    parentCampaignId: readString(json['parent_campaign_id']),
    resourceGroupOrder: readList(json['resource_group_order'], (e) => readString(e)) ?? const [],
    resources: readList(json['resources'], (e) => readObject(e, CampaignResourceRef.fromJson)),
    systemDisplayName: readString(json['system_display_name']) ?? '',
    systemId: readString(json['system_id']),
    systemName: readString(json['system_name']),
    updatedAt: readString(json['updated_at']) ?? '',
    viewerCanManage: readBool(json['viewer_can_manage']) ?? false,
    viewerIsGm: readBool(json['viewer_is_gm']) ?? false,
    viewerIsOwner: readBool(json['viewer_is_owner']) ?? false,
  );

  final String? archivedAt;
  final int bannerFocusY;
  final String createdAt;
  final String? description;
  final String? gmTitle;
  final List<CampaignGmOut> gms;
  final bool hasBanner;
  final bool hasSchedule;
  final String id;
  final String? invitationStatus;
  final bool isArchived;
  final bool? isGmCampaign;
  final List<String> labels;
  final String? lastAccessedAt;
  final bool locked;
  final List<CampaignMemberOut> members;
  final String name;
  final String? nextSession;
  final String ownerDisplayName;
  final bool ownerHasCampaignAccess;
  final String ownerId;
  final String? parentCampaignId;
  final List<String> resourceGroupOrder;
  final List<CampaignResourceRef>? resources;
  final String systemDisplayName;
  final String? systemId;
  final String? systemName;
  final String updatedAt;
  final bool viewerCanManage;
  final bool viewerIsGm;
  final bool viewerIsOwner;

  Map<String, Object?> toJson() => {
    'archived_at': archivedAt,
    'banner_focus_y': bannerFocusY,
    'created_at': createdAt,
    'description': description,
    'gm_title': gmTitle,
    'gms': gms.map((e) => e.toJson()).toList(),
    'has_banner': hasBanner,
    'has_schedule': hasSchedule,
    'id': id,
    'invitation_status': invitationStatus,
    'is_archived': isArchived,
    'is_gm_campaign': isGmCampaign,
    'labels': labels.map((e) => e).toList(),
    'last_accessed_at': lastAccessedAt,
    'locked': locked,
    'members': members.map((e) => e.toJson()).toList(),
    'name': name,
    'next_session': nextSession,
    'owner_display_name': ownerDisplayName,
    'owner_has_campaign_access': ownerHasCampaignAccess,
    'owner_id': ownerId,
    'parent_campaign_id': parentCampaignId,
    'resource_group_order': resourceGroupOrder.map((e) => e).toList(),
    'resources': resources?.map((e) => e.toJson()).toList(),
    'system_display_name': systemDisplayName,
    'system_id': systemId,
    'system_name': systemName,
    'updated_at': updatedAt,
    'viewer_can_manage': viewerCanManage,
    'viewer_is_gm': viewerIsGm,
    'viewer_is_owner': viewerIsOwner,
  };
}

class CampaignResourceInput {
  const CampaignResourceInput({
    this.resourceId = '',
    this.resourceType = '',
    this.sharedUserIds,
    this.visibility = 'gm',
  });

  factory CampaignResourceInput.fromJson(Map<String, Object?> json) => CampaignResourceInput(
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    visibility: readString(json['visibility']) ?? 'gm',
  );

  final String resourceId;
  final String resourceType;
  final List<String>? sharedUserIds;
  final String visibility;

  Map<String, Object?> toJson() => {
    'resource_id': resourceId,
    'resource_type': resourceType,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'visibility': visibility,
  };
}

/// The trimmed resource rows embedded in ``get_campaign``'s payload.
class CampaignResourceRef {
  const CampaignResourceRef({
    this.categoryId,
    this.id = '',
    this.resourceId = '',
    this.resourceType = '',
    this.visibility,
  });

  factory CampaignResourceRef.fromJson(Map<String, Object?> json) => CampaignResourceRef(
    categoryId: readString(json['category_id']),
    id: readString(json['id']) ?? '',
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    visibility: readString(json['visibility']),
  );

  final String? categoryId;
  final String id;
  final String resourceId;
  final String resourceType;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'category_id': categoryId,
    'id': id,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'visibility': visibility,
  };
}

class CampaignUpdate {
  const CampaignUpdate({
    this.description,
    this.gmTitle,
    this.labels,
    this.name,
    this.parentCampaignId,
    this.systemId,
    this.systemName,
  });

  factory CampaignUpdate.fromJson(Map<String, Object?> json) => CampaignUpdate(
    description: readString(json['description']),
    gmTitle: readString(json['gm_title']),
    labels: readList(json['labels'], (e) => readString(e)),
    name: readString(json['name']),
    parentCampaignId: readString(json['parent_campaign_id']),
    systemId: readString(json['system_id']),
    systemName: readString(json['system_name']),
  );

  final String? description;
  final String? gmTitle;
  final List<String>? labels;
  final String? name;
  final String? parentCampaignId;
  final String? systemId;
  final String? systemName;

  Map<String, Object?> toJson() => {
    'description': description,
    'gm_title': gmTitle,
    'labels': labels?.map((e) => e).toList(),
    'name': name,
    'parent_campaign_id': parentCampaignId,
    'system_id': systemId,
    'system_name': systemName,
  };
}

/// One catalog entry as the browser lists it.
class CatalogEntry {
  const CatalogEntry({
    this.contentType = '',
    this.data,
    this.display = '',
    this.entryId = '',
    this.name = '',
    this.ownerName = '',
    this.rowId,
    this.ruleset = false,
    this.rulesetId,
    this.rulesetName = '',
    this.source = '',
  });

  factory CatalogEntry.fromJson(Map<String, Object?> json) => CatalogEntry(
    contentType: readString(json['content_type']) ?? '',
    data: readMap(json['data'], (e) => e),
    display: readString(json['display']) ?? '',
    entryId: readString(json['entry_id']) ?? '',
    name: readString(json['name']) ?? '',
    ownerName: readString(json['owner_name']) ?? '',
    rowId: readString(json['row_id']),
    ruleset: readBool(json['ruleset']) ?? false,
    rulesetId: readString(json['ruleset_id']),
    rulesetName: readString(json['ruleset_name']) ?? '',
    source: readString(json['source']) ?? '',
  );

  final String contentType;
  final Map<String, Object?>? data;
  final String display;
  final String entryId;
  final String name;
  final String ownerName;
  final String? rowId;
  final bool ruleset;
  final String? rulesetId;
  final String rulesetName;
  final String source;

  Map<String, Object?> toJson() => {
    'content_type': contentType,
    'data': data,
    'display': display,
    'entry_id': entryId,
    'name': name,
    'owner_name': ownerName,
    'row_id': rowId,
    'ruleset': ruleset,
    'ruleset_id': rulesetId,
    'ruleset_name': rulesetName,
    'source': source,
  };
}

class CatalogResponse {
  const CatalogResponse({
    this.entries = const [],
    this.filtersAvailable,
    this.filtersWithoutParent,
    this.page = 0,
    this.pageSize = 0,
    this.total = 0,
  });

  factory CatalogResponse.fromJson(Map<String, Object?> json) => CatalogResponse(
    entries: readList(json['entries'], (e) => readObject(e, CatalogEntry.fromJson)) ?? const [],
    filtersAvailable: readMap(
      json['filters_available'],
      (e) => readList(e, (e) => readObject(e, FilterOption.fromJson)),
    ),
    filtersWithoutParent: readMap(json['filters_without_parent'], (e) => readBool(e)),
    page: readInt(json['page']) ?? 0,
    pageSize: readInt(json['page_size']) ?? 0,
    total: readInt(json['total']) ?? 0,
  );

  final List<CatalogEntry> entries;
  final Map<String, List<FilterOption>>? filtersAvailable;
  final Map<String, bool>? filtersWithoutParent;
  final int page;
  final int pageSize;
  final int total;

  Map<String, Object?> toJson() => {
    'entries': entries.map((e) => e.toJson()).toList(),
    'filters_available': filtersAvailable,
    'filters_without_parent': filtersWithoutParent,
    'page': page,
    'page_size': pageSize,
    'total': total,
  };
}

class CatalogueFolderOut {
  const CatalogueFolderOut({this.name = '', this.path = '', this.templates = const []});

  factory CatalogueFolderOut.fromJson(Map<String, Object?> json) => CatalogueFolderOut(
    name: readString(json['name']) ?? '',
    path: readString(json['path']) ?? '',
    templates:
        readList(json['templates'], (e) => readObject(e, CatalogueTemplateOut.fromJson)) ??
        const [],
  );

  final String name;
  final String path;
  final List<CatalogueTemplateOut> templates;

  Map<String, Object?> toJson() => {
    'name': name,
    'path': path,
    'templates': templates.map((e) => e.toJson()).toList(),
  };
}

/// One community template entry, from ``catalogue.build_tree``.
///
/// Every field is bounded/coalesced to a string by ``_clean_str`` there.
class CatalogueTemplateOut {
  const CatalogueTemplateOut({
    this.author = '',
    this.authorUrl = '',
    this.availableIn = const [],
    this.category = '',
    this.description = '',
    this.id = '',
    this.indexUrl,
    this.name = '',
    this.system = '',
    this.version = '',
  });

  factory CatalogueTemplateOut.fromJson(Map<String, Object?> json) => CatalogueTemplateOut(
    author: readString(json['author']) ?? '',
    authorUrl: readString(json['author_url']) ?? '',
    availableIn: readList(json['available_in'], (e) => readMap(e, (e) => e)) ?? const [],
    category: readString(json['category']) ?? '',
    description: readString(json['description']) ?? '',
    id: readString(json['id']) ?? '',
    indexUrl: readString(json['index_url']),
    name: readString(json['name']) ?? '',
    system: readString(json['system']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final String author;
  final String authorUrl;
  final List<Map<String, Object?>> availableIn;
  final String category;
  final String description;
  final String id;
  final String? indexUrl;
  final String name;
  final String system;
  final String version;

  Map<String, Object?> toJson() => {
    'author': author,
    'author_url': authorUrl,
    'available_in': availableIn.map((e) => e).toList(),
    'category': category,
    'description': description,
    'id': id,
    'index_url': indexUrl,
    'name': name,
    'system': system,
    'version': version,
  };
}

class CategoryCreate {
  const CategoryCreate({this.icon, this.iconColor, this.kind = '', this.name = ''});

  factory CategoryCreate.fromJson(Map<String, Object?> json) => CategoryCreate(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    kind: readString(json['kind']) ?? '',
    name: readString(json['name']) ?? '',
  );

  final String? icon;
  final String? iconColor;
  final String kind;
  final String name;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'kind': kind,
    'name': name,
  };
}

class CategoryReorder {
  const CategoryReorder({this.orderedIds = const []});

  factory CategoryReorder.fromJson(Map<String, Object?> json) =>
      CategoryReorder(orderedIds: readList(json['ordered_ids'], (e) => readString(e)) ?? const []);

  final List<String> orderedIds;

  Map<String, Object?> toJson() => {'ordered_ids': orderedIds.map((e) => e).toList()};
}

class CategoryUpdate {
  const CategoryUpdate({this.icon, this.iconColor, this.name});

  factory CategoryUpdate.fromJson(Map<String, Object?> json) => CategoryUpdate(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    name: readString(json['name']),
  );

  final String? icon;
  final String? iconColor;
  final String? name;

  Map<String, Object?> toJson() => {'icon': icon, 'icon_color': iconColor, 'name': name};
}

class ChangelogEntry {
  const ChangelogEntry({this.changes = const [], this.version = ''});

  factory ChangelogEntry.fromJson(Map<String, Object?> json) => ChangelogEntry(
    changes: readList(json['changes'], (e) => readString(e)) ?? const [],
    version: readString(json['version']) ?? '',
  );

  final List<String> changes;
  final String version;

  Map<String, Object?> toJson() => {'changes': changes.map((e) => e).toList(), 'version': version};
}

class CharacterCreate {
  const CharacterCreate({this.campaignId, this.data, this.name = '', this.schemaRef = ''});

  factory CharacterCreate.fromJson(Map<String, Object?> json) => CharacterCreate(
    campaignId: readString(json['campaign_id']),
    data: readMap(json['data'], (e) => e),
    name: readString(json['name']) ?? '',
    schemaRef: readString(json['schema_ref']) ?? '',
  );

  final String? campaignId;
  final Map<String, Object?>? data;
  final String name;
  final String schemaRef;

  Map<String, Object?> toJson() => {
    'campaign_id': campaignId,
    'data': data,
    'name': name,
    'schema_ref': schemaRef,
  };
}

class CharacterDeletedResponse {
  const CharacterDeletedResponse({this.deleted = true, this.id = ''});

  factory CharacterDeletedResponse.fromJson(Map<String, Object?> json) => CharacterDeletedResponse(
    deleted: readBool(json['deleted']) ?? true,
    id: readString(json['id']) ?? '',
  );

  final bool deleted;
  final String id;

  Map<String, Object?> toJson() => {'deleted': deleted, 'id': id};
}

/// A character with its values, derived values, and any validator results.
class CharacterDetail {
  const CharacterDetail({
    this.campaignHasGm = false,
    this.campaignId,
    this.campaignName,
    this.computed,
    this.createdAt,
    this.data,
    this.editable = true,
    this.entries,
    this.gmCanEdit = false,
    this.id = '',
    this.name = '',
    this.owned = true,
    this.ownerName = '',
    this.portraitCrop,
    this.portraitPath,
    this.portraitVersion,
    this.schemaMissing = false,
    this.schemaName = '',
    this.schemaRef = '',
    this.schemaVersion = '',
    this.status = 'active',
    this.system = '',
    this.transferCandidates,
    this.updatedAt,
    this.userId = '',
    this.validators,
  });

  factory CharacterDetail.fromJson(Map<String, Object?> json) => CharacterDetail(
    campaignHasGm: readBool(json['campaign_has_gm']) ?? false,
    campaignId: readString(json['campaign_id']),
    campaignName: readString(json['campaign_name']),
    computed: readMap(json['computed'], (e) => e),
    createdAt: readString(json['created_at']),
    data: readMap(json['data'], (e) => e),
    editable: readBool(json['editable']) ?? true,
    entries: readMap(json['entries'], (e) => e),
    gmCanEdit: readBool(json['gm_can_edit']) ?? false,
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    owned: readBool(json['owned']) ?? true,
    ownerName: readString(json['owner_name']) ?? '',
    portraitCrop: readObject(json['portrait_crop'], PortraitCrop.fromJson),
    portraitPath: readString(json['portrait_path']),
    portraitVersion: readInt(json['portrait_version']),
    schemaMissing: readBool(json['schema_missing']) ?? false,
    schemaName: readString(json['schema_name']) ?? '',
    schemaRef: readString(json['schema_ref']) ?? '',
    schemaVersion: readString(json['schema_version']) ?? '',
    status: readString(json['status']) ?? 'active',
    system: readString(json['system']) ?? '',
    transferCandidates: readList(
      json['transfer_candidates'],
      (e) => readObject(e, TransferCandidate.fromJson),
    ),
    updatedAt: readString(json['updated_at']),
    userId: readString(json['user_id']) ?? '',
    validators: readList(json['validators'], (e) => readObject(e, ValidatorResult.fromJson)),
  );

  final bool campaignHasGm;
  final String? campaignId;
  final String? campaignName;
  final Map<String, Object?>? computed;
  final String? createdAt;
  final Map<String, Object?>? data;
  final bool editable;
  final Map<String, Object?>? entries;
  final bool gmCanEdit;
  final String id;
  final String name;
  final bool owned;
  final String ownerName;
  final PortraitCrop? portraitCrop;
  final String? portraitPath;
  final int? portraitVersion;
  final bool schemaMissing;
  final String schemaName;
  final String schemaRef;
  final String schemaVersion;
  final String status;
  final String system;
  final List<TransferCandidate>? transferCandidates;
  final String? updatedAt;
  final String userId;
  final List<ValidatorResult>? validators;

  Map<String, Object?> toJson() => {
    'campaign_has_gm': campaignHasGm,
    'campaign_id': campaignId,
    'campaign_name': campaignName,
    'computed': computed,
    'created_at': createdAt,
    'data': data,
    'editable': editable,
    'entries': entries,
    'gm_can_edit': gmCanEdit,
    'id': id,
    'name': name,
    'owned': owned,
    'owner_name': ownerName,
    'portrait_crop': portraitCrop?.toJson(),
    'portrait_path': portraitPath,
    'portrait_version': portraitVersion,
    'schema_missing': schemaMissing,
    'schema_name': schemaName,
    'schema_ref': schemaRef,
    'schema_version': schemaVersion,
    'status': status,
    'system': system,
    'transfer_candidates': transferCandidates?.map((e) => e.toJson()).toList(),
    'updated_at': updatedAt,
    'user_id': userId,
    'validators': validators?.map((e) => e.toJson()).toList(),
  };
}

class CharacterImport {
  const CharacterImport({this.importEntries = true, this.payload = const {}});

  factory CharacterImport.fromJson(Map<String, Object?> json) => CharacterImport(
    importEntries: readBool(json['import_entries']) ?? true,
    payload: readMap(json['payload'], (e) => e) ?? const {},
  );

  final bool importEntries;
  final Map<String, Object?> payload;

  Map<String, Object?> toJson() => {'import_entries': importEntries, 'payload': payload};
}

class CharacterListResponse {
  const CharacterListResponse({this.characters = const []});

  factory CharacterListResponse.fromJson(Map<String, Object?> json) => CharacterListResponse(
    characters:
        readList(json['characters'], (e) => readObject(e, CharacterSummary.fromJson)) ?? const [],
  );

  final List<CharacterSummary> characters;

  Map<String, Object?> toJson() => {'characters': characters.map((e) => e.toJson()).toList()};
}

/// One character, without its data — enough for the list view.
class CharacterSummary {
  const CharacterSummary({
    this.campaignHasGm = false,
    this.campaignId,
    this.campaignName,
    this.createdAt,
    this.editable = true,
    this.gmCanEdit = false,
    this.id = '',
    this.name = '',
    this.owned = true,
    this.ownerName = '',
    this.portraitCrop,
    this.portraitPath,
    this.portraitVersion,
    this.schemaMissing = false,
    this.schemaName = '',
    this.schemaRef = '',
    this.schemaVersion = '',
    this.status = 'active',
    this.system = '',
    this.updatedAt,
    this.userId = '',
  });

  factory CharacterSummary.fromJson(Map<String, Object?> json) => CharacterSummary(
    campaignHasGm: readBool(json['campaign_has_gm']) ?? false,
    campaignId: readString(json['campaign_id']),
    campaignName: readString(json['campaign_name']),
    createdAt: readString(json['created_at']),
    editable: readBool(json['editable']) ?? true,
    gmCanEdit: readBool(json['gm_can_edit']) ?? false,
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    owned: readBool(json['owned']) ?? true,
    ownerName: readString(json['owner_name']) ?? '',
    portraitCrop: readObject(json['portrait_crop'], PortraitCrop.fromJson),
    portraitPath: readString(json['portrait_path']),
    portraitVersion: readInt(json['portrait_version']),
    schemaMissing: readBool(json['schema_missing']) ?? false,
    schemaName: readString(json['schema_name']) ?? '',
    schemaRef: readString(json['schema_ref']) ?? '',
    schemaVersion: readString(json['schema_version']) ?? '',
    status: readString(json['status']) ?? 'active',
    system: readString(json['system']) ?? '',
    updatedAt: readString(json['updated_at']),
    userId: readString(json['user_id']) ?? '',
  );

  final bool campaignHasGm;
  final String? campaignId;
  final String? campaignName;
  final String? createdAt;
  final bool editable;
  final bool gmCanEdit;
  final String id;
  final String name;
  final bool owned;
  final String ownerName;
  final PortraitCrop? portraitCrop;
  final String? portraitPath;
  final int? portraitVersion;
  final bool schemaMissing;
  final String schemaName;
  final String schemaRef;
  final String schemaVersion;
  final String status;
  final String system;
  final String? updatedAt;
  final String userId;

  Map<String, Object?> toJson() => {
    'campaign_has_gm': campaignHasGm,
    'campaign_id': campaignId,
    'campaign_name': campaignName,
    'created_at': createdAt,
    'editable': editable,
    'gm_can_edit': gmCanEdit,
    'id': id,
    'name': name,
    'owned': owned,
    'owner_name': ownerName,
    'portrait_crop': portraitCrop?.toJson(),
    'portrait_path': portraitPath,
    'portrait_version': portraitVersion,
    'schema_missing': schemaMissing,
    'schema_name': schemaName,
    'schema_ref': schemaRef,
    'schema_version': schemaVersion,
    'status': status,
    'system': system,
    'updated_at': updatedAt,
    'user_id': userId,
  };
}

/// Who to hand a character to: a player who has joined its campaign.
class CharacterTransfer {
  const CharacterTransfer({this.userId = ''});

  factory CharacterTransfer.fromJson(Map<String, Object?> json) =>
      CharacterTransfer(userId: readString(json['user_id']) ?? '');

  final String userId;

  Map<String, Object?> toJson() => {'user_id': userId};
}

class CharacterUpdate {
  const CharacterUpdate({
    this.campaignId,
    this.data,
    this.gmCanEdit,
    this.name,
    this.portraitCrop,
    this.status,
    this.unset,
  });

  factory CharacterUpdate.fromJson(Map<String, Object?> json) => CharacterUpdate(
    campaignId: readString(json['campaign_id']),
    data: readMap(json['data'], (e) => e),
    gmCanEdit: readBool(json['gm_can_edit']),
    name: readString(json['name']),
    portraitCrop: readObject(json['portrait_crop'], PortraitCrop.fromJson),
    status: readString(json['status']),
    unset: readList(json['unset'], (e) => readString(e)),
  );

  final String? campaignId;
  final Map<String, Object?>? data;
  final bool? gmCanEdit;
  final String? name;
  final PortraitCrop? portraitCrop;
  final String? status;
  final List<String>? unset;

  Map<String, Object?> toJson() => {
    'campaign_id': campaignId,
    'data': data,
    'gm_can_edit': gmCanEdit,
    'name': name,
    'portrait_crop': portraitCrop?.toJson(),
    'status': status,
    'unset': unset?.map((e) => e).toList(),
  };
}

/// Per-collection counts of DB rows removed for missing files.
class CleanupCounts {
  const CleanupCounts({
    this.audio = 0,
    this.books = 0,
    this.maps = 0,
    this.models = 0,
    this.systems = 0,
    this.tokens = 0,
  });

  factory CleanupCounts.fromJson(Map<String, Object?> json) => CleanupCounts(
    audio: readInt(json['audio']) ?? 0,
    books: readInt(json['books']) ?? 0,
    maps: readInt(json['maps']) ?? 0,
    models: readInt(json['models']) ?? 0,
    systems: readInt(json['systems']) ?? 0,
    tokens: readInt(json['tokens']) ?? 0,
  );

  final int audio;
  final int books;
  final int maps;
  final int models;
  final int systems;
  final int tokens;

  Map<String, Object?> toJson() => {
    'audio': audio,
    'books': books,
    'maps': maps,
    'models': models,
    'systems': systems,
    'tokens': tokens,
  };
}

/// What a cleanup would remove, worked out without removing anything.
class CleanupPreviewResponse {
  const CleanupPreviewResponse({
    this.libraryUnavailable = false,
    this.missing = const CollectionCounts(),
    this.total = const CollectionCounts(),
  });

  factory CleanupPreviewResponse.fromJson(Map<String, Object?> json) => CleanupPreviewResponse(
    libraryUnavailable: readBool(json['library_unavailable']) ?? false,
    missing: readObject(json['missing'], CollectionCounts.fromJson) ?? const CollectionCounts(),
    total: readObject(json['total'], CollectionCounts.fromJson) ?? const CollectionCounts(),
  );

  final bool libraryUnavailable;
  final CollectionCounts missing;
  final CollectionCounts total;

  Map<String, Object?> toJson() => {
    'library_unavailable': libraryUnavailable,
    'missing': missing.toJson(),
    'total': total.toJson(),
  };
}

class CleanupResponse {
  const CleanupResponse({this.removed = const CleanupCounts()});

  factory CleanupResponse.fromJson(Map<String, Object?> json) => CleanupResponse(
    removed: readObject(json['removed'], CleanupCounts.fromJson) ?? const CleanupCounts(),
  );

  final CleanupCounts removed;

  Map<String, Object?> toJson() => {'removed': removed.toJson()};
}

class CodexAccount {
  const CodexAccount({this.name = '', this.role = ''});

  factory CodexAccount.fromJson(Map<String, Object?> json) =>
      CodexAccount(name: readString(json['name']) ?? '', role: readString(json['role']) ?? '');

  final String name;
  final String role;

  Map<String, Object?> toJson() => {'name': name, 'role': role};
}

class CodexAttributionSource {
  const CodexAttributionSource({this.id = '', this.name = '', this.url = ''});

  factory CodexAttributionSource.fromJson(Map<String, Object?> json) => CodexAttributionSource(
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    url: readString(json['url']) ?? '',
  );

  final String id;
  final String name;
  final String url;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'url': url};
}

class CodexCollectionCounts {
  const CodexCollectionCounts({this.books = 0, this.systems = 0});

  factory CodexCollectionCounts.fromJson(Map<String, Object?> json) => CodexCollectionCounts(
    books: readInt(json['books']) ?? 0,
    systems: readInt(json['systems']) ?? 0,
  );

  final int books;
  final int systems;

  Map<String, Object?> toJson() => {'books': books, 'systems': systems};
}

class CodexCollectionSyncResponse {
  const CodexCollectionSyncResponse({
    this.books = 0,
    this.sent = const CodexCollectionCounts(),
    this.systems = 0,
    this.unknown = const CodexCollectionUnknown(),
  });

  factory CodexCollectionSyncResponse.fromJson(
    Map<String, Object?> json,
  ) => CodexCollectionSyncResponse(
    books: readInt(json['books']) ?? 0,
    sent: readObject(json['sent'], CodexCollectionCounts.fromJson) ?? const CodexCollectionCounts(),
    systems: readInt(json['systems']) ?? 0,
    unknown:
        readObject(json['unknown'], CodexCollectionUnknown.fromJson) ??
        const CodexCollectionUnknown(),
  );

  final int books;
  final CodexCollectionCounts sent;
  final int systems;
  final CodexCollectionUnknown unknown;

  Map<String, Object?> toJson() => {
    'books': books,
    'sent': sent.toJson(),
    'systems': systems,
    'unknown': unknown.toJson(),
  };
}

class CodexCollectionUnknown {
  const CodexCollectionUnknown({this.books = const [], this.systems = const []});

  factory CodexCollectionUnknown.fromJson(Map<String, Object?> json) => CodexCollectionUnknown(
    books: readList(json['books'], (e) => readString(e)) ?? const [],
    systems: readList(json['systems'], (e) => readString(e)) ?? const [],
  );

  final List<String> books;
  final List<String> systems;

  Map<String, Object?> toJson() => {
    'books': books.map((e) => e).toList(),
    'systems': systems.map((e) => e).toList(),
  };
}

class CodexCompareCover {
  const CodexCompareCover({this.local = false, this.remoteUrl, this.status = ''});

  factory CodexCompareCover.fromJson(Map<String, Object?> json) => CodexCompareCover(
    local: readBool(json['local']) ?? false,
    remoteUrl: readString(json['remote_url']),
    status: readString(json['status']) ?? '',
  );

  final bool local;
  final String? remoteUrl;
  final String status;

  Map<String, Object?> toJson() => {'local': local, 'remote_url': remoteUrl, 'status': status};
}

class CodexCompareField {
  const CodexCompareField({this.field = '', this.local, this.remote, this.status = ''});

  factory CodexCompareField.fromJson(Map<String, Object?> json) => CodexCompareField(
    field: readString(json['field']) ?? '',
    local: json['local'],
    remote: json['remote'],
    status: readString(json['status']) ?? '',
  );

  final String field;
  final Object? local;
  final Object? remote;
  final String status;

  Map<String, Object?> toJson() => {
    'field': field,
    'local': local,
    'remote': remote,
    'status': status,
  };
}

class CodexCompareResponse {
  const CodexCompareResponse({
    this.attributionSources = const [],
    this.attributions = const [],
    this.codexId,
    this.codexUrl,
    this.cover = const CodexCompareCover(),
    this.fields = const [],
    this.linked = false,
    this.revision,
    this.system,
  });

  factory CodexCompareResponse.fromJson(Map<String, Object?> json) => CodexCompareResponse(
    attributionSources:
        readList(
          json['attribution_sources'],
          (e) => readObject(e, CodexAttributionSource.fromJson),
        ) ??
        const [],
    attributions: readList(json['attributions'], (e) => readMap(e, (e) => e)) ?? const [],
    codexId: readString(json['codex_id']),
    codexUrl: readString(json['codex_url']),
    cover: readObject(json['cover'], CodexCompareCover.fromJson) ?? const CodexCompareCover(),
    fields: readList(json['fields'], (e) => readObject(e, CodexCompareField.fromJson)) ?? const [],
    linked: readBool(json['linked']) ?? false,
    revision: readInt(json['revision']),
    system: readObject(json['system'], CodexCompareSystem.fromJson),
  );

  final List<CodexAttributionSource> attributionSources;
  final List<Map<String, Object?>> attributions;
  final String? codexId;
  final String? codexUrl;
  final CodexCompareCover cover;
  final List<CodexCompareField> fields;
  final bool linked;
  final int? revision;
  final CodexCompareSystem? system;

  Map<String, Object?> toJson() => {
    'attribution_sources': attributionSources.map((e) => e.toJson()).toList(),
    'attributions': attributions.map((e) => e).toList(),
    'codex_id': codexId,
    'codex_url': codexUrl,
    'cover': cover.toJson(),
    'fields': fields.map((e) => e.toJson()).toList(),
    'linked': linked,
    'revision': revision,
    'system': system?.toJson(),
  };
}

/// A new book's game system, and the Grimoire Codex DB systems it might be.
class CodexCompareSystem {
  const CodexCompareSystem({
    this.candidates = const [],
    this.codexId,
    this.id = '',
    this.name = '',
  });

  factory CodexCompareSystem.fromJson(Map<String, Object?> json) => CodexCompareSystem(
    candidates:
        readList(json['candidates'], (e) => readObject(e, CodexSystemCandidate.fromJson)) ??
        const [],
    codexId: readString(json['codex_id']),
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
  );

  final List<CodexSystemCandidate> candidates;
  final String? codexId;
  final String id;
  final String name;

  Map<String, Object?> toJson() => {
    'candidates': candidates.map((e) => e.toJson()).toList(),
    'codex_id': codexId,
    'id': id,
    'name': name,
  };
}

class CodexSettingsResponse {
  const CodexSettingsResponse({
    this.locked = const [],
    this.sendHashes = false,
    this.syncCollection = false,
    this.url = '',
  });

  factory CodexSettingsResponse.fromJson(Map<String, Object?> json) => CodexSettingsResponse(
    locked: readList(json['locked'], (e) => readString(e)) ?? const [],
    sendHashes: readBool(json['send_hashes']) ?? false,
    syncCollection: readBool(json['sync_collection']) ?? false,
    url: readString(json['url']) ?? '',
  );

  final List<String> locked;
  final bool sendHashes;
  final bool syncCollection;
  final String url;

  Map<String, Object?> toJson() => {
    'locked': locked.map((e) => e).toList(),
    'send_hashes': sendHashes,
    'sync_collection': syncCollection,
    'url': url,
  };
}

class CodexSettingsUpdate {
  const CodexSettingsUpdate({this.sendHashes, this.syncCollection, this.url});

  factory CodexSettingsUpdate.fromJson(Map<String, Object?> json) => CodexSettingsUpdate(
    sendHashes: readBool(json['send_hashes']),
    syncCollection: readBool(json['sync_collection']),
    url: readString(json['url']),
  );

  final bool? sendHashes;
  final bool? syncCollection;
  final String? url;

  Map<String, Object?> toJson() => {
    'send_hashes': sendHashes,
    'sync_collection': syncCollection,
    'url': url,
  };
}

class CodexStatus {
  const CodexStatus({this.enabled = false, this.url = ''});

  factory CodexStatus.fromJson(Map<String, Object?> json) =>
      CodexStatus(enabled: readBool(json['enabled']) ?? false, url: readString(json['url']) ?? '');

  final bool enabled;
  final String url;

  Map<String, Object?> toJson() => {'enabled': enabled, 'url': url};
}

class CodexSubmitResponse {
  const CodexSubmitResponse({
    this.codexId,
    this.editUrl = '',
    this.linked = false,
    this.status = '',
    this.system,
  });

  factory CodexSubmitResponse.fromJson(Map<String, Object?> json) => CodexSubmitResponse(
    codexId: readString(json['codex_id']),
    editUrl: readString(json['edit_url']) ?? '',
    linked: readBool(json['linked']) ?? false,
    status: readString(json['status']) ?? '',
    system: readObject(json['system'], CodexSubmitResult.fromJson),
  );

  final String? codexId;
  final String editUrl;
  final bool linked;
  final String status;
  final CodexSubmitResult? system;

  Map<String, Object?> toJson() => {
    'codex_id': codexId,
    'edit_url': editUrl,
    'linked': linked,
    'status': status,
    'system': system?.toJson(),
  };
}

class CodexSubmitResult {
  const CodexSubmitResult({this.codexId, this.editUrl = '', this.linked = false, this.status = ''});

  factory CodexSubmitResult.fromJson(Map<String, Object?> json) => CodexSubmitResult(
    codexId: readString(json['codex_id']),
    editUrl: readString(json['edit_url']) ?? '',
    linked: readBool(json['linked']) ?? false,
    status: readString(json['status']) ?? '',
  );

  final String? codexId;
  final String editUrl;
  final bool linked;
  final String status;

  Map<String, Object?> toJson() => {
    'codex_id': codexId,
    'edit_url': editUrl,
    'linked': linked,
    'status': status,
  };
}

class CodexSystemCandidate {
  const CodexSystemCandidate({this.codexId = '', this.label = '', this.name = '', this.url = ''});

  factory CodexSystemCandidate.fromJson(Map<String, Object?> json) => CodexSystemCandidate(
    codexId: readString(json['codex_id']) ?? '',
    label: readString(json['label']) ?? '',
    name: readString(json['name']) ?? '',
    url: readString(json['url']) ?? '',
  );

  final String codexId;
  final String label;
  final String name;
  final String url;

  Map<String, Object?> toJson() => {'codex_id': codexId, 'label': label, 'name': name, 'url': url};
}

class CodexTestResponse {
  const CodexTestResponse({this.account, this.ok = false, this.url = ''});

  factory CodexTestResponse.fromJson(Map<String, Object?> json) => CodexTestResponse(
    account: readObject(json['account'], CodexAccount.fromJson),
    ok: readBool(json['ok']) ?? false,
    url: readString(json['url']) ?? '',
  );

  final CodexAccount? account;
  final bool ok;
  final String url;

  Map<String, Object?> toJson() => {'account': account?.toJson(), 'ok': ok, 'url': url};
}

/// A count per library collection.
class CollectionCounts {
  const CollectionCounts({
    this.audio = 0,
    this.books = 0,
    this.maps = 0,
    this.models = 0,
    this.tokens = 0,
  });

  factory CollectionCounts.fromJson(Map<String, Object?> json) => CollectionCounts(
    audio: readInt(json['audio']) ?? 0,
    books: readInt(json['books']) ?? 0,
    maps: readInt(json['maps']) ?? 0,
    models: readInt(json['models']) ?? 0,
    tokens: readInt(json['tokens']) ?? 0,
  );

  final int audio;
  final int books;
  final int maps;
  final int models;
  final int tokens;

  Map<String, Object?> toJson() => {
    'audio': audio,
    'books': books,
    'maps': maps,
    'models': models,
    'tokens': tokens,
  };
}

class CompareDifference {
  const CompareDifference({this.field = '', this.same = false, this.values = const []});

  factory CompareDifference.fromJson(Map<String, Object?> json) => CompareDifference(
    field: readString(json['field']) ?? '',
    same: readBool(json['same']) ?? false,
    values: readNullableList(json['values'], (e) => readString(e)) ?? const [],
  );

  final String field;
  final bool same;
  final List<String?> values;

  Map<String, Object?> toJson() => {
    'field': field,
    'same': same,
    'values': values.map((e) => e).toList(),
  };
}

/// One side of a side-by-side comparison.
class CompareItem {
  const CompareItem({
    this.contentHash,
    this.createdAt,
    this.description,
    this.fileSize = 0,
    this.filename = '',
    this.gameSystemId,
    this.gameSystemName,
    this.hasThumbnail = false,
    this.id = '',
    this.isMissing = false,
    this.mimeType,
    this.pageCount,
    this.referenceCounts = const {},
    this.relativePath = '',
    this.suggestedKind = '',
    this.suggestedLabel = '',
    this.tags = const [],
    this.title,
    this.variantKind = '',
    this.variantLabel = '',
    this.variantMain,
    this.variantParentId,
    this.variants = const [],
  });

  factory CompareItem.fromJson(Map<String, Object?> json) => CompareItem(
    contentHash: readString(json['content_hash']),
    createdAt: readString(json['created_at']),
    description: readString(json['description']),
    fileSize: readInt(json['file_size']) ?? 0,
    filename: readString(json['filename']) ?? '',
    gameSystemId: readString(json['game_system_id']),
    gameSystemName: readString(json['game_system_name']),
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    isMissing: readBool(json['is_missing']) ?? false,
    mimeType: readString(json['mime_type']),
    pageCount: readInt(json['page_count']),
    referenceCounts: readMap(json['reference_counts'], (e) => readInt(e)) ?? const {},
    relativePath: readString(json['relative_path']) ?? '',
    suggestedKind: readString(json['suggested_kind']) ?? '',
    suggestedLabel: readString(json['suggested_label']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']),
    variantKind: readString(json['variant_kind']) ?? '',
    variantLabel: readString(json['variant_label']) ?? '',
    variantMain: readObject(json['variant_main'], VariantMain.fromJson),
    variantParentId: readString(json['variant_parent_id']),
    variants: readList(json['variants'], (e) => readObject(e, VariantEntry.fromJson)) ?? const [],
  );

  final String? contentHash;
  final String? createdAt;
  final String? description;
  final int fileSize;
  final String filename;
  final String? gameSystemId;
  final String? gameSystemName;
  final bool hasThumbnail;
  final String id;
  final bool isMissing;
  final String? mimeType;
  final int? pageCount;
  final Map<String, int> referenceCounts;
  final String relativePath;
  final String suggestedKind;
  final String suggestedLabel;
  final List<String> tags;
  final String? title;
  final String variantKind;
  final String variantLabel;
  final VariantMain? variantMain;
  final String? variantParentId;
  final List<VariantEntry> variants;

  Map<String, Object?> toJson() => {
    'content_hash': contentHash,
    'created_at': createdAt,
    'description': description,
    'file_size': fileSize,
    'filename': filename,
    'game_system_id': gameSystemId,
    'game_system_name': gameSystemName,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_missing': isMissing,
    'mime_type': mimeType,
    'page_count': pageCount,
    'reference_counts': referenceCounts,
    'relative_path': relativePath,
    'suggested_kind': suggestedKind,
    'suggested_label': suggestedLabel,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'variant_kind': variantKind,
    'variant_label': variantLabel,
    'variant_main': variantMain?.toJson(),
    'variant_parent_id': variantParentId,
    'variants': variants.map((e) => e.toJson()).toList(),
  };
}

class CompareResult {
  const CompareResult({
    this.differences = const [],
    this.items = const [],
    this.mergeableFields = const [],
    this.pageCountMin = 0,
    this.resourceType = '',
    this.suggestedParentId,
  });

  factory CompareResult.fromJson(Map<String, Object?> json) => CompareResult(
    differences:
        readList(json['differences'], (e) => readObject(e, CompareDifference.fromJson)) ?? const [],
    items: readList(json['items'], (e) => readObject(e, CompareItem.fromJson)) ?? const [],
    mergeableFields: readList(json['mergeable_fields'], (e) => readString(e)) ?? const [],
    pageCountMin: readInt(json['page_count_min']) ?? 0,
    resourceType: readString(json['resource_type']) ?? '',
    suggestedParentId: readString(json['suggested_parent_id']),
  );

  final List<CompareDifference> differences;
  final List<CompareItem> items;
  final List<String> mergeableFields;
  final int pageCountMin;
  final String resourceType;
  final String? suggestedParentId;

  Map<String, Object?> toJson() => {
    'differences': differences.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e.toJson()).toList(),
    'mergeable_fields': mergeableFields.map((e) => e).toList(),
    'page_count_min': pageCountMin,
    'resource_type': resourceType,
    'suggested_parent_id': suggestedParentId,
  };
}

class CompendiumBrowseResponse {
  const CompendiumBrowseResponse({
    this.contentType = const CompendiumType(),
    this.entries = const [],
    this.filtersAvailable,
    this.filtersWithoutParent,
    this.page = 0,
    this.pageSize = 0,
    this.total = 0,
  });

  factory CompendiumBrowseResponse.fromJson(Map<String, Object?> json) => CompendiumBrowseResponse(
    contentType:
        readObject(json['content_type'], CompendiumType.fromJson) ?? const CompendiumType(),
    entries: readList(json['entries'], (e) => readObject(e, CompendiumEntry.fromJson)) ?? const [],
    filtersAvailable: readMap(
      json['filters_available'],
      (e) => readList(e, (e) => readObject(e, FilterOption.fromJson)),
    ),
    filtersWithoutParent: readMap(json['filters_without_parent'], (e) => readBool(e)),
    page: readInt(json['page']) ?? 0,
    pageSize: readInt(json['page_size']) ?? 0,
    total: readInt(json['total']) ?? 0,
  );

  final CompendiumType contentType;
  final List<CompendiumEntry> entries;
  final Map<String, List<FilterOption>>? filtersAvailable;
  final Map<String, bool>? filtersWithoutParent;
  final int page;
  final int pageSize;
  final int total;

  Map<String, Object?> toJson() => {
    'content_type': contentType.toJson(),
    'entries': entries.map((e) => e.toJson()).toList(),
    'filters_available': filtersAvailable,
    'filters_without_parent': filtersWithoutParent,
    'page': page,
    'page_size': pageSize,
    'total': total,
  };
}

/// A credit an entry must be shown under, from the pack or ruleset ``name``.
class CompendiumCredit {
  const CompendiumCredit({
    this.attribution = '',
    this.license = '',
    this.licenseUrl = '',
    this.name = '',
  });

  factory CompendiumCredit.fromJson(Map<String, Object?> json) => CompendiumCredit(
    attribution: readString(json['attribution']) ?? '',
    license: readString(json['license']) ?? '',
    licenseUrl: readString(json['license_url']) ?? '',
    name: readString(json['name']) ?? '',
  );

  final String attribution;
  final String license;
  final String licenseUrl;
  final String name;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'license': license,
    'license_url': licenseUrl,
    'name': name,
  };
}

/// One compendium entry, from a pack or a ruleset.
class CompendiumEntry {
  const CompendiumEntry({
    this.contentType = '',
    this.data,
    this.display = '',
    this.entryId = '',
    this.name = '',
    this.origin = '',
    this.ownerName = '',
    this.rowId,
    this.ruleset = false,
    this.rulesetId,
    this.rulesetName = '',
    this.schemaId = '',
    this.source = '',
  });

  factory CompendiumEntry.fromJson(Map<String, Object?> json) => CompendiumEntry(
    contentType: readString(json['content_type']) ?? '',
    data: readMap(json['data'], (e) => e),
    display: readString(json['display']) ?? '',
    entryId: readString(json['entry_id']) ?? '',
    name: readString(json['name']) ?? '',
    origin: readString(json['origin']) ?? '',
    ownerName: readString(json['owner_name']) ?? '',
    rowId: readString(json['row_id']),
    ruleset: readBool(json['ruleset']) ?? false,
    rulesetId: readString(json['ruleset_id']),
    rulesetName: readString(json['ruleset_name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    source: readString(json['source']) ?? '',
  );

  final String contentType;
  final Map<String, Object?>? data;
  final String display;
  final String entryId;
  final String name;
  final String origin;
  final String ownerName;
  final String? rowId;
  final bool ruleset;
  final String? rulesetId;
  final String rulesetName;
  final String schemaId;
  final String source;

  Map<String, Object?> toJson() => {
    'content_type': contentType,
    'data': data,
    'display': display,
    'entry_id': entryId,
    'name': name,
    'origin': origin,
    'owner_name': ownerName,
    'row_id': rowId,
    'ruleset': ruleset,
    'ruleset_id': rulesetId,
    'ruleset_name': rulesetName,
    'schema_id': schemaId,
    'source': source,
  };
}

/// An entry with the definition it renders by and the credits it needs.
class CompendiumEntryDetail {
  const CompendiumEntryDetail({
    this.contentType = '',
    this.credits,
    this.data,
    this.display = '',
    this.entryId = '',
    this.name = '',
    this.origin = '',
    this.ownerName = '',
    this.rowId,
    this.ruleset = false,
    this.rulesetId,
    this.rulesetName = '',
    this.schemaId = '',
    this.source = '',
    this.typeDefinition = const CompendiumType(),
  });

  factory CompendiumEntryDetail.fromJson(Map<String, Object?> json) => CompendiumEntryDetail(
    contentType: readString(json['content_type']) ?? '',
    credits: readList(json['credits'], (e) => readObject(e, CompendiumCredit.fromJson)),
    data: readMap(json['data'], (e) => e),
    display: readString(json['display']) ?? '',
    entryId: readString(json['entry_id']) ?? '',
    name: readString(json['name']) ?? '',
    origin: readString(json['origin']) ?? '',
    ownerName: readString(json['owner_name']) ?? '',
    rowId: readString(json['row_id']),
    ruleset: readBool(json['ruleset']) ?? false,
    rulesetId: readString(json['ruleset_id']),
    rulesetName: readString(json['ruleset_name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    source: readString(json['source']) ?? '',
    typeDefinition:
        readObject(json['type_definition'], CompendiumType.fromJson) ?? const CompendiumType(),
  );

  final String contentType;
  final List<CompendiumCredit>? credits;
  final Map<String, Object?>? data;
  final String display;
  final String entryId;
  final String name;
  final String origin;
  final String ownerName;
  final String? rowId;
  final bool ruleset;
  final String? rulesetId;
  final String rulesetName;
  final String schemaId;
  final String source;
  final CompendiumType typeDefinition;

  Map<String, Object?> toJson() => {
    'content_type': contentType,
    'credits': credits?.map((e) => e.toJson()).toList(),
    'data': data,
    'display': display,
    'entry_id': entryId,
    'name': name,
    'origin': origin,
    'owner_name': ownerName,
    'row_id': rowId,
    'ruleset': ruleset,
    'ruleset_id': rulesetId,
    'ruleset_name': rulesetName,
    'schema_id': schemaId,
    'source': source,
    'type_definition': typeDefinition.toJson(),
  };
}

/// The packs and sheets to link. A list left out is left as it is.
class CompendiumLinks {
  const CompendiumLinks({this.packIds, this.sheetIds});

  factory CompendiumLinks.fromJson(Map<String, Object?> json) => CompendiumLinks(
    packIds: readList(json['pack_ids'], (e) => readString(e)),
    sheetIds: readList(json['sheet_ids'], (e) => readString(e)),
  );

  final List<String>? packIds;
  final List<String>? sheetIds;

  Map<String, Object?> toJson() => {
    'pack_ids': packIds?.map((e) => e).toList(),
    'sheet_ids': sheetIds?.map((e) => e).toList(),
  };
}

/// A content pack linked to the system, with the credit it is shown under.
class CompendiumPack {
  const CompendiumPack({
    this.attribution = '',
    this.description = '',
    this.entryCount = 0,
    this.installed = true,
    this.license = '',
    this.licenseUrl = '',
    this.name = '',
    this.packId = '',
    this.schemaId = '',
    this.sourceUrl = '',
    this.version = '',
  });

  factory CompendiumPack.fromJson(Map<String, Object?> json) => CompendiumPack(
    attribution: readString(json['attribution']) ?? '',
    description: readString(json['description']) ?? '',
    entryCount: readInt(json['entry_count']) ?? 0,
    installed: readBool(json['installed']) ?? true,
    license: readString(json['license']) ?? '',
    licenseUrl: readString(json['license_url']) ?? '',
    name: readString(json['name']) ?? '',
    packId: readString(json['pack_id']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    sourceUrl: readString(json['source_url']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final String attribution;
  final String description;
  final int entryCount;
  final bool installed;
  final String license;
  final String licenseUrl;
  final String name;
  final String packId;
  final String schemaId;
  final String sourceUrl;
  final String version;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'description': description,
    'entry_count': entryCount,
    'installed': installed,
    'license': license,
    'license_url': licenseUrl,
    'name': name,
    'pack_id': packId,
    'schema_id': schemaId,
    'source_url': sourceUrl,
    'version': version,
  };
}

class CompendiumSearchResponse {
  const CompendiumSearchResponse({this.results});

  factory CompendiumSearchResponse.fromJson(Map<String, Object?> json) => CompendiumSearchResponse(
    results: readList(json['results'], (e) => readObject(e, CompendiumSearchResult.fromJson)),
  );

  final List<CompendiumSearchResult>? results;

  Map<String, Object?> toJson() => {'results': results?.map((e) => e.toJson()).toList()};
}

/// A search hit, with its type's label and the systems it appears in.
class CompendiumSearchResult {
  const CompendiumSearchResult({
    this.contentType = '',
    this.data,
    this.display = '',
    this.entryId = '',
    this.name = '',
    this.origin = '',
    this.ownerName = '',
    this.rowId,
    this.ruleset = false,
    this.rulesetId,
    this.rulesetName = '',
    this.schemaId = '',
    this.source = '',
    this.systems,
    this.typeLabel = '',
  });

  factory CompendiumSearchResult.fromJson(Map<String, Object?> json) => CompendiumSearchResult(
    contentType: readString(json['content_type']) ?? '',
    data: readMap(json['data'], (e) => e),
    display: readString(json['display']) ?? '',
    entryId: readString(json['entry_id']) ?? '',
    name: readString(json['name']) ?? '',
    origin: readString(json['origin']) ?? '',
    ownerName: readString(json['owner_name']) ?? '',
    rowId: readString(json['row_id']),
    ruleset: readBool(json['ruleset']) ?? false,
    rulesetId: readString(json['ruleset_id']),
    rulesetName: readString(json['ruleset_name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    source: readString(json['source']) ?? '',
    systems: readList(json['systems'], (e) => readObject(e, CompendiumSystemRef.fromJson)),
    typeLabel: readString(json['type_label']) ?? '',
  );

  final String contentType;
  final Map<String, Object?>? data;
  final String display;
  final String entryId;
  final String name;
  final String origin;
  final String ownerName;
  final String? rowId;
  final bool ruleset;
  final String? rulesetId;
  final String rulesetName;
  final String schemaId;
  final String source;
  final List<CompendiumSystemRef>? systems;
  final String typeLabel;

  Map<String, Object?> toJson() => {
    'content_type': contentType,
    'data': data,
    'display': display,
    'entry_id': entryId,
    'name': name,
    'origin': origin,
    'owner_name': ownerName,
    'row_id': rowId,
    'ruleset': ruleset,
    'ruleset_id': rulesetId,
    'ruleset_name': rulesetName,
    'schema_id': schemaId,
    'source': source,
    'systems': systems?.map((e) => e.toJson()).toList(),
    'type_label': typeLabel,
  };
}

/// A character sheet linked to the system.
class CompendiumSheet {
  const CompendiumSheet({
    this.available = false,
    this.name = '',
    this.schemaId = '',
    this.serverWide = false,
    this.system = '',
  });

  factory CompendiumSheet.fromJson(Map<String, Object?> json) => CompendiumSheet(
    available: readBool(json['available']) ?? false,
    name: readString(json['name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    serverWide: readBool(json['server_wide']) ?? false,
    system: readString(json['system']) ?? '',
  );

  final bool available;
  final String name;
  final String schemaId;
  final bool serverWide;
  final String system;

  Map<String, Object?> toJson() => {
    'available': available,
    'name': name,
    'schema_id': schemaId,
    'server_wide': serverWide,
    'system': system,
  };
}

class CompendiumSummary {
  const CompendiumSummary({
    this.canEdit = false,
    this.contentTypes,
    this.packs,
    this.sheets,
    this.systemId = '',
  });

  factory CompendiumSummary.fromJson(Map<String, Object?> json) => CompendiumSummary(
    canEdit: readBool(json['can_edit']) ?? false,
    contentTypes: readList(json['content_types'], (e) => readObject(e, CompendiumType.fromJson)),
    packs: readList(json['packs'], (e) => readObject(e, CompendiumPack.fromJson)),
    sheets: readList(json['sheets'], (e) => readObject(e, CompendiumSheet.fromJson)),
    systemId: readString(json['system_id']) ?? '',
  );

  final bool canEdit;
  final List<CompendiumType>? contentTypes;
  final List<CompendiumPack>? packs;
  final List<CompendiumSheet>? sheets;
  final String systemId;

  Map<String, Object?> toJson() => {
    'can_edit': canEdit,
    'content_types': contentTypes?.map((e) => e.toJson()).toList(),
    'packs': packs?.map((e) => e.toJson()).toList(),
    'sheets': sheets?.map((e) => e.toJson()).toList(),
    'system_id': systemId,
  };
}

class CompendiumSystemRef {
  const CompendiumSystemRef({this.id = '', this.name = ''});

  factory CompendiumSystemRef.fromJson(Map<String, Object?> json) =>
      CompendiumSystemRef(id: readString(json['id']) ?? '', name: readString(json['name']) ?? '');

  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

/// A content type with entries in the compendium, and how it lists.
class CompendiumType {
  const CompendiumType({
    this.compactDisplay = '',
    this.entryCount = 0,
    this.fields,
    this.filterDepends,
    this.filterFields,
    this.icon = '',
    this.identityField = 'name',
    this.label = '',
    this.labelPlural = '',
    this.name = '',
    this.searchFields,
    this.sortDefault,
  });

  factory CompendiumType.fromJson(Map<String, Object?> json) => CompendiumType(
    compactDisplay: readString(json['compact_display']) ?? '',
    entryCount: readInt(json['entry_count']) ?? 0,
    fields: readMap(json['fields'], (e) => e),
    filterDepends: readMap(json['filter_depends'], (e) => readString(e)),
    filterFields: readList(json['filter_fields'], (e) => readString(e)),
    icon: readString(json['icon']) ?? '',
    identityField: readString(json['identity_field']) ?? 'name',
    label: readString(json['label']) ?? '',
    labelPlural: readString(json['label_plural']) ?? '',
    name: readString(json['name']) ?? '',
    searchFields: readList(json['search_fields'], (e) => readString(e)),
    sortDefault: readList(json['sort_default'], (e) => readString(e)),
  );

  final String compactDisplay;
  final int entryCount;
  final Map<String, Object?>? fields;
  final Map<String, String>? filterDepends;
  final List<String>? filterFields;
  final String icon;
  final String identityField;
  final String label;
  final String labelPlural;
  final String name;
  final List<String>? searchFields;
  final List<String>? sortDefault;

  Map<String, Object?> toJson() => {
    'compact_display': compactDisplay,
    'entry_count': entryCount,
    'fields': fields,
    'filter_depends': filterDepends,
    'filter_fields': filterFields?.map((e) => e).toList(),
    'icon': icon,
    'identity_field': identityField,
    'label': label,
    'label_plural': labelPlural,
    'name': name,
    'search_fields': searchFields?.map((e) => e).toList(),
    'sort_default': sortDefault?.map((e) => e).toList(),
  };
}

class ContentTypeListResponse {
  const ContentTypeListResponse({this.contentTypes = const []});

  factory ContentTypeListResponse.fromJson(Map<String, Object?> json) => ContentTypeListResponse(
    contentTypes:
        readList(json['content_types'], (e) => readObject(e, ContentTypeSummary.fromJson)) ??
        const [],
  );

  final List<ContentTypeSummary> contentTypes;

  Map<String, Object?> toJson() => {'content_types': contentTypes.map((e) => e.toJson()).toList()};
}

/// A content type a schema declares, for building the browser's chrome.
class ContentTypeSummary {
  const ContentTypeSummary({
    this.compactDisplay = '',
    this.entryCount = 0,
    this.fields,
    this.filterDepends,
    this.filterFields,
    this.icon = '',
    this.identityField = 'name',
    this.label = '',
    this.labelPlural = '',
    this.name = '',
    this.searchFields,
    this.sortDefault,
  });

  factory ContentTypeSummary.fromJson(Map<String, Object?> json) => ContentTypeSummary(
    compactDisplay: readString(json['compact_display']) ?? '',
    entryCount: readInt(json['entry_count']) ?? 0,
    fields: readMap(json['fields'], (e) => e),
    filterDepends: readMap(json['filter_depends'], (e) => readString(e)),
    filterFields: readList(json['filter_fields'], (e) => readString(e)),
    icon: readString(json['icon']) ?? '',
    identityField: readString(json['identity_field']) ?? 'name',
    label: readString(json['label']) ?? '',
    labelPlural: readString(json['label_plural']) ?? '',
    name: readString(json['name']) ?? '',
    searchFields: readList(json['search_fields'], (e) => readString(e)),
    sortDefault: readList(json['sort_default'], (e) => readString(e)),
  );

  final String compactDisplay;
  final int entryCount;
  final Map<String, Object?>? fields;
  final Map<String, String>? filterDepends;
  final List<String>? filterFields;
  final String icon;
  final String identityField;
  final String label;
  final String labelPlural;
  final String name;
  final List<String>? searchFields;
  final List<String>? sortDefault;

  Map<String, Object?> toJson() => {
    'compact_display': compactDisplay,
    'entry_count': entryCount,
    'fields': fields,
    'filter_depends': filterDepends,
    'filter_fields': filterFields?.map((e) => e).toList(),
    'icon': icon,
    'identity_field': identityField,
    'label': label,
    'label_plural': labelPlural,
    'name': name,
    'search_fields': searchFields?.map((e) => e).toList(),
    'sort_default': sortDefault?.map((e) => e).toList(),
  };
}

class DiceMaterialCreate {
  const DiceMaterialCreate({this.group, this.name = ''});

  factory DiceMaterialCreate.fromJson(Map<String, Object?> json) =>
      DiceMaterialCreate(group: readString(json['group']), name: readString(json['name']) ?? '');

  final String? group;
  final String name;

  Map<String, Object?> toJson() => {'group': group, 'name': name};
}

/// Dice/materials add a picker grouping label, coalesced to "Custom".
class DiceMaterialOut {
  const DiceMaterialOut({
    this.group = '',
    this.id = '',
    this.isDefault = false,
    this.name = '',
    this.sortOrder = 0,
  });

  factory DiceMaterialOut.fromJson(Map<String, Object?> json) => DiceMaterialOut(
    group: readString(json['group']) ?? '',
    id: readString(json['id']) ?? '',
    isDefault: readBool(json['is_default']) ?? false,
    name: readString(json['name']) ?? '',
    sortOrder: readInt(json['sort_order']) ?? 0,
  );

  final String group;
  final String id;
  final bool isDefault;
  final String name;
  final int sortOrder;

  Map<String, Object?> toJson() => {
    'group': group,
    'id': id,
    'is_default': isDefault,
    'name': name,
    'sort_order': sortOrder,
  };
}

class DiceMaterialsResponse {
  const DiceMaterialsResponse({this.diceMaterials = const []});

  factory DiceMaterialsResponse.fromJson(Map<String, Object?> json) => DiceMaterialsResponse(
    diceMaterials:
        readList(json['dice_materials'], (e) => readObject(e, DiceMaterialOut.fromJson)) ??
        const [],
  );

  final List<DiceMaterialOut> diceMaterials;

  Map<String, Object?> toJson() => {
    'dice_materials': diceMaterials.map((e) => e.toJson()).toList(),
  };
}

class DiscoverRequest {
  const DiscoverRequest({this.issuerUrl = ''});

  factory DiscoverRequest.fromJson(Map<String, Object?> json) =>
      DiscoverRequest(issuerUrl: readString(json['issuer_url']) ?? '');

  final String issuerUrl;

  Map<String, Object?> toJson() => {'issuer_url': issuerUrl};
}

/// The endpoint URLs pulled out of the IdP's discovery document.
///
/// The handler defaults each key to `""` / `[]` when absent, but the document
/// itself is untrusted third-party JSON: an IdP that emits an explicit
/// `"userinfo_endpoint": null` would pass that null straight through, so every
/// field is Optional rather than a strict `str`.
class DiscoverResponse {
  const DiscoverResponse({
    this.authorizationEndpoint,
    this.endSessionEndpoint,
    this.idTokenSigningAlgValuesSupported,
    this.issuer,
    this.jwksUri,
    this.tokenEndpoint,
    this.userinfoEndpoint,
  });

  factory DiscoverResponse.fromJson(Map<String, Object?> json) => DiscoverResponse(
    authorizationEndpoint: readString(json['authorization_endpoint']),
    endSessionEndpoint: readString(json['end_session_endpoint']),
    idTokenSigningAlgValuesSupported: readList(
      json['id_token_signing_alg_values_supported'],
      (e) => readString(e),
    ),
    issuer: readString(json['issuer']),
    jwksUri: readString(json['jwks_uri']),
    tokenEndpoint: readString(json['token_endpoint']),
    userinfoEndpoint: readString(json['userinfo_endpoint']),
  );

  final String? authorizationEndpoint;
  final String? endSessionEndpoint;
  final List<String>? idTokenSigningAlgValuesSupported;
  final String? issuer;
  final String? jwksUri;
  final String? tokenEndpoint;
  final String? userinfoEndpoint;

  Map<String, Object?> toJson() => {
    'authorization_endpoint': authorizationEndpoint,
    'end_session_endpoint': endSessionEndpoint,
    'id_token_signing_alg_values_supported': idTokenSigningAlgValuesSupported
        ?.map((e) => e)
        .toList(),
    'issuer': issuer,
    'jwks_uri': jwksUri,
    'token_endpoint': tokenEndpoint,
    'userinfo_endpoint': userinfoEndpoint,
  };
}

class DismissalListResponse {
  const DismissalListResponse({this.dismissals = const []});

  factory DismissalListResponse.fromJson(Map<String, Object?> json) => DismissalListResponse(
    dismissals:
        readList(json['dismissals'], (e) => readObject(e, DismissalOut.fromJson)) ?? const [],
  );

  final List<DismissalOut> dismissals;

  Map<String, Object?> toJson() => {'dismissals': dismissals.map((e) => e.toJson()).toList()};
}

class DismissalOut {
  const DismissalOut({
    this.createdAt,
    this.id = '',
    this.memberIds = const [],
    this.memberNames = const [],
    this.note = '',
    this.resourceType = '',
  });

  factory DismissalOut.fromJson(Map<String, Object?> json) => DismissalOut(
    createdAt: readString(json['created_at']),
    id: readString(json['id']) ?? '',
    memberIds: readList(json['member_ids'], (e) => readString(e)) ?? const [],
    memberNames: readList(json['member_names'], (e) => readString(e)) ?? const [],
    note: readString(json['note']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
  );

  final String? createdAt;
  final String id;
  final List<String> memberIds;
  final List<String> memberNames;
  final String note;
  final String resourceType;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'id': id,
    'member_ids': memberIds.map((e) => e).toList(),
    'member_names': memberNames.map((e) => e).toList(),
    'note': note,
    'resource_type': resourceType,
  };
}

class DuplicateGroupOut {
  const DuplicateGroupOut({
    this.confidence = 0,
    this.edges = const [],
    this.id = '',
    this.members = const [],
    this.reasonText = '',
    this.reasons = const [],
    this.resourceType = '',
    this.suggestedParentId,
  });

  factory DuplicateGroupOut.fromJson(Map<String, Object?> json) => DuplicateGroupOut(
    confidence: readDouble(json['confidence']) ?? 0,
    edges: readList(json['edges'], (e) => readObject(e, GroupEdge.fromJson)) ?? const [],
    id: readString(json['id']) ?? '',
    members: readList(json['members'], (e) => readObject(e, GroupMember.fromJson)) ?? const [],
    reasonText: readString(json['reason_text']) ?? '',
    reasons: readList(json['reasons'], (e) => readString(e)) ?? const [],
    resourceType: readString(json['resource_type']) ?? '',
    suggestedParentId: readString(json['suggested_parent_id']),
  );

  final double confidence;
  final List<GroupEdge> edges;
  final String id;
  final List<GroupMember> members;
  final String reasonText;
  final List<String> reasons;
  final String resourceType;
  final String? suggestedParentId;

  Map<String, Object?> toJson() => {
    'confidence': confidence,
    'edges': edges.map((e) => e.toJson()).toList(),
    'id': id,
    'members': members.map((e) => e.toJson()).toList(),
    'reason_text': reasonText,
    'reasons': reasons.map((e) => e).toList(),
    'resource_type': resourceType,
    'suggested_parent_id': suggestedParentId,
  };
}

/// One invitable user from ``eligible_members``.
class EligibleMemberOut {
  const EligibleMemberOut({
    this.alreadyInvited = false,
    this.campaignAccess = false,
    this.displayName,
    this.id = '',
    this.role,
    this.username = '',
  });

  factory EligibleMemberOut.fromJson(Map<String, Object?> json) => EligibleMemberOut(
    alreadyInvited: readBool(json['already_invited']) ?? false,
    campaignAccess: readBool(json['campaign_access']) ?? false,
    displayName: readString(json['display_name']),
    id: readString(json['id']) ?? '',
    role: readString(json['role']),
    username: readString(json['username']) ?? '',
  );

  final bool alreadyInvited;
  final bool campaignAccess;
  final String? displayName;
  final String id;
  final String? role;
  final String username;

  Map<String, Object?> toJson() => {
    'already_invited': alreadyInvited,
    'campaign_access': campaignAccess,
    'display_name': displayName,
    'id': id,
    'role': role,
    'username': username,
  };
}

/// Another tool's character: a file's text, or a link to it.
///
/// ``importer_id`` is optional - the importer that recognises the file or
/// link is chosen automatically, and naming one only settles a tie.
class ExternalCharacterImport {
  const ExternalCharacterImport({
    this.campaignId,
    this.filename = '',
    this.importerId,
    this.inputs,
    this.text = '',
    this.url = '',
  });

  factory ExternalCharacterImport.fromJson(Map<String, Object?> json) => ExternalCharacterImport(
    campaignId: readString(json['campaign_id']),
    filename: readString(json['filename']) ?? '',
    importerId: readString(json['importer_id']),
    inputs: readMap(json['inputs'], (e) => readString(e)),
    text: readString(json['text']) ?? '',
    url: readString(json['url']) ?? '',
  );

  final String? campaignId;
  final String filename;
  final String? importerId;
  final Map<String, String>? inputs;
  final String text;
  final String url;

  Map<String, Object?> toJson() => {
    'campaign_id': campaignId,
    'filename': filename,
    'importer_id': importerId,
    'inputs': inputs,
    'text': text,
    'url': url,
  };
}

/// A wargame faction a book is filed under (the innermost one).
class FactionRef {
  const FactionRef({this.id = '', this.name = '', this.parentId});

  factory FactionRef.fromJson(Map<String, Object?> json) => FactionRef(
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    parentId: readString(json['parent_id']),
  );

  final String id;
  final String name;
  final String? parentId;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'parent_id': parentId};
}

class FavoriteAudioItem {
  const FavoriteAudioItem({
    this.duration = 0,
    this.fileSize,
    this.filename = '',
    this.hasArtwork = false,
    this.itemId = '',
    this.itemType = '',
    this.tags = const [],
    this.title = '',
  });

  factory FavoriteAudioItem.fromJson(Map<String, Object?> json) => FavoriteAudioItem(
    duration: readDouble(json['duration']) ?? 0,
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasArtwork: readBool(json['has_artwork']) ?? false,
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
  );

  final double duration;
  final int? fileSize;
  final String filename;
  final bool hasArtwork;
  final String itemId;
  final String itemType;
  final List<String> tags;
  final String title;

  Map<String, Object?> toJson() => {
    'duration': duration,
    'file_size': fileSize,
    'filename': filename,
    'has_artwork': hasArtwork,
    'item_id': itemId,
    'item_type': itemType,
    'tags': tags.map((e) => e).toList(),
    'title': title,
  };
}

class FavoriteBookItem {
  const FavoriteBookItem({
    this.category,
    this.hasThumbnail,
    this.indexFailed,
    this.indexed,
    this.itemId = '',
    this.itemType = '',
    this.pageCount,
    this.title = '',
  });

  factory FavoriteBookItem.fromJson(Map<String, Object?> json) => FavoriteBookItem(
    category: readString(json['category']),
    hasThumbnail: readBool(json['has_thumbnail']),
    indexFailed: readBool(json['index_failed']),
    indexed: readBool(json['indexed']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    pageCount: readInt(json['page_count']),
    title: readString(json['title']) ?? '',
  );

  final String? category;
  final bool? hasThumbnail;
  final bool? indexFailed;
  final bool? indexed;
  final String itemId;
  final String itemType;
  final int? pageCount;
  final String title;

  Map<String, Object?> toJson() => {
    'category': category,
    'has_thumbnail': hasThumbnail,
    'index_failed': indexFailed,
    'indexed': indexed,
    'item_id': itemId,
    'item_type': itemType,
    'page_count': pageCount,
    'title': title,
  };
}

class FavoriteMapItem {
  const FavoriteMapItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.itemId = '',
    this.itemType = '',
    this.tags = const [],
  });

  factory FavoriteMapItem.fromJson(Map<String, Object?> json) => FavoriteMapItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String itemId;
  final String itemType;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'item_id': itemId,
    'item_type': itemType,
    'tags': tags.map((e) => e).toList(),
  };
}

class FavoriteModelItem {
  const FavoriteModelItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.isPresupported = false,
    this.isUnsupported = false,
    this.itemId = '',
    this.itemType = '',
    this.tags = const [],
    this.triangleCount,
  });

  factory FavoriteModelItem.fromJson(Map<String, Object?> json) => FavoriteModelItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    isPresupported: readBool(json['is_presupported']) ?? false,
    isUnsupported: readBool(json['is_unsupported']) ?? false,
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    triangleCount: readInt(json['triangle_count']),
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final bool isPresupported;
  final bool isUnsupported;
  final String itemId;
  final String itemType;
  final List<String> tags;
  final int? triangleCount;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'is_presupported': isPresupported,
    'is_unsupported': isUnsupported,
    'item_id': itemId,
    'item_type': itemType,
    'tags': tags.map((e) => e).toList(),
    'triangle_count': triangleCount,
  };
}

/// Bare (type, id) pair — one per stored favorite row, including rows whose
/// target has since been deleted and so has no entry in `items`.
class FavoriteRef {
  const FavoriteRef({this.itemId = '', this.itemType = ''});

  factory FavoriteRef.fromJson(Map<String, Object?> json) => FavoriteRef(
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
  );

  final String itemId;
  final String itemType;

  Map<String, Object?> toJson() => {'item_id': itemId, 'item_type': itemType};
}

class FavoriteSystemItem {
  const FavoriteSystemItem({
    this.containerKind = '',
    this.coverBookId,
    this.hasCover = false,
    this.itemId = '',
    this.itemType = '',
    this.name = '',
    this.publishers = const [],
  });

  factory FavoriteSystemItem.fromJson(Map<String, Object?> json) => FavoriteSystemItem(
    containerKind: readString(json['container_kind']) ?? '',
    coverBookId: readString(json['cover_book_id']),
    hasCover: readBool(json['has_cover']) ?? false,
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    name: readString(json['name']) ?? '',
    publishers:
        readList(json['publishers'], (e) => readObject(e, PublisherRef.fromJson)) ?? const [],
  );

  final String containerKind;
  final String? coverBookId;
  final bool hasCover;
  final String itemId;
  final String itemType;
  final String name;
  final List<PublisherRef> publishers;

  Map<String, Object?> toJson() => {
    'container_kind': containerKind,
    'cover_book_id': coverBookId,
    'has_cover': hasCover,
    'item_id': itemId,
    'item_type': itemType,
    'name': name,
    'publishers': publishers.map((e) => e.toJson()).toList(),
  };
}

class FavoriteTagItem {
  const FavoriteTagItem({
    this.count = 0,
    this.display = '',
    this.internal = '',
    this.itemId = '',
    this.itemType = '',
  });

  factory FavoriteTagItem.fromJson(Map<String, Object?> json) => FavoriteTagItem(
    count: readInt(json['count']) ?? 0,
    display: readString(json['display']) ?? '',
    internal: readString(json['internal']) ?? '',
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
  );

  final int count;
  final String display;
  final String internal;
  final String itemId;
  final String itemType;

  Map<String, Object?> toJson() => {
    'count': count,
    'display': display,
    'internal': internal,
    'item_id': itemId,
    'item_type': itemType,
  };
}

class FavoriteTokenItem {
  const FavoriteTokenItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.itemId = '',
    this.itemType = '',
    this.tags = const [],
  });

  factory FavoriteTokenItem.fromJson(Map<String, Object?> json) => FavoriteTokenItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String itemId;
  final String itemType;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'item_id': itemId,
    'item_type': itemType,
    'tags': tags.map((e) => e).toList(),
  };
}

class FavoritesResponse {
  const FavoritesResponse({this.favorites = const [], this.items = const []});

  factory FavoritesResponse.fromJson(Map<String, Object?> json) => FavoritesResponse(
    favorites: readList(json['favorites'], (e) => readObject(e, FavoriteRef.fromJson)) ?? const [],
    items: readList(json['items'], (e) => e) ?? const [],
  );

  final List<FavoriteRef> favorites;
  final List<Object?> items;

  Map<String, Object?> toJson() => {
    'favorites': favorites.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e).toList(),
  };
}

class FilterOption {
  const FilterOption({this.count = 0, this.value});

  factory FilterOption.fromJson(Map<String, Object?> json) =>
      FilterOption(count: readInt(json['count']) ?? 0, value: json['value']);

  final int count;
  final Object? value;

  Map<String, Object?> toJson() => {'count': count, 'value': value};
}

/// Restrict every book beneath a library folder (issue #772).
class FolderAccessRuleIn {
  const FolderAccessRuleIn({this.level = '', this.path = ''});

  factory FolderAccessRuleIn.fromJson(Map<String, Object?> json) => FolderAccessRuleIn(
    level: readString(json['level']) ?? '',
    path: readString(json['path']) ?? '',
  );

  final String level;
  final String path;

  Map<String, Object?> toJson() => {'level': level, 'path': path};
}

class FolderAccessRuleOut {
  const FolderAccessRuleOut({this.books = 0, this.exists = false, this.level = '', this.path = ''});

  factory FolderAccessRuleOut.fromJson(Map<String, Object?> json) => FolderAccessRuleOut(
    books: readInt(json['books']) ?? 0,
    exists: readBool(json['exists']) ?? false,
    level: readString(json['level']) ?? '',
    path: readString(json['path']) ?? '',
  );

  final int books;
  final bool exists;
  final String level;
  final String path;

  Map<String, Object?> toJson() => {'books': books, 'exists': exists, 'level': level, 'path': path};
}

class FolderAccessRulesResponse {
  const FolderAccessRulesResponse({this.rules = const []});

  factory FolderAccessRulesResponse.fromJson(Map<String, Object?> json) =>
      FolderAccessRulesResponse(
        rules:
            readList(json['rules'], (e) => readObject(e, FolderAccessRuleOut.fromJson)) ?? const [],
      );

  final List<FolderAccessRuleOut> rules;

  Map<String, Object?> toJson() => {'rules': rules.map((e) => e.toJson()).toList()};
}

/// One folder holding matching items.
class FolderGroup {
  const FolderGroup({this.count = 0, this.path = ''});

  factory FolderGroup.fromJson(Map<String, Object?> json) =>
      FolderGroup(count: readInt(json['count']) ?? 0, path: readString(json['path']) ?? '');

  final int count;
  final String path;

  Map<String, Object?> toJson() => {'count': count, 'path': path};
}

/// Every folder holding items that match the filters, with counts.
class FolderGroupsResponse {
  const FolderGroupsResponse({this.groups = const [], this.total = 0});

  factory FolderGroupsResponse.fromJson(Map<String, Object?> json) => FolderGroupsResponse(
    groups: readList(json['groups'], (e) => readObject(e, FolderGroup.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<FolderGroup> groups;
  final int total;

  Map<String, Object?> toJson() => {
    'groups': groups.map((e) => e.toJson()).toList(),
    'total': total,
  };
}

class FolderRuleIn {
  const FolderRuleIn({this.path = '', this.pattern = ''});

  factory FolderRuleIn.fromJson(Map<String, Object?> json) => FolderRuleIn(
    path: readString(json['path']) ?? '',
    pattern: readString(json['pattern']) ?? '',
  );

  final String path;
  final String pattern;

  Map<String, Object?> toJson() => {'path': path, 'pattern': pattern};
}

class FolderRuleOut {
  const FolderRuleOut({
    this.error,
    this.exists = false,
    this.path = '',
    this.pattern = '',
    this.renderable = false,
  });

  factory FolderRuleOut.fromJson(Map<String, Object?> json) => FolderRuleOut(
    error: readString(json['error']),
    exists: readBool(json['exists']) ?? false,
    path: readString(json['path']) ?? '',
    pattern: readString(json['pattern']) ?? '',
    renderable: readBool(json['renderable']) ?? false,
  );

  final String? error;
  final bool exists;
  final String path;
  final String pattern;
  final bool renderable;

  Map<String, Object?> toJson() => {
    'error': error,
    'exists': exists,
    'path': path,
    'pattern': pattern,
    'renderable': renderable,
  };
}

class FolderRulesResponse {
  const FolderRulesResponse({
    this.fields = const [],
    this.readFields = const [],
    this.rules = const [],
  });

  factory FolderRulesResponse.fromJson(Map<String, Object?> json) => FolderRulesResponse(
    fields: readList(json['fields'], (e) => readString(e)) ?? const [],
    readFields: readList(json['read_fields'], (e) => readString(e)) ?? const [],
    rules: readList(json['rules'], (e) => readObject(e, FolderRuleOut.fromJson)) ?? const [],
  );

  final List<String> fields;
  final List<String> readFields;
  final List<FolderRuleOut> rules;

  Map<String, Object?> toJson() => {
    'fields': fields.map((e) => e).toList(),
    'read_fields': readFields.map((e) => e).toList(),
    'rules': rules.map((e) => e.toJson()).toList(),
  };
}

/// One folder path and its tags.
///
/// Note the list/update endpoints differ: `GET /map-folders` returns display
/// tags, while the PATCH/bulk writes echo back the stored internal keys.
class FolderTagsOut {
  const FolderTagsOut({this.path = '', this.tags = const []});

  factory FolderTagsOut.fromJson(Map<String, Object?> json) => FolderTagsOut(
    path: readString(json['path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String path;
  final List<String> tags;

  Map<String, Object?> toJson() => {'path': path, 'tags': tags.map((e) => e).toList()};
}

class FolderTagsUpdate {
  const FolderTagsUpdate({this.path = '', this.tags = const []});

  factory FolderTagsUpdate.fromJson(Map<String, Object?> json) => FolderTagsUpdate(
    path: readString(json['path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String path;
  final List<String> tags;

  Map<String, Object?> toJson() => {'path': path, 'tags': tags.map((e) => e).toList()};
}

class GenreCreate {
  const GenreCreate({this.name = '', this.parentId});

  factory GenreCreate.fromJson(Map<String, Object?> json) =>
      GenreCreate(name: readString(json['name']) ?? '', parentId: readString(json['parent_id']));

  final String name;
  final String? parentId;

  Map<String, Object?> toJson() => {'name': name, 'parent_id': parentId};
}

/// One genre, as built by `_helpers.serialize_genre`.
class GenreOut {
  const GenreOut({
    this.id = '',
    this.isDefault = false,
    this.name = '',
    this.parentId,
    this.sortOrder = 0,
  });

  factory GenreOut.fromJson(Map<String, Object?> json) => GenreOut(
    id: readString(json['id']) ?? '',
    isDefault: readBool(json['is_default']) ?? false,
    name: readString(json['name']) ?? '',
    parentId: readString(json['parent_id']),
    sortOrder: readInt(json['sort_order']) ?? 0,
  );

  final String id;
  final bool isDefault;
  final String name;
  final String? parentId;
  final int sortOrder;

  Map<String, Object?> toJson() => {
    'id': id,
    'is_default': isDefault,
    'name': name,
    'parent_id': parentId,
    'sort_order': sortOrder,
  };
}

class GenresResponse {
  const GenresResponse({this.genres = const []});

  factory GenresResponse.fromJson(Map<String, Object?> json) => GenresResponse(
    genres: readList(json['genres'], (e) => readObject(e, GenreOut.fromJson)) ?? const [],
  );

  final List<GenreOut> genres;

  Map<String, Object?> toJson() => {'genres': genres.map((e) => e.toJson()).toList()};
}

/// One pairwise match inside a group — the unit review actually works in.
class GroupEdge {
  const GroupEdge({this.a = '', this.b = '', this.reason = '', this.score = 0.0});

  factory GroupEdge.fromJson(Map<String, Object?> json) => GroupEdge(
    a: readString(json['a']) ?? '',
    b: readString(json['b']) ?? '',
    reason: readString(json['reason']) ?? '',
    score: readDouble(json['score']) ?? 0.0,
  );

  final String a;
  final String b;
  final String reason;
  final double score;

  Map<String, Object?> toJson() => {'a': a, 'b': b, 'reason': reason, 'score': score};
}

/// A page of candidate groups from the most recent completed scan.
class GroupListResponse {
  const GroupListResponse({this.groups = const [], this.scanId, this.total = 0});

  factory GroupListResponse.fromJson(Map<String, Object?> json) => GroupListResponse(
    groups: readList(json['groups'], (e) => readObject(e, DuplicateGroupOut.fromJson)) ?? const [],
    scanId: readString(json['scan_id']),
    total: readInt(json['total']) ?? 0,
  );

  final List<DuplicateGroupOut> groups;
  final String? scanId;
  final int total;

  Map<String, Object?> toJson() => {
    'groups': groups.map((e) => e.toJson()).toList(),
    'scan_id': scanId,
    'total': total,
  };
}

/// One candidate inside a group, with everything the review row shows.
class GroupMember {
  const GroupMember({
    this.contentHash,
    this.fileSize = 0,
    this.filename = '',
    this.gameSystemName,
    this.hasThumbnail = false,
    this.id = '',
    this.isMissing = false,
    this.pageCount,
    this.referenceCounts = const {},
    this.relativePath = '',
    this.suggestedKind = 'other',
    this.suggestedLabel = '',
    this.title,
  });

  factory GroupMember.fromJson(Map<String, Object?> json) => GroupMember(
    contentHash: readString(json['content_hash']),
    fileSize: readInt(json['file_size']) ?? 0,
    filename: readString(json['filename']) ?? '',
    gameSystemName: readString(json['game_system_name']),
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    isMissing: readBool(json['is_missing']) ?? false,
    pageCount: readInt(json['page_count']),
    referenceCounts: readMap(json['reference_counts'], (e) => readInt(e)) ?? const {},
    relativePath: readString(json['relative_path']) ?? '',
    suggestedKind: readString(json['suggested_kind']) ?? 'other',
    suggestedLabel: readString(json['suggested_label']) ?? '',
    title: readString(json['title']),
  );

  final String? contentHash;
  final int fileSize;
  final String filename;
  final String? gameSystemName;
  final bool hasThumbnail;
  final String id;
  final bool isMissing;
  final int? pageCount;
  final Map<String, int> referenceCounts;
  final String relativePath;
  final String suggestedKind;
  final String suggestedLabel;
  final String? title;

  Map<String, Object?> toJson() => {
    'content_hash': contentHash,
    'file_size': fileSize,
    'filename': filename,
    'game_system_name': gameSystemName,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_missing': isMissing,
    'page_count': pageCount,
    'reference_counts': referenceCounts,
    'relative_path': relativePath,
    'suggested_kind': suggestedKind,
    'suggested_label': suggestedLabel,
    'title': title,
  };
}

/// One guest account, with the campaign it is scoped to and its inviter.
class GuestAccountOut {
  const GuestAccountOut({
    this.campaignId,
    this.campaignName,
    this.createdAt,
    this.displayName,
    this.guestScope = 'ttrpg',
    this.id = '',
    this.invitedBy,
    this.leagueId,
    this.leagueName,
  });

  factory GuestAccountOut.fromJson(Map<String, Object?> json) => GuestAccountOut(
    campaignId: readString(json['campaign_id']),
    campaignName: readString(json['campaign_name']),
    createdAt: readString(json['created_at']),
    displayName: readString(json['display_name']),
    guestScope: readString(json['guest_scope']) ?? 'ttrpg',
    id: readString(json['id']) ?? '',
    invitedBy: readString(json['invited_by']),
    leagueId: readString(json['league_id']),
    leagueName: readString(json['league_name']),
  );

  final String? campaignId;
  final String? campaignName;
  final String? createdAt;
  final String? displayName;
  final String guestScope;
  final String id;
  final String? invitedBy;
  final String? leagueId;
  final String? leagueName;

  Map<String, Object?> toJson() => {
    'campaign_id': campaignId,
    'campaign_name': campaignName,
    'created_at': createdAt,
    'display_name': displayName,
    'guest_scope': guestScope,
    'id': id,
    'invited_by': invitedBy,
    'league_id': leagueId,
    'league_name': leagueName,
  };
}

/// Promote a guest to a permanent account. Password is optional because it's
/// only applied when password auth is enabled (validated in the handler).
class GuestConvert {
  const GuestConvert({this.password, this.role = 'player', this.username = ''});

  factory GuestConvert.fromJson(Map<String, Object?> json) => GuestConvert(
    password: readString(json['password']),
    role: readString(json['role']) ?? 'player',
    username: readString(json['username']) ?? '',
  );

  final String? password;
  final String role;
  final String username;

  Map<String, Object?> toJson() => {'password': password, 'role': role, 'username': username};
}

class GuestCreate {
  const GuestCreate({this.nickname = ''});

  factory GuestCreate.fromJson(Map<String, Object?> json) =>
      GuestCreate(nickname: readString(json['nickname']) ?? '');

  final String nickname;

  Map<String, Object?> toJson() => {'nickname': nickname};
}

class GuestLoginRequest {
  const GuestLoginRequest({this.code = ''});

  factory GuestLoginRequest.fromJson(Map<String, Object?> json) =>
      GuestLoginRequest(code: readString(json['code']) ?? '');

  final String code;

  Map<String, Object?> toJson() => {'code': code};
}

/// Guest login adds where the guest was invited: a campaign's guest gets
/// ``campaign_id``, a league's guest ``league_id`` (None once they are in no
/// league, when they still reach their own armies).
class GuestLoginResponse {
  const GuestLoginResponse({
    this.campaignId,
    this.leagueId,
    this.token = '',
    this.user = const LoginUser(),
  });

  factory GuestLoginResponse.fromJson(Map<String, Object?> json) => GuestLoginResponse(
    campaignId: readString(json['campaign_id']),
    leagueId: readString(json['league_id']),
    token: readString(json['token']) ?? '',
    user: readObject(json['user'], LoginUser.fromJson) ?? const LoginUser(),
  );

  final String? campaignId;
  final String? leagueId;
  final String token;
  final LoginUser user;

  Map<String, Object?> toJson() => {
    'campaign_id': campaignId,
    'league_id': leagueId,
    'token': token,
    'user': user.toJson(),
  };
}

/// Fold one or more guest accounts into a single target account.
///
/// The same person invited to several campaigns ends up with one guest account
/// per campaign; this collapses them so they have a single login.
class GuestMerge {
  const GuestMerge({this.sourceIds = const []});

  factory GuestMerge.fromJson(Map<String, Object?> json) =>
      GuestMerge(sourceIds: readList(json['source_ids'], (e) => readString(e)) ?? const []);

  final List<String> sourceIds;

  Map<String, Object?> toJson() => {'source_ids': sourceIds.map((e) => e).toList()};
}

/// The surviving account plus what the merge moved and removed.
class GuestMergeResponse {
  const GuestMergeResponse({
    this.displayName,
    this.id = '',
    this.membershipsMoved = 0,
    this.mergedIds = const [],
  });

  factory GuestMergeResponse.fromJson(Map<String, Object?> json) => GuestMergeResponse(
    displayName: readString(json['display_name']),
    id: readString(json['id']) ?? '',
    membershipsMoved: readInt(json['memberships_moved']) ?? 0,
    mergedIds: readList(json['merged_ids'], (e) => readString(e)) ?? const [],
  );

  final String? displayName;
  final String id;
  final int membershipsMoved;
  final List<String> mergedIds;

  Map<String, Object?> toJson() => {
    'display_name': displayName,
    'id': id,
    'memberships_moved': membershipsMoved,
    'merged_ids': mergedIds.map((e) => e).toList(),
  };
}

/// One guest, as built by ``guests._serialize_guest``.
class GuestOut {
  const GuestOut({
    this.characterName,
    this.guestCode,
    this.hasArt = false,
    this.hasSheet = false,
    this.hasToken = false,
    this.id = '',
    this.nickname,
    this.status,
    this.userId = '',
  });

  factory GuestOut.fromJson(Map<String, Object?> json) => GuestOut(
    characterName: readString(json['character_name']),
    guestCode: readString(json['guest_code']),
    hasArt: readBool(json['has_art']) ?? false,
    hasSheet: readBool(json['has_sheet']) ?? false,
    hasToken: readBool(json['has_token']) ?? false,
    id: readString(json['id']) ?? '',
    nickname: readString(json['nickname']),
    status: readString(json['status']),
    userId: readString(json['user_id']) ?? '',
  );

  final String? characterName;
  final String? guestCode;
  final bool hasArt;
  final bool hasSheet;
  final bool hasToken;
  final String id;
  final String? nickname;
  final String? status;
  final String userId;

  Map<String, Object?> toJson() => {
    'character_name': characterName,
    'guest_code': guestCode,
    'has_art': hasArt,
    'has_sheet': hasSheet,
    'has_token': hasToken,
    'id': id,
    'nickname': nickname,
    'status': status,
    'user_id': userId,
  };
}

/// Copy-paste share text and links for a guest invite code.
class GuestShareTemplateOut {
  const GuestShareTemplateOut({
    this.code,
    this.discordMessage = '',
    this.link = '',
    this.mailtoUrl = '',
    this.message = '',
  });

  factory GuestShareTemplateOut.fromJson(Map<String, Object?> json) => GuestShareTemplateOut(
    code: readString(json['code']),
    discordMessage: readString(json['discord_message']) ?? '',
    link: readString(json['link']) ?? '',
    mailtoUrl: readString(json['mailto_url']) ?? '',
    message: readString(json['message']) ?? '',
  );

  final String? code;
  final String discordMessage;
  final String link;
  final String mailtoUrl;
  final String message;

  Map<String, Object?> toJson() => {
    'code': code,
    'discord_message': discordMessage,
    'link': link,
    'mailto_url': mailtoUrl,
    'message': message,
  };
}

/// Per-dependency status. `database` is always probed; `valkey` only appears
/// when a Valkey/Redis cache is configured, so it is Optional.
class HealthChecks {
  const HealthChecks({this.database = '', this.valkey});

  factory HealthChecks.fromJson(Map<String, Object?> json) => HealthChecks(
    database: readString(json['database']) ?? '',
    valkey: readString(json['valkey']),
  );

  final String database;
  final String? valkey;

  Map<String, Object?> toJson() => {'database': database, 'valkey': valkey};
}

class HealthResponse {
  const HealthResponse({this.checks = const HealthChecks(), this.status = ''});

  factory HealthResponse.fromJson(Map<String, Object?> json) => HealthResponse(
    checks: readObject(json['checks'], HealthChecks.fromJson) ?? const HealthChecks(),
    status: readString(json['status']) ?? '',
  );

  final HealthChecks checks;
  final String status;

  Map<String, Object?> toJson() => {'checks': checks.toJson(), 'status': status};
}

class ImageFieldResponse {
  const ImageFieldResponse({this.field = '', this.value = ''});

  factory ImageFieldResponse.fromJson(Map<String, Object?> json) => ImageFieldResponse(
    field: readString(json['field']) ?? '',
    value: readString(json['value']) ?? '',
  );

  final String field;
  final String value;

  Map<String, Object?> toJson() => {'field': field, 'value': value};
}

/// The new character, and what the import could not match.
class ImportedCharacter {
  const ImportedCharacter({
    this.campaignHasGm = false,
    this.campaignId,
    this.campaignName,
    this.computed,
    this.createdAt,
    this.data,
    this.editable = true,
    this.entries,
    this.gmCanEdit = false,
    this.id = '',
    this.importerId = '',
    this.importerName = '',
    this.name = '',
    this.owned = true,
    this.ownerName = '',
    this.portraitCrop,
    this.portraitPath,
    this.portraitVersion,
    this.schemaMissing = false,
    this.schemaName = '',
    this.schemaRef = '',
    this.schemaVersion = '',
    this.status = 'active',
    this.system = '',
    this.transferCandidates,
    this.unmatched,
    this.updatedAt,
    this.userId = '',
    this.validators,
  });

  factory ImportedCharacter.fromJson(Map<String, Object?> json) => ImportedCharacter(
    campaignHasGm: readBool(json['campaign_has_gm']) ?? false,
    campaignId: readString(json['campaign_id']),
    campaignName: readString(json['campaign_name']),
    computed: readMap(json['computed'], (e) => e),
    createdAt: readString(json['created_at']),
    data: readMap(json['data'], (e) => e),
    editable: readBool(json['editable']) ?? true,
    entries: readMap(json['entries'], (e) => e),
    gmCanEdit: readBool(json['gm_can_edit']) ?? false,
    id: readString(json['id']) ?? '',
    importerId: readString(json['importer_id']) ?? '',
    importerName: readString(json['importer_name']) ?? '',
    name: readString(json['name']) ?? '',
    owned: readBool(json['owned']) ?? true,
    ownerName: readString(json['owner_name']) ?? '',
    portraitCrop: readObject(json['portrait_crop'], PortraitCrop.fromJson),
    portraitPath: readString(json['portrait_path']),
    portraitVersion: readInt(json['portrait_version']),
    schemaMissing: readBool(json['schema_missing']) ?? false,
    schemaName: readString(json['schema_name']) ?? '',
    schemaRef: readString(json['schema_ref']) ?? '',
    schemaVersion: readString(json['schema_version']) ?? '',
    status: readString(json['status']) ?? 'active',
    system: readString(json['system']) ?? '',
    transferCandidates: readList(
      json['transfer_candidates'],
      (e) => readObject(e, TransferCandidate.fromJson),
    ),
    unmatched: readList(json['unmatched'], (e) => readString(e)),
    updatedAt: readString(json['updated_at']),
    userId: readString(json['user_id']) ?? '',
    validators: readList(json['validators'], (e) => readObject(e, ValidatorResult.fromJson)),
  );

  final bool campaignHasGm;
  final String? campaignId;
  final String? campaignName;
  final Map<String, Object?>? computed;
  final String? createdAt;
  final Map<String, Object?>? data;
  final bool editable;
  final Map<String, Object?>? entries;
  final bool gmCanEdit;
  final String id;
  final String importerId;
  final String importerName;
  final String name;
  final bool owned;
  final String ownerName;
  final PortraitCrop? portraitCrop;
  final String? portraitPath;
  final int? portraitVersion;
  final bool schemaMissing;
  final String schemaName;
  final String schemaRef;
  final String schemaVersion;
  final String status;
  final String system;
  final List<TransferCandidate>? transferCandidates;
  final List<String>? unmatched;
  final String? updatedAt;
  final String userId;
  final List<ValidatorResult>? validators;

  Map<String, Object?> toJson() => {
    'campaign_has_gm': campaignHasGm,
    'campaign_id': campaignId,
    'campaign_name': campaignName,
    'computed': computed,
    'created_at': createdAt,
    'data': data,
    'editable': editable,
    'entries': entries,
    'gm_can_edit': gmCanEdit,
    'id': id,
    'importer_id': importerId,
    'importer_name': importerName,
    'name': name,
    'owned': owned,
    'owner_name': ownerName,
    'portrait_crop': portraitCrop?.toJson(),
    'portrait_path': portraitPath,
    'portrait_version': portraitVersion,
    'schema_missing': schemaMissing,
    'schema_name': schemaName,
    'schema_ref': schemaRef,
    'schema_version': schemaVersion,
    'status': status,
    'system': system,
    'transfer_candidates': transferCandidates?.map((e) => e.toJson()).toList(),
    'unmatched': unmatched?.map((e) => e).toList(),
    'updated_at': updatedAt,
    'user_id': userId,
    'validators': validators?.map((e) => e.toJson()).toList(),
  };
}

/// A field the import dialog shows for an importer - an API key, say.
class ImporterInputSummary {
  const ImporterInputSummary({
    this.help = '',
    this.key = '',
    this.label = '',
    this.requiredValue = false,
    this.secret = false,
    this.when = 'always',
  });

  factory ImporterInputSummary.fromJson(Map<String, Object?> json) => ImporterInputSummary(
    help: readString(json['help']) ?? '',
    key: readString(json['key']) ?? '',
    label: readString(json['label']) ?? '',
    requiredValue: readBool(json['required']) ?? false,
    secret: readBool(json['secret']) ?? false,
    when: readString(json['when']) ?? 'always',
  );

  final String help;
  final String key;
  final String label;
  final bool requiredValue;
  final bool secret;
  final String when;

  Map<String, Object?> toJson() => {
    'help': help,
    'key': key,
    'label': label,
    'required': requiredValue,
    'secret': secret,
    'when': when,
  };
}

class ImporterListResponse {
  const ImporterListResponse({
    this.available,
    this.downloadsEnabled = true,
    this.importers = const [],
  });

  factory ImporterListResponse.fromJson(Map<String, Object?> json) => ImporterListResponse(
    available: readList(json['available'], (e) => readObject(e, AvailableImporter.fromJson)),
    downloadsEnabled: readBool(json['downloads_enabled']) ?? true,
    importers:
        readList(json['importers'], (e) => readObject(e, ImporterSummary.fromJson)) ?? const [],
  );

  final List<AvailableImporter>? available;
  final bool downloadsEnabled;
  final List<ImporterSummary> importers;

  Map<String, Object?> toJson() => {
    'available': available?.map((e) => e.toJson()).toList(),
    'downloads_enabled': downloadsEnabled,
    'importers': importers.map((e) => e.toJson()).toList(),
  };
}

/// One installed character-importer add-on, as the import dialog shows it.
class ImporterSummary {
  const ImporterSummary({
    this.acceptsFiles = false,
    this.acceptsUrl = false,
    this.attribution = '',
    this.author = '',
    this.authorUrl = '',
    this.availableVersion = '',
    this.description = '',
    this.extensions,
    this.homepage = '',
    this.id = '',
    this.inputs,
    this.name = '',
    this.scope = 'server',
    this.sheet = '',
    this.sheetInstalled = false,
    this.sheetName = '',
    this.urlHint = '',
    this.version = '',
  });

  factory ImporterSummary.fromJson(Map<String, Object?> json) => ImporterSummary(
    acceptsFiles: readBool(json['accepts_files']) ?? false,
    acceptsUrl: readBool(json['accepts_url']) ?? false,
    attribution: readString(json['attribution']) ?? '',
    author: readString(json['author']) ?? '',
    authorUrl: readString(json['author_url']) ?? '',
    availableVersion: readString(json['available_version']) ?? '',
    description: readString(json['description']) ?? '',
    extensions: readList(json['extensions'], (e) => readString(e)),
    homepage: readString(json['homepage']) ?? '',
    id: readString(json['id']) ?? '',
    inputs: readList(json['inputs'], (e) => readObject(e, ImporterInputSummary.fromJson)),
    name: readString(json['name']) ?? '',
    scope: readString(json['scope']) ?? 'server',
    sheet: readString(json['sheet']) ?? '',
    sheetInstalled: readBool(json['sheet_installed']) ?? false,
    sheetName: readString(json['sheet_name']) ?? '',
    urlHint: readString(json['url_hint']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final bool acceptsFiles;
  final bool acceptsUrl;
  final String attribution;
  final String author;
  final String authorUrl;
  final String availableVersion;
  final String description;
  final List<String>? extensions;
  final String homepage;
  final String id;
  final List<ImporterInputSummary>? inputs;
  final String name;
  final String scope;
  final String sheet;
  final bool sheetInstalled;
  final String sheetName;
  final String urlHint;
  final String version;

  Map<String, Object?> toJson() => {
    'accepts_files': acceptsFiles,
    'accepts_url': acceptsUrl,
    'attribution': attribution,
    'author': author,
    'author_url': authorUrl,
    'available_version': availableVersion,
    'description': description,
    'extensions': extensions?.map((e) => e).toList(),
    'homepage': homepage,
    'id': id,
    'inputs': inputs?.map((e) => e.toJson()).toList(),
    'name': name,
    'scope': scope,
    'sheet': sheet,
    'sheet_installed': sheetInstalled,
    'sheet_name': sheetName,
    'url_hint': urlHint,
    'version': version,
  };
}

/// One installed add-on, as built by `addons.registry.describe`.
///
/// Every field is read off a validated `AddonManifest` (whose optional strings
/// default to `""`, never null) or coerced by `describe` itself, so nothing
/// here can be absent. `available_version`/`update_available` are seeded to
/// `""`/`False` by `describe` and overwritten by the list handler when the
/// add-on also appears in the cached index — a hand-placed add-on keeps the
/// seeded values rather than dropping the keys.
class InstalledAddon {
  const InstalledAddon({
    this.attribution = '',
    this.author = '',
    this.authorUrl = '',
    this.availableIn,
    this.availableVersion = '',
    this.blockedReason = '',
    this.changelog,
    this.description = '',
    this.enabled = false,
    this.homepage = '',
    this.id = '',
    this.indexUrl,
    this.kind = '',
    this.name = '',
    this.requiresScript = false,
    this.runnable = false,
    this.scriptApproved = false,
    this.scriptEnv,
    this.source = '',
    this.sourceUrl,
    this.target = '',
    this.updateAvailable = false,
    this.version = '',
  });

  factory InstalledAddon.fromJson(Map<String, Object?> json) => InstalledAddon(
    attribution: readString(json['attribution']) ?? '',
    author: readString(json['author']) ?? '',
    authorUrl: readString(json['author_url']) ?? '',
    availableIn: readList(json['available_in'], (e) => readMap(e, (e) => e)),
    availableVersion: readString(json['available_version']) ?? '',
    blockedReason: readString(json['blocked_reason']) ?? '',
    changelog: readList(json['changelog'], (e) => readObject(e, ChangelogEntry.fromJson)),
    description: readString(json['description']) ?? '',
    enabled: readBool(json['enabled']) ?? false,
    homepage: readString(json['homepage']) ?? '',
    id: readString(json['id']) ?? '',
    indexUrl: readString(json['index_url']),
    kind: readString(json['kind']) ?? '',
    name: readString(json['name']) ?? '',
    requiresScript: readBool(json['requires_script']) ?? false,
    runnable: readBool(json['runnable']) ?? false,
    scriptApproved: readBool(json['script_approved']) ?? false,
    scriptEnv: readList(json['script_env'], (e) => readString(e)),
    source: readString(json['source']) ?? '',
    sourceUrl: readString(json['source_url']),
    target: readString(json['target']) ?? '',
    updateAvailable: readBool(json['update_available']) ?? false,
    version: readString(json['version']) ?? '',
  );

  final String attribution;
  final String author;
  final String authorUrl;
  final List<Map<String, Object?>>? availableIn;
  final String availableVersion;
  final String blockedReason;
  final List<ChangelogEntry>? changelog;
  final String description;
  final bool enabled;
  final String homepage;
  final String id;
  final String? indexUrl;
  final String kind;
  final String name;
  final bool requiresScript;
  final bool runnable;
  final bool scriptApproved;
  final List<String>? scriptEnv;
  final String source;
  final String? sourceUrl;
  final String target;
  final bool updateAvailable;
  final String version;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'author': author,
    'author_url': authorUrl,
    'available_in': availableIn?.map((e) => e).toList(),
    'available_version': availableVersion,
    'blocked_reason': blockedReason,
    'changelog': changelog?.map((e) => e.toJson()).toList(),
    'description': description,
    'enabled': enabled,
    'homepage': homepage,
    'id': id,
    'index_url': indexUrl,
    'kind': kind,
    'name': name,
    'requires_script': requiresScript,
    'runnable': runnable,
    'script_approved': scriptApproved,
    'script_env': scriptEnv?.map((e) => e).toList(),
    'source': source,
    'source_url': sourceUrl,
    'target': target,
    'update_available': updateAvailable,
    'version': version,
  };
}

class LayoutIn {
  const LayoutIn({this.cols = 4, this.rows = 4});

  factory LayoutIn.fromJson(Map<String, Object?> json) =>
      LayoutIn(cols: readInt(json['cols']) ?? 4, rows: readInt(json['rows']) ?? 4);

  final int cols;
  final int rows;

  Map<String, Object?> toJson() => {'cols': cols, 'rows': rows};
}

class LibraryWatchState {
  const LibraryWatchState({this.detail = '', this.state = ''});

  factory LibraryWatchState.fromJson(Map<String, Object?> json) => LibraryWatchState(
    detail: readString(json['detail']) ?? '',
    state: readString(json['state']) ?? '',
  );

  final String detail;
  final String state;

  Map<String, Object?> toJson() => {'detail': detail, 'state': state};
}

class LicensesResponse {
  const LicensesResponse({this.licenses = const []});

  factory LicensesResponse.fromJson(Map<String, Object?> json) => LicensesResponse(
    licenses: readList(json['licenses'], (e) => readObject(e, LookupOut.fromJson)) ?? const [],
  );

  final List<LookupOut> licenses;

  Map<String, Object?> toJson() => {'licenses': licenses.map((e) => e.toJson()).toList()};
}

/// A labeled link as returned, with any non-http(s) URL blanked.
class LinkRef {
  const LinkRef({this.label = '', this.url = ''});

  factory LinkRef.fromJson(Map<String, Object?> json) =>
      LinkRef(label: readString(json['label']) ?? '', url: readString(json['url']) ?? '');

  final String label;
  final String url;

  Map<String, Object?> toJson() => {'label': label, 'url': url};
}

/// Per-item outcome, mirroring the bulk-update contract.
///
/// A bad id in a batch skips that one item rather than failing the request, so
/// the user keeps the links that were valid.
class LinkResult {
  const LinkResult({this.errors = const [], this.linked = const [], this.parentId = ''});

  factory LinkResult.fromJson(Map<String, Object?> json) => LinkResult(
    errors: readList(json['errors'], (e) => readMap(e, (e) => e)) ?? const [],
    linked: readList(json['linked'], (e) => readString(e)) ?? const [],
    parentId: readString(json['parent_id']) ?? '',
  );

  final List<Map<String, Object?>> errors;
  final List<String> linked;
  final String parentId;

  Map<String, Object?> toJson() => {
    'errors': errors.map((e) => e).toList(),
    'linked': linked.map((e) => e).toList(),
    'parent_id': parentId,
  };
}

/// One linked resource, as built by ``resources._serialize``.
///
/// ``shared_user_ids`` is only added when ``include_shares`` is set (the owner's
/// view), so it is Optional. The same shape is returned by the file/image upload
/// handlers, which build the dict by hand and omit both ``has_thumbnail`` and
/// ``shared_user_ids``.
class LinkedResourceOut {
  const LinkedResourceOut({
    this.categoryId,
    this.hasThumbnail,
    this.id = '',
    this.isImage = false,
    this.name = '',
    this.resourceId = '',
    this.resourceType = '',
    this.sharedUserIds,
    this.sortOrder,
    this.tokenEditable,
    this.visibility,
  });

  factory LinkedResourceOut.fromJson(Map<String, Object?> json) => LinkedResourceOut(
    categoryId: readString(json['category_id']),
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    isImage: readBool(json['is_image']) ?? false,
    name: readString(json['name']) ?? '',
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    sortOrder: readInt(json['sort_order']),
    tokenEditable: readBool(json['token_editable']),
    visibility: readString(json['visibility']),
  );

  final String? categoryId;
  final bool? hasThumbnail;
  final String id;
  final bool isImage;
  final String name;
  final String resourceId;
  final String resourceType;
  final List<String>? sharedUserIds;
  final int? sortOrder;
  final bool? tokenEditable;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'category_id': categoryId,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_image': isImage,
    'name': name,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'sort_order': sortOrder,
    'token_editable': tokenEditable,
    'visibility': visibility,
  };
}

/// A system a book is linked to, or the system a linked book lives in.
class LinkedSystemRef {
  const LinkedSystemRef({
    this.gameType = 'ttrpg',
    this.id = '',
    this.isOnePage = false,
    this.name = '',
  });

  factory LinkedSystemRef.fromJson(Map<String, Object?> json) => LinkedSystemRef(
    gameType: readString(json['game_type']) ?? 'ttrpg',
    id: readString(json['id']) ?? '',
    isOnePage: readBool(json['is_one_page']) ?? false,
    name: readString(json['name']) ?? '',
  );

  final String gameType;
  final String id;
  final bool isOnePage;
  final String name;

  Map<String, Object?> toJson() => {
    'game_type': gameType,
    'id': id,
    'is_one_page': isOnePage,
    'name': name,
  };
}

/// How many OIDC links a link action kept or cleared.
class LinksResponse {
  const LinksResponse({this.links = 0});

  factory LinksResponse.fromJson(Map<String, Object?> json) =>
      LinksResponse(links: readInt(json['links']) ?? 0);

  final int links;

  Map<String, Object?> toJson() => {'links': links};
}

/// One ring-buffer entry, as built by `config._LogEntry.to_dict`.
class LogEntry {
  const LogEntry({
    this.level = '',
    this.logger = '',
    this.message = '',
    this.seq = 0,
    this.timestamp = '',
    this.user,
  });

  factory LogEntry.fromJson(Map<String, Object?> json) => LogEntry(
    level: readString(json['level']) ?? '',
    logger: readString(json['logger']) ?? '',
    message: readString(json['message']) ?? '',
    seq: readInt(json['seq']) ?? 0,
    timestamp: readString(json['timestamp']) ?? '',
    user: readString(json['user']),
  );

  final String level;
  final String logger;
  final String message;
  final int seq;
  final String timestamp;
  final String? user;

  Map<String, Object?> toJson() => {
    'level': level,
    'logger': logger,
    'message': message,
    'seq': seq,
    'timestamp': timestamp,
    'user': user,
  };
}

class LoginRequest {
  const LoginRequest({this.password = '', this.username = ''});

  factory LoginRequest.fromJson(Map<String, Object?> json) => LoginRequest(
    password: readString(json['password']) ?? '',
    username: readString(json['username']) ?? '',
  );

  final String password;
  final String username;

  Map<String, Object?> toJson() => {'password': password, 'username': username};
}

/// Body shared by setup/login/refresh, as built by `issue_login`.
///
/// The refresh token is deliberately absent — it travels only as an HttpOnly
/// cookie, so it must not appear in the schema either.
class LoginResponse {
  const LoginResponse({this.token = '', this.user = const LoginUser()});

  factory LoginResponse.fromJson(Map<String, Object?> json) => LoginResponse(
    token: readString(json['token']) ?? '',
    user: readObject(json['user'], LoginUser.fromJson) ?? const LoginUser(),
  );

  final String token;
  final LoginUser user;

  Map<String, Object?> toJson() => {'token': token, 'user': user.toJson()};
}

/// The abbreviated user block returned by every login-ish endpoint.
class LoginUser {
  const LoginUser({
    this.apiKeysAllowed = false,
    this.displayName,
    this.guestScope,
    this.id = '',
    this.role,
    this.shareLinksAllowed = false,
    this.username = '',
  });

  factory LoginUser.fromJson(Map<String, Object?> json) => LoginUser(
    apiKeysAllowed: readBool(json['api_keys_allowed']) ?? false,
    displayName: readString(json['display_name']),
    guestScope: readString(json['guest_scope']),
    id: readString(json['id']) ?? '',
    role: readString(json['role']),
    shareLinksAllowed: readBool(json['share_links_allowed']) ?? false,
    username: readString(json['username']) ?? '',
  );

  final bool apiKeysAllowed;
  final String? displayName;
  final String? guestScope;
  final String id;
  final String? role;
  final bool shareLinksAllowed;
  final String username;

  Map<String, Object?> toJson() => {
    'api_keys_allowed': apiKeysAllowed,
    'display_name': displayName,
    'guest_scope': guestScope,
    'id': id,
    'role': role,
    'share_links_allowed': shareLinksAllowed,
    'username': username,
  };
}

class LogsResponse {
  const LogsResponse({
    this.entries = const [],
    this.level = '',
    this.limit = 0,
    this.maxSeq = 0,
    this.offset = 0,
    this.total = 0,
    this.user,
    this.users = const [],
  });

  factory LogsResponse.fromJson(Map<String, Object?> json) => LogsResponse(
    entries: readList(json['entries'], (e) => readObject(e, LogEntry.fromJson)) ?? const [],
    level: readString(json['level']) ?? '',
    limit: readInt(json['limit']) ?? 0,
    maxSeq: readInt(json['max_seq']) ?? 0,
    offset: readInt(json['offset']) ?? 0,
    total: readInt(json['total']) ?? 0,
    user: readString(json['user']),
    users: readList(json['users'], (e) => readString(e)) ?? const [],
  );

  final List<LogEntry> entries;
  final String level;
  final int limit;
  final int maxSeq;
  final int offset;
  final int total;
  final String? user;
  final List<String> users;

  Map<String, Object?> toJson() => {
    'entries': entries.map((e) => e.toJson()).toList(),
    'level': level,
    'limit': limit,
    'max_seq': maxSeq,
    'offset': offset,
    'total': total,
    'user': user,
    'users': users.map((e) => e).toList(),
  };
}

class LookupDeleteResponse {
  const LookupDeleteResponse({this.removedUsage = 0, this.status = ''});

  factory LookupDeleteResponse.fromJson(Map<String, Object?> json) => LookupDeleteResponse(
    removedUsage: readInt(json['removed_usage']) ?? 0,
    status: readString(json['status']) ?? '',
  );

  final int removedUsage;
  final String status;

  Map<String, Object?> toJson() => {'removed_usage': removedUsage, 'status': status};
}

/// A flat lookup value — system family, parent system, or license.
class LookupOut {
  const LookupOut({this.id = '', this.isDefault = false, this.name = '', this.sortOrder = 0});

  factory LookupOut.fromJson(Map<String, Object?> json) => LookupOut(
    id: readString(json['id']) ?? '',
    isDefault: readBool(json['is_default']) ?? false,
    name: readString(json['name']) ?? '',
    sortOrder: readInt(json['sort_order']) ?? 0,
  );

  final String id;
  final bool isDefault;
  final String name;
  final int sortOrder;

  Map<String, Object?> toJson() => {
    'id': id,
    'is_default': isDefault,
    'name': name,
    'sort_order': sortOrder,
  };
}

/// `GET /maps/{id}` — map metadata, folder context, and image info.
///
/// Everything from `map_image_info` is nullable by construction: the dict is
/// seeded with `None`s and only filled in when the file could be measured
/// (archives, unreadable files, and PDFs all leave some or all of it None).
class MapDetailResponse {
  const MapDetailResponse({
    this.description,
    this.dpi,
    this.fileSize,
    this.filename = '',
    this.folderPath = '',
    this.folderTags = const [],
    this.grid,
    this.gridHeight,
    this.gridPx,
    this.gridSize,
    this.gridWidth,
    this.hasThumbnail,
    this.id = '',
    this.isArchive = false,
    this.isMissing = false,
    this.isPdf = false,
    this.mapType,
    this.mediaKind = 'image',
    this.pageCount,
    this.pixelHeight,
    this.pixelWidth,
    this.relativePath = '',
    this.sourceSystemId,
    this.tags = const [],
    this.variantKind = '',
    this.variantLabel = '',
    this.variantMainFilename = '',
    this.variantMainId,
    this.variantMainKind = '',
    this.variantMainLabel = '',
    this.variantParentId,
    this.variants = const [],
  });

  factory MapDetailResponse.fromJson(Map<String, Object?> json) => MapDetailResponse(
    description: readString(json['description']),
    dpi: readInt(json['dpi']),
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    folderPath: readString(json['folder_path']) ?? '',
    folderTags: readList(json['folder_tags'], (e) => readString(e)) ?? const [],
    grid: readObject(json['grid'], MapGrid.fromJson),
    gridHeight: readDouble(json['grid_height']),
    gridPx: readDouble(json['grid_px']),
    gridSize: readString(json['grid_size']),
    gridWidth: readDouble(json['grid_width']),
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    isPdf: readBool(json['is_pdf']) ?? false,
    mapType: readString(json['map_type']),
    mediaKind: readString(json['media_kind']) ?? 'image',
    pageCount: readInt(json['page_count']),
    pixelHeight: readInt(json['pixel_height']),
    pixelWidth: readInt(json['pixel_width']),
    relativePath: readString(json['relative_path']) ?? '',
    sourceSystemId: readString(json['source_system_id']),
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    variantKind: readString(json['variant_kind']) ?? '',
    variantLabel: readString(json['variant_label']) ?? '',
    variantMainFilename: readString(json['variant_main_filename']) ?? '',
    variantMainId: readString(json['variant_main_id']),
    variantMainKind: readString(json['variant_main_kind']) ?? '',
    variantMainLabel: readString(json['variant_main_label']) ?? '',
    variantParentId: readString(json['variant_parent_id']),
    variants: readList(json['variants'], (e) => readObject(e, VariantEntry.fromJson)) ?? const [],
  );

  final String? description;
  final int? dpi;
  final int? fileSize;
  final String filename;
  final String folderPath;
  final List<String> folderTags;
  final MapGrid? grid;
  final double? gridHeight;
  final double? gridPx;
  final String? gridSize;
  final double? gridWidth;
  final bool? hasThumbnail;
  final String id;
  final bool isArchive;
  final bool isMissing;
  final bool isPdf;
  final String? mapType;
  final String mediaKind;
  final int? pageCount;
  final int? pixelHeight;
  final int? pixelWidth;
  final String relativePath;
  final String? sourceSystemId;
  final List<String> tags;
  final String variantKind;
  final String variantLabel;
  final String variantMainFilename;
  final String? variantMainId;
  final String variantMainKind;
  final String variantMainLabel;
  final String? variantParentId;
  final List<VariantEntry> variants;

  Map<String, Object?> toJson() => {
    'description': description,
    'dpi': dpi,
    'file_size': fileSize,
    'filename': filename,
    'folder_path': folderPath,
    'folder_tags': folderTags.map((e) => e).toList(),
    'grid': grid?.toJson(),
    'grid_height': gridHeight,
    'grid_px': gridPx,
    'grid_size': gridSize,
    'grid_width': gridWidth,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_archive': isArchive,
    'is_missing': isMissing,
    'is_pdf': isPdf,
    'map_type': mapType,
    'media_kind': mediaKind,
    'page_count': pageCount,
    'pixel_height': pixelHeight,
    'pixel_width': pixelWidth,
    'relative_path': relativePath,
    'source_system_id': sourceSystemId,
    'tags': tags.map((e) => e).toList(),
    'variant_kind': variantKind,
    'variant_label': variantLabel,
    'variant_main_filename': variantMainFilename,
    'variant_main_id': variantMainId,
    'variant_main_kind': variantMainKind,
    'variant_main_label': variantMainLabel,
    'variant_parent_id': variantParentId,
    'variants': variants.map((e) => e.toJson()).toList(),
  };
}

class MapFoldersResponse {
  const MapFoldersResponse({this.folders = const []});

  factory MapFoldersResponse.fromJson(Map<String, Object?> json) => MapFoldersResponse(
    folders: readList(json['folders'], (e) => readObject(e, FolderTagsOut.fromJson)) ?? const [],
  );

  final List<FolderTagsOut> folders;

  Map<String, Object?> toJson() => {'folders': folders.map((e) => e.toJson()).toList()};
}

/// Detected grid dimensions for a map (see `services.media.maps.map_image_info`).
///
/// `cell_px` is only present on the DPI/computed branches — the filename branch
/// omits it, and PDF maps have it stripped — so it is Optional.
///
/// Floats rather than ints: a manual override may carry a fractional cell count
/// for a map that bleeds part of a cell past its grid (issue #125). Inferred
/// grids still come back whole.
class MapGrid {
  const MapGrid({this.cellPx, this.height = 0, this.source = '', this.width = 0});

  factory MapGrid.fromJson(Map<String, Object?> json) => MapGrid(
    cellPx: readDouble(json['cell_px']),
    height: readDouble(json['height']) ?? 0,
    source: readString(json['source']) ?? '',
    width: readDouble(json['width']) ?? 0,
  );

  final double? cellPx;
  final double height;
  final String source;
  final double width;

  Map<String, Object?> toJson() => {
    'cell_px': cellPx,
    'height': height,
    'source': source,
    'width': width,
  };
}

class MapListResponse {
  const MapListResponse({this.maps = const [], this.total = 0});

  factory MapListResponse.fromJson(Map<String, Object?> json) => MapListResponse(
    maps: readList(json['maps'], (e) => readObject(e, MapOut.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<MapOut> maps;
  final int total;

  Map<String, Object?> toJson() => {'maps': maps.map((e) => e.toJson()).toList(), 'total': total};
}

/// One map, as returned by the list endpoint.
///
/// `description`/`map_type`/`file_size`/`has_thumbnail` are declared
/// `default=...` on `GenericMap` rather than NOT NULL, so NULL is still
/// representable (the default applies at insert only, and rows predating a
/// column migration keep NULL) — hence Optional. `is_missing`/`is_archive` are
/// coalesced with `bool(...)` by the handler and stay required.
class MapOut {
  const MapOut({
    this.addedAt,
    this.description,
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.id = '',
    this.isArchive = false,
    this.isMissing = false,
    this.mapType,
    this.relativePath = '',
    this.tags = const [],
    this.variantCount = 0,
    this.variantKinds,
  });

  factory MapOut.fromJson(Map<String, Object?> json) => MapOut(
    addedAt: readString(json['added_at']),
    description: readString(json['description']),
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    mapType: readString(json['map_type']),
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
  );

  final String? addedAt;
  final String? description;
  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String id;
  final bool isArchive;
  final bool isMissing;
  final String? mapType;
  final String relativePath;
  final List<String> tags;
  final int variantCount;
  final List<String>? variantKinds;

  Map<String, Object?> toJson() => {
    'added_at': addedAt,
    'description': description,
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_archive': isArchive,
    'is_missing': isMissing,
    'map_type': mapType,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
    'variant_count': variantCount,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
  };
}

class MapUpdate {
  const MapUpdate({
    this.description,
    this.gridHeight,
    this.gridPx,
    this.gridSize,
    this.gridWidth,
    this.mapType,
    this.tags,
  });

  factory MapUpdate.fromJson(Map<String, Object?> json) => MapUpdate(
    description: readString(json['description']),
    gridHeight: readDouble(json['grid_height']),
    gridPx: readDouble(json['grid_px']),
    gridSize: readString(json['grid_size']),
    gridWidth: readDouble(json['grid_width']),
    mapType: readString(json['map_type']),
    tags: readList(json['tags'], (e) => readString(e)),
  );

  final String? description;
  final double? gridHeight;
  final double? gridPx;
  final String? gridSize;
  final double? gridWidth;
  final String? mapType;
  final List<String>? tags;

  Map<String, Object?> toJson() => {
    'description': description,
    'grid_height': gridHeight,
    'grid_px': gridPx,
    'grid_size': gridSize,
    'grid_width': gridWidth,
    'map_type': mapType,
    'tags': tags?.map((e) => e).toList(),
  };
}

class MemberArtUploadOut {
  const MemberArtUploadOut({this.characterArtPath = ''});

  factory MemberArtUploadOut.fromJson(Map<String, Object?> json) =>
      MemberArtUploadOut(characterArtPath: readString(json['character_art_path']) ?? '');

  final String characterArtPath;

  Map<String, Object?> toJson() => {'character_art_path': characterArtPath};
}

/// ``invite_member`` and ``set_member_role`` — ``{"user_id", "status", "role"}``.
class MemberInviteOut {
  const MemberInviteOut({this.role = '', this.status, this.userId = ''});

  factory MemberInviteOut.fromJson(Map<String, Object?> json) => MemberInviteOut(
    role: readString(json['role']) ?? '',
    status: readString(json['status']),
    userId: readString(json['user_id']) ?? '',
  );

  final String role;
  final String? status;
  final String userId;

  Map<String, Object?> toJson() => {'role': role, 'status': status, 'user_id': userId};
}

/// Returned by both the sheet upload and the blank-sheet duplicate.
class MemberSheetOut {
  const MemberSheetOut({this.characterSheetFilename, this.characterSheetPath = ''});

  factory MemberSheetOut.fromJson(Map<String, Object?> json) => MemberSheetOut(
    characterSheetFilename: readString(json['character_sheet_filename']),
    characterSheetPath: readString(json['character_sheet_path']) ?? '',
  );

  final String? characterSheetFilename;
  final String characterSheetPath;

  Map<String, Object?> toJson() => {
    'character_sheet_filename': characterSheetFilename,
    'character_sheet_path': characterSheetPath,
  };
}

/// ``update_member_status`` — the member's post-update state.
class MemberStatusOut {
  const MemberStatusOut({
    this.characterName,
    this.characterSheetUrl,
    this.status,
    this.userId = '',
  });

  factory MemberStatusOut.fromJson(Map<String, Object?> json) => MemberStatusOut(
    characterName: readString(json['character_name']),
    characterSheetUrl: readString(json['character_sheet_url']),
    status: readString(json['status']),
    userId: readString(json['user_id']) ?? '',
  );

  final String? characterName;
  final String? characterSheetUrl;
  final String? status;
  final String userId;

  Map<String, Object?> toJson() => {
    'character_name': characterName,
    'character_sheet_url': characterSheetUrl,
    'status': status,
    'user_id': userId,
  };
}

class MemberTokenUploadOut {
  const MemberTokenUploadOut({this.characterTokenPath = ''});

  factory MemberTokenUploadOut.fromJson(Map<String, Object?> json) =>
      MemberTokenUploadOut(characterTokenPath: readString(json['character_token_path']) ?? '');

  final String characterTokenPath;

  Map<String, Object?> toJson() => {'character_token_path': characterTokenPath};
}

class MergeBatchOutcome {
  const MergeBatchOutcome({this.detail = '', this.keepId = '', this.ok = false, this.result});

  factory MergeBatchOutcome.fromJson(Map<String, Object?> json) => MergeBatchOutcome(
    detail: readString(json['detail']) ?? '',
    keepId: readString(json['keep_id']) ?? '',
    ok: readBool(json['ok']) ?? false,
    result: readObject(json['result'], MergeResult.fromJson),
  );

  final String detail;
  final String keepId;
  final bool ok;
  final MergeResult? result;

  Map<String, Object?> toJson() => {
    'detail': detail,
    'keep_id': keepId,
    'ok': ok,
    'result': result?.toJson(),
  };
}

class MergeBatchResult {
  const MergeBatchResult({this.failed = 0, this.merged = 0, this.results = const []});

  factory MergeBatchResult.fromJson(Map<String, Object?> json) => MergeBatchResult(
    failed: readInt(json['failed']) ?? 0,
    merged: readInt(json['merged']) ?? 0,
    results:
        readList(json['results'], (e) => readObject(e, MergeBatchOutcome.fromJson)) ?? const [],
  );

  final int failed;
  final int merged;
  final List<MergeBatchOutcome> results;

  Map<String, Object?> toJson() => {
    'failed': failed,
    'merged': merged,
    'results': results.map((e) => e.toJson()).toList(),
  };
}

class MergeFieldChange {
  const MergeFieldChange({this.field = '', this.fromId = '', this.value});

  factory MergeFieldChange.fromJson(Map<String, Object?> json) => MergeFieldChange(
    field: readString(json['field']) ?? '',
    fromId: readString(json['from_id']) ?? '',
    value: json['value'],
  );

  final String field;
  final String fromId;
  final Object? value;

  Map<String, Object?> toJson() => {'field': field, 'from_id': fromId, 'value': value};
}

class MergeFile {
  const MergeFile({
    this.delete = false,
    this.error,
    this.fileDeleted = false,
    this.id = '',
    this.path = '',
  });

  factory MergeFile.fromJson(Map<String, Object?> json) => MergeFile(
    delete: readBool(json['delete']) ?? false,
    error: readString(json['error']),
    fileDeleted: readBool(json['file_deleted']) ?? false,
    id: readString(json['id']) ?? '',
    path: readString(json['path']) ?? '',
  );

  final bool delete;
  final String? error;
  final bool fileDeleted;
  final String id;
  final String path;

  Map<String, Object?> toJson() => {
    'delete': delete,
    'error': error,
    'file_deleted': fileDeleted,
    'id': id,
    'path': path,
  };
}

/// One copy involved in a merge, as it stood before anything moved.
class MergeItem {
  const MergeItem({
    this.createdAt,
    this.fileSize = 0,
    this.filename = '',
    this.hasThumbnail = false,
    this.id = '',
    this.isMissing = false,
    this.pageCount,
    this.referenceCounts = const {},
    this.relativePath = '',
    this.title,
    this.variantCount = 0,
    this.variantParentId,
  });

  factory MergeItem.fromJson(Map<String, Object?> json) => MergeItem(
    createdAt: readString(json['created_at']),
    fileSize: readInt(json['file_size']) ?? 0,
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    isMissing: readBool(json['is_missing']) ?? false,
    pageCount: readInt(json['page_count']),
    referenceCounts: readMap(json['reference_counts'], (e) => readInt(e)) ?? const {},
    relativePath: readString(json['relative_path']) ?? '',
    title: readString(json['title']),
    variantCount: readInt(json['variant_count']) ?? 0,
    variantParentId: readString(json['variant_parent_id']),
  );

  final String? createdAt;
  final int fileSize;
  final String filename;
  final bool hasThumbnail;
  final String id;
  final bool isMissing;
  final int? pageCount;
  final Map<String, int> referenceCounts;
  final String relativePath;
  final String? title;
  final int variantCount;
  final String? variantParentId;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_missing': isMissing,
    'page_count': pageCount,
    'reference_counts': referenceCounts,
    'relative_path': relativePath,
    'title': title,
    'variant_count': variantCount,
    'variant_parent_id': variantParentId,
  };
}

class MergeMetadataResult {
  const MergeMetadataResult({this.skipped = const [], this.updated = const []});

  factory MergeMetadataResult.fromJson(Map<String, Object?> json) => MergeMetadataResult(
    skipped: readList(json['skipped'], (e) => readString(e)) ?? const [],
    updated: readList(json['updated'], (e) => readString(e)) ?? const [],
  );

  final List<String> skipped;
  final List<String> updated;

  Map<String, Object?> toJson() => {
    'skipped': skipped.map((e) => e).toList(),
    'updated': updated.map((e) => e).toList(),
  };
}

class MergeResult {
  const MergeResult({
    this.dryRun = false,
    this.fields = const [],
    this.files = const [],
    this.items = const [],
    this.keepId = '',
    this.keeperPromoted = false,
    this.mergeIds = const [],
    this.references = const {},
    this.resourceType = '',
    this.suggestedKeepId,
    this.tagsAdded = const [],
    this.variantsReparented = 0,
    this.warnings = const [],
  });

  factory MergeResult.fromJson(Map<String, Object?> json) => MergeResult(
    dryRun: readBool(json['dry_run']) ?? false,
    fields: readList(json['fields'], (e) => readObject(e, MergeFieldChange.fromJson)) ?? const [],
    files: readList(json['files'], (e) => readObject(e, MergeFile.fromJson)) ?? const [],
    items: readList(json['items'], (e) => readObject(e, MergeItem.fromJson)) ?? const [],
    keepId: readString(json['keep_id']) ?? '',
    keeperPromoted: readBool(json['keeper_promoted']) ?? false,
    mergeIds: readList(json['merge_ids'], (e) => readString(e)) ?? const [],
    references:
        readMap(json['references'], (e) => readObject(e, ReferenceTally.fromJson)) ?? const {},
    resourceType: readString(json['resource_type']) ?? '',
    suggestedKeepId: readString(json['suggested_keep_id']),
    tagsAdded: readList(json['tags_added'], (e) => readString(e)) ?? const [],
    variantsReparented: readInt(json['variants_reparented']) ?? 0,
    warnings: readList(json['warnings'], (e) => readObject(e, MergeWarning.fromJson)) ?? const [],
  );

  final bool dryRun;
  final List<MergeFieldChange> fields;
  final List<MergeFile> files;
  final List<MergeItem> items;
  final String keepId;
  final bool keeperPromoted;
  final List<String> mergeIds;
  final Map<String, ReferenceTally> references;
  final String resourceType;
  final String? suggestedKeepId;
  final List<String> tagsAdded;
  final int variantsReparented;
  final List<MergeWarning> warnings;

  Map<String, Object?> toJson() => {
    'dry_run': dryRun,
    'fields': fields.map((e) => e.toJson()).toList(),
    'files': files.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e.toJson()).toList(),
    'keep_id': keepId,
    'keeper_promoted': keeperPromoted,
    'merge_ids': mergeIds.map((e) => e).toList(),
    'references': references,
    'resource_type': resourceType,
    'suggested_keep_id': suggestedKeepId,
    'tags_added': tagsAdded.map((e) => e).toList(),
    'variants_reparented': variantsReparented,
    'warnings': warnings.map((e) => e.toJson()).toList(),
  };
}

/// Something the user should know before confirming.
///
/// ``page_mismatch``: bookmarks moving onto a copy with a different page count,
/// which may no longer land on the same content. ``keep_missing``: the kept
/// copy's file is missing. ``read_only``: the files cannot be deleted.
class MergeWarning {
  const MergeWarning({
    this.code = '',
    this.count,
    this.id,
    this.keepPages,
    this.outOfRange,
    this.pages,
  });

  factory MergeWarning.fromJson(Map<String, Object?> json) => MergeWarning(
    code: readString(json['code']) ?? '',
    count: readInt(json['count']),
    id: readString(json['id']),
    keepPages: readInt(json['keep_pages']),
    outOfRange: readInt(json['out_of_range']),
    pages: readInt(json['pages']),
  );

  final String code;
  final int? count;
  final String? id;
  final int? keepPages;
  final int? outOfRange;
  final int? pages;

  Map<String, Object?> toJson() => {
    'code': code,
    'count': count,
    'id': id,
    'keep_pages': keepPages,
    'out_of_range': outOfRange,
    'pages': pages,
  };
}

/// One ranked search candidate (same shape from script and declarative paths).
class MetadataCandidate {
  const MetadataCandidate({this.identity = '', this.label = '', this.score = 0, this.url = ''});

  factory MetadataCandidate.fromJson(Map<String, Object?> json) => MetadataCandidate(
    identity: readString(json['identity']) ?? '',
    label: readString(json['label']) ?? '',
    score: readDouble(json['score']) ?? 0,
    url: readString(json['url']) ?? '',
  );

  final String identity;
  final String label;
  final double score;
  final String url;

  Map<String, Object?> toJson() => {
    'identity': identity,
    'label': label,
    'score': score,
    'url': url,
  };
}

/// One field compared against the resource, from `addons.build_diff`.
class MetadataDiffField {
  const MetadataDiffField({this.current, this.field = '', this.incoming, this.status = ''});

  factory MetadataDiffField.fromJson(Map<String, Object?> json) => MetadataDiffField(
    current: json['current'],
    field: readString(json['field']) ?? '',
    incoming: json['incoming'],
    status: readString(json['status']) ?? '',
  );

  final Object? current;
  final String field;
  final Object? incoming;
  final String status;

  Map<String, Object?> toJson() => {
    'current': current,
    'field': field,
    'incoming': incoming,
    'status': status,
  };
}

class MetadataFetchResponse {
  const MetadataFetchResponse({
    this.attribution = '',
    this.fields = const [],
    this.identity = '',
    this.sourceId = '',
    this.url = '',
  });

  factory MetadataFetchResponse.fromJson(Map<String, Object?> json) => MetadataFetchResponse(
    attribution: readString(json['attribution']) ?? '',
    fields: readList(json['fields'], (e) => readObject(e, MetadataDiffField.fromJson)) ?? const [],
    identity: readString(json['identity']) ?? '',
    sourceId: readString(json['source_id']) ?? '',
    url: readString(json['url']) ?? '',
  );

  final String attribution;
  final List<MetadataDiffField> fields;
  final String identity;
  final String sourceId;
  final String url;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'fields': fields.map((e) => e.toJson()).toList(),
    'identity': identity,
    'source_id': sourceId,
    'url': url,
  };
}

class MetadataSearchResponse {
  const MetadataSearchResponse({this.query = '', this.results = const []});

  factory MetadataSearchResponse.fromJson(Map<String, Object?> json) => MetadataSearchResponse(
    query: readString(json['query']) ?? '',
    results:
        readList(json['results'], (e) => readObject(e, MetadataCandidate.fromJson)) ?? const [],
  );

  final String query;
  final List<MetadataCandidate> results;

  Map<String, Object?> toJson() => {
    'query': query,
    'results': results.map((e) => e.toJson()).toList(),
  };
}

/// One installed add-on able to supply metadata, from `list_sources`.
class MetadataSource {
  const MetadataSource({
    this.attribution,
    this.description,
    this.homepage,
    this.id = '',
    this.name = '',
    this.supportsPaste = false,
  });

  factory MetadataSource.fromJson(Map<String, Object?> json) => MetadataSource(
    attribution: readString(json['attribution']),
    description: readString(json['description']),
    homepage: readString(json['homepage']),
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    supportsPaste: readBool(json['supports_paste']) ?? false,
  );

  final String? attribution;
  final String? description;
  final String? homepage;
  final String id;
  final String name;
  final bool supportsPaste;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'description': description,
    'homepage': homepage,
    'id': id,
    'name': name,
    'supports_paste': supportsPaste,
  };
}

class MetadataSourcesResponse {
  const MetadataSourcesResponse({this.sources = const []});

  factory MetadataSourcesResponse.fromJson(Map<String, Object?> json) => MetadataSourcesResponse(
    sources: readList(json['sources'], (e) => readObject(e, MetadataSource.fromJson)) ?? const [],
  );

  final List<MetadataSource> sources;

  Map<String, Object?> toJson() => {'sources': sources.map((e) => e.toJson()).toList()};
}

class NamingRenameResponse {
  const NamingRenameResponse({this.renamed = const [], this.skipped = const []});

  factory NamingRenameResponse.fromJson(Map<String, Object?> json) => NamingRenameResponse(
    renamed: readList(json['renamed'], (e) => readObject(e, RenamedItem.fromJson)) ?? const [],
    skipped: readList(json['skipped'], (e) => readObject(e, SkippedItem.fromJson)) ?? const [],
  );

  final List<RenamedItem> renamed;
  final List<SkippedItem> skipped;

  Map<String, Object?> toJson() => {
    'renamed': renamed.map((e) => e.toJson()).toList(),
    'skipped': skipped.map((e) => e.toJson()).toList(),
  };
}

class OpdsFeedUrl {
  const OpdsFeedUrl({this.url = '', this.version = ''});

  factory OpdsFeedUrl.fromJson(Map<String, Object?> json) =>
      OpdsFeedUrl(url: readString(json['url']) ?? '', version: readString(json['version']) ?? '');

  final String url;
  final String version;

  Map<String, Object?> toJson() => {'url': url, 'version': version};
}

class OpdsStatusResponse {
  const OpdsStatusResponse({this.feedUrl, this.feedUrls, this.hasToken, this.opdsEnabled = false});

  factory OpdsStatusResponse.fromJson(Map<String, Object?> json) => OpdsStatusResponse(
    feedUrl: readString(json['feed_url']),
    feedUrls: readList(json['feed_urls'], (e) => readObject(e, OpdsFeedUrl.fromJson)),
    hasToken: readBool(json['has_token']),
    opdsEnabled: readBool(json['opds_enabled']) ?? false,
  );

  final String? feedUrl;
  final List<OpdsFeedUrl>? feedUrls;
  final bool? hasToken;
  final bool opdsEnabled;

  Map<String, Object?> toJson() => {
    'feed_url': feedUrl,
    'feed_urls': feedUrls?.map((e) => e.toJson()).toList(),
    'has_token': hasToken,
    'opds_enabled': opdsEnabled,
  };
}

class OwnerTokenUploadOut {
  const OwnerTokenUploadOut({this.ownerTokenPath = ''});

  factory OwnerTokenUploadOut.fromJson(Map<String, Object?> json) =>
      OwnerTokenUploadOut(ownerTokenPath: readString(json['owner_token_path']) ?? '');

  final String ownerTokenPath;

  Map<String, Object?> toJson() => {'owner_token_path': ownerTokenPath};
}

class PackListResponse {
  const PackListResponse({this.packs = const []});

  factory PackListResponse.fromJson(Map<String, Object?> json) => PackListResponse(
    packs: readList(json['packs'], (e) => readObject(e, PackSummary.fromJson)) ?? const [],
  );

  final List<PackSummary> packs;

  Map<String, Object?> toJson() => {'packs': packs.map((e) => e.toJson()).toList()};
}

/// An installed content pack, with the credit it must be shown under.
class PackSummary {
  const PackSummary({
    this.attribution = '',
    this.description = '',
    this.entryCount = 0,
    this.license = '',
    this.licenseUrl = '',
    this.name = '',
    this.packId = '',
    this.schemaId = '',
    this.sourceUrl = '',
    this.version = '',
  });

  factory PackSummary.fromJson(Map<String, Object?> json) => PackSummary(
    attribution: readString(json['attribution']) ?? '',
    description: readString(json['description']) ?? '',
    entryCount: readInt(json['entry_count']) ?? 0,
    license: readString(json['license']) ?? '',
    licenseUrl: readString(json['license_url']) ?? '',
    name: readString(json['name']) ?? '',
    packId: readString(json['pack_id']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    sourceUrl: readString(json['source_url']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final String attribution;
  final String description;
  final int entryCount;
  final String license;
  final String licenseUrl;
  final String name;
  final String packId;
  final String schemaId;
  final String sourceUrl;
  final String version;

  Map<String, Object?> toJson() => {
    'attribution': attribution,
    'description': description,
    'entry_count': entryCount,
    'license': license,
    'license_url': licenseUrl,
    'name': name,
    'pack_id': packId,
    'schema_id': schemaId,
    'source_url': sourceUrl,
    'version': version,
  };
}

class ParentSystemsResponse {
  const ParentSystemsResponse({this.parentSystems = const []});

  factory ParentSystemsResponse.fromJson(Map<String, Object?> json) => ParentSystemsResponse(
    parentSystems:
        readList(json['parent_systems'], (e) => readObject(e, LookupOut.fromJson)) ?? const [],
  );

  final List<LookupOut> parentSystems;

  Map<String, Object?> toJson() => {
    'parent_systems': parentSystems.map((e) => e.toJson()).toList(),
  };
}

class PasswordChange {
  const PasswordChange({this.currentPassword = '', this.newPassword = ''});

  factory PasswordChange.fromJson(Map<String, Object?> json) => PasswordChange(
    currentPassword: readString(json['current_password']) ?? '',
    newPassword: readString(json['new_password']) ?? '',
  );

  final String currentPassword;
  final String newPassword;

  Map<String, Object?> toJson() => {
    'current_password': currentPassword,
    'new_password': newPassword,
  };
}

class PinOut {
  const PinOut({this.collection = '', this.id = '', this.target = ''});

  factory PinOut.fromJson(Map<String, Object?> json) => PinOut(
    collection: readString(json['collection']) ?? '',
    id: readString(json['id']) ?? '',
    target: readString(json['target']) ?? '',
  );

  final String collection;
  final String id;
  final String target;

  Map<String, Object?> toJson() => {'collection': collection, 'id': id, 'target': target};
}

class PinsResponse {
  const PinsResponse({this.pins = const []});

  factory PinsResponse.fromJson(Map<String, Object?> json) =>
      PinsResponse(pins: readList(json['pins'], (e) => readObject(e, PinOut.fromJson)) ?? const []);

  final List<PinOut> pins;

  Map<String, Object?> toJson() => {'pins': pins.map((e) => e.toJson()).toList()};
}

/// Which part of a portrait a frame shows.
///
/// ``x`` and ``y`` are the focus point, as percentages across and down the
/// image; ``zoom`` magnifies about it. A frame of any shape keeps the focus
/// point in view, so one choice serves the square header, the list's card and
/// a tall panel on the sheet alike.
class PortraitCrop {
  const PortraitCrop({this.x = 50.0, this.y = 50.0, this.zoom = 1.0});

  factory PortraitCrop.fromJson(Map<String, Object?> json) => PortraitCrop(
    x: readDouble(json['x']) ?? 50.0,
    y: readDouble(json['y']) ?? 50.0,
    zoom: readDouble(json['zoom']) ?? 1.0,
  );

  final double x;
  final double y;
  final double zoom;

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'zoom': zoom};
}

class PortraitResponse {
  const PortraitResponse({this.portraitPath = '', this.portraitVersion});

  factory PortraitResponse.fromJson(Map<String, Object?> json) => PortraitResponse(
    portraitPath: readString(json['portrait_path']) ?? '',
    portraitVersion: readInt(json['portrait_version']),
  );

  final String portraitPath;
  final int? portraitVersion;

  Map<String, Object?> toJson() => {
    'portrait_path': portraitPath,
    'portrait_version': portraitVersion,
  };
}

/// Echoes the stored values, which are all nullable columns.
class PreferencesResponse {
  const PreferencesResponse({
    this.allowExplicit,
    this.displayName,
    this.email,
    this.explicitLocked = false,
    this.sidebarStats,
  });

  factory PreferencesResponse.fromJson(Map<String, Object?> json) => PreferencesResponse(
    allowExplicit: readBool(json['allow_explicit']),
    displayName: readString(json['display_name']),
    email: readString(json['email']),
    explicitLocked: readBool(json['explicit_locked']) ?? false,
    sidebarStats: readList(json['sidebar_stats'], (e) => readString(e)),
  );

  final bool? allowExplicit;
  final String? displayName;
  final String? email;
  final bool explicitLocked;
  final List<String>? sidebarStats;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'display_name': displayName,
    'email': email,
    'explicit_locked': explicitLocked,
    'sidebar_stats': sidebarStats?.map((e) => e).toList(),
  };
}

class PreferencesUpdate {
  const PreferencesUpdate({this.allowExplicit, this.displayName, this.email, this.sidebarStats});

  factory PreferencesUpdate.fromJson(Map<String, Object?> json) => PreferencesUpdate(
    allowExplicit: readBool(json['allow_explicit']),
    displayName: readString(json['display_name']),
    email: readString(json['email']),
    sidebarStats: readList(json['sidebar_stats'], (e) => readString(e)),
  );

  final bool? allowExplicit;
  final String? displayName;
  final String? email;
  final List<String>? sidebarStats;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'display_name': displayName,
    'email': email,
    'sidebar_stats': sidebarStats?.map((e) => e).toList(),
  };
}

class PreviewRequest {
  const PreviewRequest({this.path = '', this.pattern});

  factory PreviewRequest.fromJson(Map<String, Object?> json) =>
      PreviewRequest(path: readString(json['path']) ?? '', pattern: readString(json['pattern']));

  final String path;
  final String? pattern;

  Map<String, Object?> toJson() => {'path': path, 'pattern': pattern};
}

class PreviewResponse {
  const PreviewResponse({
    this.path = '',
    this.pattern = '',
    this.renderable = false,
    this.rows = const [],
    this.total = 0,
    this.truncated = false,
    this.writable = false,
  });

  factory PreviewResponse.fromJson(Map<String, Object?> json) => PreviewResponse(
    path: readString(json['path']) ?? '',
    pattern: readString(json['pattern']) ?? '',
    renderable: readBool(json['renderable']) ?? false,
    rows: readList(json['rows'], (e) => readObject(e, PreviewRow.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
    truncated: readBool(json['truncated']) ?? false,
    writable: readBool(json['writable']) ?? false,
  );

  final String path;
  final String pattern;
  final bool renderable;
  final List<PreviewRow> rows;
  final int total;
  final bool truncated;
  final bool writable;

  Map<String, Object?> toJson() => {
    'path': path,
    'pattern': pattern,
    'renderable': renderable,
    'rows': rows.map((e) => e.toJson()).toList(),
    'total': total,
    'truncated': truncated,
    'writable': writable,
  };
}

class PreviewRow {
  const PreviewRow({
    this.filename = '',
    this.id = '',
    this.longPath = false,
    this.missing = const [],
    this.pathLength = 0,
    this.proposed,
    this.read,
    this.readsBack = true,
    this.relativePath,
    this.renameStatus = '',
    this.title,
    this.titleStatus = '',
  });

  factory PreviewRow.fromJson(Map<String, Object?> json) => PreviewRow(
    filename: readString(json['filename']) ?? '',
    id: readString(json['id']) ?? '',
    longPath: readBool(json['long_path']) ?? false,
    missing: readList(json['missing'], (e) => readString(e)) ?? const [],
    pathLength: readInt(json['path_length']) ?? 0,
    proposed: readString(json['proposed']),
    read: readMap(json['read'], (e) => e),
    readsBack: readBool(json['reads_back']) ?? true,
    relativePath: readString(json['relative_path']),
    renameStatus: readString(json['rename_status']) ?? '',
    title: readString(json['title']),
    titleStatus: readString(json['title_status']) ?? '',
  );

  final String filename;
  final String id;
  final bool longPath;
  final List<String> missing;
  final int pathLength;
  final String? proposed;
  final Map<String, Object?>? read;
  final bool readsBack;
  final String? relativePath;
  final String renameStatus;
  final String? title;
  final String titleStatus;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'id': id,
    'long_path': longPath,
    'missing': missing.map((e) => e).toList(),
    'path_length': pathLength,
    'proposed': proposed,
    'read': read,
    'reads_back': readsBack,
    'relative_path': relativePath,
    'rename_status': renameStatus,
    'title': title,
    'title_status': titleStatus,
  };
}

/// A publisher on a game system: a name with an optional link.
///
/// Mirrors ``systems._schemas.PublisherEntry`` (the request-side model) for use
/// by the response models that surface the ``publishers`` column. A link that
/// is not http(s) comes back blank (see ``_link_urls``).
class PublisherRef {
  const PublisherRef({this.name = '', this.url = ''});

  factory PublisherRef.fromJson(Map<String, Object?> json) =>
      PublisherRef(name: readString(json['name']) ?? '', url: readString(json['url']) ?? '');

  final String name;
  final String url;

  Map<String, Object?> toJson() => {'name': name, 'url': url};
}

/// Rows moved to the keeper, and rows dropped because it already had them.
class ReferenceTally {
  const ReferenceTally({this.deduplicated = 0, this.moved = 0});

  factory ReferenceTally.fromJson(Map<String, Object?> json) => ReferenceTally(
    deduplicated: readInt(json['deduplicated']) ?? 0,
    moved: readInt(json['moved']) ?? 0,
  );

  final int deduplicated;
  final int moved;

  Map<String, Object?> toJson() => {'deduplicated': deduplicated, 'moved': moved};
}

class RefreshIndexResponse {
  const RefreshIndexResponse({this.count = 0, this.errors, this.status = ''});

  factory RefreshIndexResponse.fromJson(Map<String, Object?> json) => RefreshIndexResponse(
    count: readInt(json['count']) ?? 0,
    errors: readList(json['errors'], (e) => readMap(e, (e) => e)),
    status: readString(json['status']) ?? '',
  );

  final int count;
  final List<Map<String, Object?>>? errors;
  final String status;

  Map<String, Object?> toJson() => {
    'count': count,
    'errors': errors?.map((e) => e).toList(),
    'status': status,
  };
}

class RenamedItem {
  const RenamedItem({this.from = '', this.id = '', this.to = ''});

  factory RenamedItem.fromJson(Map<String, Object?> json) => RenamedItem(
    from: readString(json['from']) ?? '',
    id: readString(json['id']) ?? '',
    to: readString(json['to']) ?? '',
  );

  final String from;
  final String id;
  final String to;

  Map<String, Object?> toJson() => {'from': from, 'id': id, 'to': to};
}

/// Body for POST /rescan.
///
/// scope restricts the rescan to a subtree relative to the library root, e.g.
/// "books/D&D 5e/adventure" or "maps/Forests".  Omitted = whole library.
/// metadata_mode controls sidecar metadata re-application on already-indexed books.
class RescanRequest {
  const RescanRequest({this.metadataMode = 'new', this.scope});

  factory RescanRequest.fromJson(Map<String, Object?> json) => RescanRequest(
    metadataMode: readString(json['metadata_mode']) ?? 'new',
    scope: readString(json['scope']),
  );

  final String metadataMode;
  final String? scope;

  Map<String, Object?> toJson() => {'metadata_mode': metadataMode, 'scope': scope};
}

class ResolveResponse {
  const ResolveResponse({this.entries = const {}});

  factory ResolveResponse.fromJson(Map<String, Object?> json) => ResolveResponse(
    entries: readMap(json['entries'], (e) => readObject(e, ResolvedEntry.fromJson)) ?? const {},
  );

  final Map<String, ResolvedEntry> entries;

  Map<String, Object?> toJson() => {'entries': entries};
}

/// An entry resolved from a character's reference.
///
/// ``missing`` is true when the reference points at something no installed pack
/// provides — the pack was removed, or the character came from another server.
/// The sheet still renders; it shows what the character stored.
class ResolvedEntry {
  const ResolvedEntry({
    this.contentType = '',
    this.data,
    this.entryId = '',
    this.missing = false,
    this.name = '',
    this.source,
  });

  factory ResolvedEntry.fromJson(Map<String, Object?> json) => ResolvedEntry(
    contentType: readString(json['content_type']) ?? '',
    data: readMap(json['data'], (e) => e),
    entryId: readString(json['entry_id']) ?? '',
    missing: readBool(json['missing']) ?? false,
    name: readString(json['name']) ?? '',
    source: readString(json['source']),
  );

  final String contentType;
  final Map<String, Object?>? data;
  final String entryId;
  final bool missing;
  final String name;
  final String? source;

  Map<String, Object?> toJson() => {
    'content_type': contentType,
    'data': data,
    'entry_id': entryId,
    'missing': missing,
    'name': name,
    'source': source,
  };
}

class ResourceAdd {
  const ResourceAdd({
    this.categoryId,
    this.resourceId = '',
    this.resourceType = '',
    this.sharedUserIds,
    this.visibility = 'gm',
  });

  factory ResourceAdd.fromJson(Map<String, Object?> json) => ResourceAdd(
    categoryId: readString(json['category_id']),
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    visibility: readString(json['visibility']) ?? 'gm',
  );

  final String? categoryId;
  final String resourceId;
  final String resourceType;
  final List<String>? sharedUserIds;
  final String visibility;

  Map<String, Object?> toJson() => {
    'category_id': categoryId,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'visibility': visibility,
  };
}

class ResourceBulkAdd {
  const ResourceBulkAdd({this.resources = const []});

  factory ResourceBulkAdd.fromJson(Map<String, Object?> json) => ResourceBulkAdd(
    resources: readList(json['resources'], (e) => readObject(e, ResourceAdd.fromJson)) ?? const [],
  );

  final List<ResourceAdd> resources;

  Map<String, Object?> toJson() => {'resources': resources.map((e) => e.toJson()).toList()};
}

class ResourceGroupOrder {
  const ResourceGroupOrder({this.orderedKeys = const []});

  factory ResourceGroupOrder.fromJson(Map<String, Object?> json) => ResourceGroupOrder(
    orderedKeys: readList(json['ordered_keys'], (e) => readString(e)) ?? const [],
  );

  final List<String> orderedKeys;

  Map<String, Object?> toJson() => {'ordered_keys': orderedKeys.map((e) => e).toList()};
}

/// ``set_resource_group_order`` — the ack plus the cleaned key list.
class ResourceGroupOrderOut {
  const ResourceGroupOrderOut({this.ok = false, this.resourceGroupOrder = const []});

  factory ResourceGroupOrderOut.fromJson(Map<String, Object?> json) => ResourceGroupOrderOut(
    ok: readBool(json['ok']) ?? false,
    resourceGroupOrder: readList(json['resource_group_order'], (e) => readString(e)) ?? const [],
  );

  final bool ok;
  final List<String> resourceGroupOrder;

  Map<String, Object?> toJson() => {
    'ok': ok,
    'resource_group_order': resourceGroupOrder.map((e) => e).toList(),
  };
}

class ResourceReorder {
  const ResourceReorder({this.orderedIds = const []});

  factory ResourceReorder.fromJson(Map<String, Object?> json) =>
      ResourceReorder(orderedIds: readList(json['ordered_ids'], (e) => readString(e)) ?? const []);

  final List<String> orderedIds;

  Map<String, Object?> toJson() => {'ordered_ids': orderedIds.map((e) => e).toList()};
}

/// One book/map/token/audio hit from ``search_resources_global``.
class ResourceSearchHit {
  const ResourceSearchHit({
    this.hasThumbnail,
    this.name = '',
    this.resourceId = '',
    this.resourceType = '',
    this.subtitle = '',
    this.variantKind = '',
    this.variantLabel = '',
    this.variants = const [],
  });

  factory ResourceSearchHit.fromJson(Map<String, Object?> json) => ResourceSearchHit(
    hasThumbnail: readBool(json['has_thumbnail']),
    name: readString(json['name']) ?? '',
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    subtitle: readString(json['subtitle']) ?? '',
    variantKind: readString(json['variant_kind']) ?? '',
    variantLabel: readString(json['variant_label']) ?? '',
    variants:
        readList(json['variants'], (e) => readObject(e, ResourceSearchVariant.fromJson)) ??
        const [],
  );

  final bool? hasThumbnail;
  final String name;
  final String resourceId;
  final String resourceType;
  final String subtitle;
  final String variantKind;
  final String variantLabel;
  final List<ResourceSearchVariant> variants;

  Map<String, Object?> toJson() => {
    'has_thumbnail': hasThumbnail,
    'name': name,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'subtitle': subtitle,
    'variant_kind': variantKind,
    'variant_label': variantLabel,
    'variants': variants.map((e) => e.toJson()).toList(),
  };
}

/// One other version of a search hit — a gridless cut, a recolour, a remix.
///
/// Carries only what a picker needs to offer the choice; the row itself already
/// supplies the folder and the rest of the context.
class ResourceSearchVariant {
  const ResourceSearchVariant({
    this.hasThumbnail,
    this.name = '',
    this.resourceId = '',
    this.resourceType = '',
    this.variantKind = '',
    this.variantLabel = '',
  });

  factory ResourceSearchVariant.fromJson(Map<String, Object?> json) => ResourceSearchVariant(
    hasThumbnail: readBool(json['has_thumbnail']),
    name: readString(json['name']) ?? '',
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    variantKind: readString(json['variant_kind']) ?? '',
    variantLabel: readString(json['variant_label']) ?? '',
  );

  final bool? hasThumbnail;
  final String name;
  final String resourceId;
  final String resourceType;
  final String variantKind;
  final String variantLabel;

  Map<String, Object?> toJson() => {
    'has_thumbnail': hasThumbnail,
    'name': name,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'variant_kind': variantKind,
    'variant_label': variantLabel,
  };
}

class ResourceUpdate {
  const ResourceUpdate({this.categoryId, this.sharedUserIds, this.visibility});

  factory ResourceUpdate.fromJson(Map<String, Object?> json) => ResourceUpdate(
    categoryId: readString(json['category_id']),
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    visibility: readString(json['visibility']),
  );

  final String? categoryId;
  final List<String>? sharedUserIds;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'category_id': categoryId,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'visibility': visibility,
  };
}

class RevokeOtherSessionsResponse {
  const RevokeOtherSessionsResponse({this.keptCurrent = false, this.ok = false, this.revoked = 0});

  factory RevokeOtherSessionsResponse.fromJson(Map<String, Object?> json) =>
      RevokeOtherSessionsResponse(
        keptCurrent: readBool(json['kept_current']) ?? false,
        ok: readBool(json['ok']) ?? false,
        revoked: readInt(json['revoked']) ?? 0,
      );

  final bool keptCurrent;
  final bool ok;
  final int revoked;

  Map<String, Object?> toJson() => {'kept_current': keptCurrent, 'ok': ok, 'revoked': revoked};
}

/// One preset, as built by `core._serialize`.
///
/// `scope` and `name` are NOT NULL columns; `state` and `is_default` are
/// coalesced by the serializer (`f.state or {}`, `bool(f.is_default)`), so all
/// four stay required even though the columns only carry a `default=`.
class SavedFilterOut {
  const SavedFilterOut({
    this.id = '',
    this.isDefault = false,
    this.name = '',
    this.scope = '',
    this.state = const {},
  });

  factory SavedFilterOut.fromJson(Map<String, Object?> json) => SavedFilterOut(
    id: readString(json['id']) ?? '',
    isDefault: readBool(json['is_default']) ?? false,
    name: readString(json['name']) ?? '',
    scope: readString(json['scope']) ?? '',
    state: readMap(json['state'], (e) => e) ?? const {},
  );

  final String id;
  final bool isDefault;
  final String name;
  final String scope;
  final Map<String, Object?> state;

  Map<String, Object?> toJson() => {
    'id': id,
    'is_default': isDefault,
    'name': name,
    'scope': scope,
    'state': state,
  };
}

class SavedFiltersResponse {
  const SavedFiltersResponse({this.filters = const []});

  factory SavedFiltersResponse.fromJson(Map<String, Object?> json) => SavedFiltersResponse(
    filters: readList(json['filters'], (e) => readObject(e, SavedFilterOut.fromJson)) ?? const [],
  );

  final List<SavedFilterOut> filters;

  Map<String, Object?> toJson() => {'filters': filters.map((e) => e.toJson()).toList()};
}

class ScanStatus {
  const ScanStatus({
    this.accuracy,
    this.error,
    this.finishedAt,
    this.groupsFound = 0,
    this.heartbeat,
    this.phase,
    this.resourceType,
    this.running = false,
    this.scanId,
    this.scanned = 0,
    this.startedAt,
    this.total = 0,
  });

  factory ScanStatus.fromJson(Map<String, Object?> json) => ScanStatus(
    accuracy: readString(json['accuracy']),
    error: readString(json['error']),
    finishedAt: readString(json['finished_at']),
    groupsFound: readInt(json['groups_found']) ?? 0,
    heartbeat: readString(json['heartbeat']),
    phase: readString(json['phase']),
    resourceType: readString(json['resource_type']),
    running: readBool(json['running']) ?? false,
    scanId: readString(json['scan_id']),
    scanned: readInt(json['scanned']) ?? 0,
    startedAt: readString(json['started_at']),
    total: readInt(json['total']) ?? 0,
  );

  final String? accuracy;
  final String? error;
  final String? finishedAt;
  final int groupsFound;
  final String? heartbeat;
  final String? phase;
  final String? resourceType;
  final bool running;
  final String? scanId;
  final int scanned;
  final String? startedAt;
  final int total;

  Map<String, Object?> toJson() => {
    'accuracy': accuracy,
    'error': error,
    'finished_at': finishedAt,
    'groups_found': groupsFound,
    'heartbeat': heartbeat,
    'phase': phase,
    'resource_type': resourceType,
    'running': running,
    'scan_id': scanId,
    'scanned': scanned,
    'started_at': startedAt,
    'total': total,
  };
}

/// Live scan state, mirroring `services.library_scan.runner.DEFAULT_STATUS`.
///
/// The counters are Optional because the payload can come back from Valkey,
/// where a status blob written by an older build may predate a counter that was
/// added since; a strict model would raise on those. `phase` and `ocr_current`
/// are None whenever no scan is in flight, which is the common case.
class ScanStatusResponse {
  const ScanStatusResponse({
    this.heartbeat,
    this.indexed,
    this.kind,
    this.newAudio,
    this.newBooks,
    this.newMaps,
    this.newModels,
    this.newTokens,
    this.ocrCurrent,
    this.ocrDone,
    this.phase,
    this.running = false,
    this.scannedAudio,
    this.scannedBooks,
    this.scannedMaps,
    this.scannedModels,
    this.scannedTokens,
    this.stepDone,
    this.stepTotal,
    this.thumbsCurrent,
    this.thumbsDone,
    this.toIndex,
    this.totalAudio,
    this.totalBooks,
    this.totalMaps,
    this.totalModels,
    this.totalOcr,
    this.totalThumbs,
    this.totalTokens,
    this.updatedBooks,
  });

  factory ScanStatusResponse.fromJson(Map<String, Object?> json) => ScanStatusResponse(
    heartbeat: readString(json['heartbeat']),
    indexed: readInt(json['indexed']),
    kind: readString(json['kind']),
    newAudio: readInt(json['new_audio']),
    newBooks: readInt(json['new_books']),
    newMaps: readInt(json['new_maps']),
    newModels: readInt(json['new_models']),
    newTokens: readInt(json['new_tokens']),
    ocrCurrent: readString(json['ocr_current']),
    ocrDone: readInt(json['ocr_done']),
    phase: readString(json['phase']),
    running: readBool(json['running']) ?? false,
    scannedAudio: readInt(json['scanned_audio']),
    scannedBooks: readInt(json['scanned_books']),
    scannedMaps: readInt(json['scanned_maps']),
    scannedModels: readInt(json['scanned_models']),
    scannedTokens: readInt(json['scanned_tokens']),
    stepDone: readInt(json['step_done']),
    stepTotal: readInt(json['step_total']),
    thumbsCurrent: readString(json['thumbs_current']),
    thumbsDone: readInt(json['thumbs_done']),
    toIndex: readInt(json['to_index']),
    totalAudio: readInt(json['total_audio']),
    totalBooks: readInt(json['total_books']),
    totalMaps: readInt(json['total_maps']),
    totalModels: readInt(json['total_models']),
    totalOcr: readInt(json['total_ocr']),
    totalThumbs: readInt(json['total_thumbs']),
    totalTokens: readInt(json['total_tokens']),
    updatedBooks: readInt(json['updated_books']),
  );

  final String? heartbeat;
  final int? indexed;
  final String? kind;
  final int? newAudio;
  final int? newBooks;
  final int? newMaps;
  final int? newModels;
  final int? newTokens;
  final String? ocrCurrent;
  final int? ocrDone;
  final String? phase;
  final bool running;
  final int? scannedAudio;
  final int? scannedBooks;
  final int? scannedMaps;
  final int? scannedModels;
  final int? scannedTokens;
  final int? stepDone;
  final int? stepTotal;
  final String? thumbsCurrent;
  final int? thumbsDone;
  final int? toIndex;
  final int? totalAudio;
  final int? totalBooks;
  final int? totalMaps;
  final int? totalModels;
  final int? totalOcr;
  final int? totalThumbs;
  final int? totalTokens;
  final int? updatedBooks;

  Map<String, Object?> toJson() => {
    'heartbeat': heartbeat,
    'indexed': indexed,
    'kind': kind,
    'new_audio': newAudio,
    'new_books': newBooks,
    'new_maps': newMaps,
    'new_models': newModels,
    'new_tokens': newTokens,
    'ocr_current': ocrCurrent,
    'ocr_done': ocrDone,
    'phase': phase,
    'running': running,
    'scanned_audio': scannedAudio,
    'scanned_books': scannedBooks,
    'scanned_maps': scannedMaps,
    'scanned_models': scannedModels,
    'scanned_tokens': scannedTokens,
    'step_done': stepDone,
    'step_total': stepTotal,
    'thumbs_current': thumbsCurrent,
    'thumbs_done': thumbsDone,
    'to_index': toIndex,
    'total_audio': totalAudio,
    'total_books': totalBooks,
    'total_maps': totalMaps,
    'total_models': totalModels,
    'total_ocr': totalOcr,
    'total_thumbs': totalThumbs,
    'total_tokens': totalTokens,
    'updated_books': updatedBooks,
  };
}

class ScanTriggerResult {
  const ScanTriggerResult({this.status = ''});

  factory ScanTriggerResult.fromJson(Map<String, Object?> json) =>
      ScanTriggerResult(status: readString(json['status']) ?? '');

  final String status;

  Map<String, Object?> toJson() => {'status': status};
}

/// The campaign schedule. ``definition`` is a free-form JSON column, and is
/// null when no schedule row exists.
class ScheduleOut {
  const ScheduleOut({this.definition, this.enabled = false, this.nextSessions = const []});

  factory ScheduleOut.fromJson(Map<String, Object?> json) => ScheduleOut(
    definition: readMap(json['definition'], (e) => e),
    enabled: readBool(json['enabled']) ?? false,
    nextSessions: readList(json['next_sessions'], (e) => readString(e)) ?? const [],
  );

  final Map<String, Object?>? definition;
  final bool enabled;
  final List<String> nextSessions;

  Map<String, Object?> toJson() => {
    'definition': definition,
    'enabled': enabled,
    'next_sessions': nextSessions.map((e) => e).toList(),
  };
}

class ScheduleUpsert {
  const ScheduleUpsert({
    this.biweeklyReference,
    this.customDates,
    this.days = const [],
    this.enabled = true,
    this.frequency = 'weekly',
    this.monthlyWeek,
    this.rotation,
    this.rotationReference,
    this.timeLocal,
    this.timeUtc,
    this.timezone,
  });

  factory ScheduleUpsert.fromJson(Map<String, Object?> json) => ScheduleUpsert(
    biweeklyReference: readString(json['biweekly_reference']),
    customDates: readList(json['custom_dates'], (e) => readString(e)),
    days: readList(json['days'], (e) => readInt(e)) ?? const [],
    enabled: readBool(json['enabled']) ?? true,
    frequency: readString(json['frequency']) ?? 'weekly',
    monthlyWeek: readInt(json['monthly_week']),
    rotation: readList(json['rotation'], (e) => readList(e, (e) => readInt(e))),
    rotationReference: readString(json['rotation_reference']),
    timeLocal: readString(json['time_local']),
    timeUtc: readString(json['time_utc']),
    timezone: readString(json['timezone']),
  );

  final String? biweeklyReference;
  final List<String>? customDates;
  final List<int> days;
  final bool enabled;
  final String frequency;
  final int? monthlyWeek;
  final List<List<int>>? rotation;
  final String? rotationReference;
  final String? timeLocal;
  final String? timeUtc;
  final String? timezone;

  Map<String, Object?> toJson() => {
    'biweekly_reference': biweeklyReference,
    'custom_dates': customDates?.map((e) => e).toList(),
    'days': days.map((e) => e).toList(),
    'enabled': enabled,
    'frequency': frequency,
    'monthly_week': monthlyWeek,
    'rotation': rotation?.map((e) => e.map((e) => e).toList()).toList(),
    'rotation_reference': rotationReference,
    'time_local': timeLocal,
    'time_utc': timeUtc,
    'timezone': timezone,
  };
}

/// A schema with its validated document, for rendering a sheet.
class SchemaDetail {
  const SchemaDetail({
    this.characterCount = 0,
    this.description = '',
    this.document,
    this.id = '',
    this.isCommunity = false,
    this.name = '',
    this.schemaId = '',
    this.serverWide = false,
    this.sourceId,
    this.sourceUrl,
    this.sourceVersion,
    this.system = '',
    this.version = '',
  });

  factory SchemaDetail.fromJson(Map<String, Object?> json) => SchemaDetail(
    characterCount: readInt(json['character_count']) ?? 0,
    description: readString(json['description']) ?? '',
    document: readMap(json['document'], (e) => e),
    id: readString(json['id']) ?? '',
    isCommunity: readBool(json['is_community']) ?? false,
    name: readString(json['name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    serverWide: readBool(json['server_wide']) ?? false,
    sourceId: readString(json['source_id']),
    sourceUrl: readString(json['source_url']),
    sourceVersion: readString(json['source_version']),
    system: readString(json['system']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final int characterCount;
  final String description;
  final Map<String, Object?>? document;
  final String id;
  final bool isCommunity;
  final String name;
  final String schemaId;
  final bool serverWide;
  final String? sourceId;
  final String? sourceUrl;
  final String? sourceVersion;
  final String system;
  final String version;

  Map<String, Object?> toJson() => {
    'character_count': characterCount,
    'description': description,
    'document': document,
    'id': id,
    'is_community': isCommunity,
    'name': name,
    'schema_id': schemaId,
    'server_wide': serverWide,
    'source_id': sourceId,
    'source_url': sourceUrl,
    'source_version': sourceVersion,
    'system': system,
    'version': version,
  };
}

class SchemaListResponse {
  const SchemaListResponse({this.schemas = const []});

  factory SchemaListResponse.fromJson(Map<String, Object?> json) => SchemaListResponse(
    schemas: readList(json['schemas'], (e) => readObject(e, SchemaSummary.fromJson)) ?? const [],
  );

  final List<SchemaSummary> schemas;

  Map<String, Object?> toJson() => {'schemas': schemas.map((e) => e.toJson()).toList()};
}

/// One installed schema, without its document — enough to list and pick.
class SchemaSummary {
  const SchemaSummary({
    this.characterCount = 0,
    this.description = '',
    this.id = '',
    this.isCommunity = false,
    this.name = '',
    this.schemaId = '',
    this.serverWide = false,
    this.sourceId,
    this.sourceUrl,
    this.sourceVersion,
    this.system = '',
    this.version = '',
  });

  factory SchemaSummary.fromJson(Map<String, Object?> json) => SchemaSummary(
    characterCount: readInt(json['character_count']) ?? 0,
    description: readString(json['description']) ?? '',
    id: readString(json['id']) ?? '',
    isCommunity: readBool(json['is_community']) ?? false,
    name: readString(json['name']) ?? '',
    schemaId: readString(json['schema_id']) ?? '',
    serverWide: readBool(json['server_wide']) ?? false,
    sourceId: readString(json['source_id']),
    sourceUrl: readString(json['source_url']),
    sourceVersion: readString(json['source_version']),
    system: readString(json['system']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final int characterCount;
  final String description;
  final String id;
  final bool isCommunity;
  final String name;
  final String schemaId;
  final bool serverWide;
  final String? sourceId;
  final String? sourceUrl;
  final String? sourceVersion;
  final String system;
  final String version;

  Map<String, Object?> toJson() => {
    'character_count': characterCount,
    'description': description,
    'id': id,
    'is_community': isCommunity,
    'name': name,
    'schema_id': schemaId,
    'server_wide': serverWide,
    'source_id': sourceId,
    'source_url': sourceUrl,
    'source_version': sourceVersion,
    'system': system,
    'version': version,
  };
}

class SearchAudioHit {
  const SearchAudioHit({
    this.filename = '',
    this.hasThumbnail = false,
    this.id = '',
    this.relativePath = '',
    this.tags = const [],
    this.title,
  });

  factory SearchAudioHit.fromJson(Map<String, Object?> json) => SearchAudioHit(
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']),
  );

  final String filename;
  final bool hasThumbnail;
  final String id;
  final String relativePath;
  final List<String> tags;
  final String? title;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
    'title': title,
  };
}

/// A book matched on its own metadata rather than its page text (issue #343).
///
/// Distinct from :class:`SearchHit`, which is always a *page*. This one carries
/// no page number or snippet — a title match is about the book itself — and adds
/// the cover/authors the client shows on a pinned row.
class SearchBookMatch {
  const SearchBookMatch({
    this.authors = const [],
    this.category,
    this.gameSystem = '',
    this.gameSystemId = '',
    this.hasThumbnail = false,
    this.id = '',
    this.pageCount = 0,
    this.productCode = '',
    this.publisher = '',
    this.tags = const [],
    this.title = '',
    this.year,
  });

  factory SearchBookMatch.fromJson(Map<String, Object?> json) => SearchBookMatch(
    authors: readList(json['authors'], (e) => readString(e)) ?? const [],
    category: readString(json['category']),
    gameSystem: readString(json['game_system']) ?? '',
    gameSystemId: readString(json['game_system_id']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    pageCount: readInt(json['page_count']) ?? 0,
    productCode: readString(json['product_code']) ?? '',
    publisher: readString(json['publisher']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    title: readString(json['title']) ?? '',
    year: readInt(json['year']),
  );

  final List<String> authors;
  final String? category;
  final String gameSystem;
  final String gameSystemId;
  final bool hasThumbnail;
  final String id;
  final int pageCount;
  final String productCode;
  final String publisher;
  final List<String> tags;
  final String title;
  final int? year;

  Map<String, Object?> toJson() => {
    'authors': authors.map((e) => e).toList(),
    'category': category,
    'game_system': gameSystem,
    'game_system_id': gameSystemId,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'page_count': pageCount,
    'product_code': productCode,
    'publisher': publisher,
    'tags': tags.map((e) => e).toList(),
    'title': title,
    'year': year,
  };
}

/// One FTS5 page match, enriched with its parent book.
class SearchHit {
  const SearchHit({
    this.category,
    this.contentToken = '',
    this.gameSystem = '',
    this.gameSystemId = '',
    this.id = '',
    this.mimeType,
    this.pageCount,
    this.pageNumber = 0,
    this.snippet = '',
    this.title = '',
  });

  factory SearchHit.fromJson(Map<String, Object?> json) => SearchHit(
    category: readString(json['category']),
    contentToken: readString(json['content_token']) ?? '',
    gameSystem: readString(json['game_system']) ?? '',
    gameSystemId: readString(json['game_system_id']) ?? '',
    id: readString(json['id']) ?? '',
    mimeType: readString(json['mime_type']),
    pageCount: readInt(json['page_count']),
    pageNumber: readInt(json['page_number']) ?? 0,
    snippet: readString(json['snippet']) ?? '',
    title: readString(json['title']) ?? '',
  );

  final String? category;
  final String contentToken;
  final String gameSystem;
  final String gameSystemId;
  final String id;
  final String? mimeType;
  final int? pageCount;
  final int pageNumber;
  final String snippet;
  final String title;

  Map<String, Object?> toJson() => {
    'category': category,
    'content_token': contentToken,
    'game_system': gameSystem,
    'game_system_id': gameSystemId,
    'id': id,
    'mime_type': mimeType,
    'page_count': pageCount,
    'page_number': pageNumber,
    'snippet': snippet,
    'title': title,
  };
}

class SearchMapHit {
  const SearchMapHit({
    this.filename = '',
    this.hasThumbnail = false,
    this.id = '',
    this.relativePath = '',
    this.tags = const [],
  });

  factory SearchMapHit.fromJson(Map<String, Object?> json) => SearchMapHit(
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String filename;
  final bool hasThumbnail;
  final String id;
  final String relativePath;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
  };
}

class SearchModelHit {
  const SearchModelHit({
    this.filename = '',
    this.hasThumbnail = false,
    this.id = '',
    this.relativePath = '',
    this.tags = const [],
  });

  factory SearchModelHit.fromJson(Map<String, Object?> json) => SearchModelHit(
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String filename;
  final bool hasThumbnail;
  final String id;
  final String relativePath;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
  };
}

class SearchResponse {
  const SearchResponse({
    this.audio = const [],
    this.bookMatches = const [],
    this.commonWordsOnly = false,
    this.fields = const [],
    this.maps = const [],
    this.models = const [],
    this.query = '',
    this.results = const [],
    this.tokens = const [],
    this.total = 0,
  });

  factory SearchResponse.fromJson(Map<String, Object?> json) => SearchResponse(
    audio: readList(json['audio'], (e) => readObject(e, SearchAudioHit.fromJson)) ?? const [],
    bookMatches:
        readList(json['book_matches'], (e) => readObject(e, SearchBookMatch.fromJson)) ?? const [],
    commonWordsOnly: readBool(json['common_words_only']) ?? false,
    fields: readList(json['fields'], (e) => readString(e)) ?? const [],
    maps: readList(json['maps'], (e) => readObject(e, SearchMapHit.fromJson)) ?? const [],
    models: readList(json['models'], (e) => readObject(e, SearchModelHit.fromJson)) ?? const [],
    query: readString(json['query']) ?? '',
    results: readList(json['results'], (e) => readObject(e, SearchHit.fromJson)) ?? const [],
    tokens: readList(json['tokens'], (e) => readObject(e, SearchTokenHit.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<SearchAudioHit> audio;
  final List<SearchBookMatch> bookMatches;
  final bool commonWordsOnly;
  final List<String> fields;
  final List<SearchMapHit> maps;
  final List<SearchModelHit> models;
  final String query;
  final List<SearchHit> results;
  final List<SearchTokenHit> tokens;
  final int total;

  Map<String, Object?> toJson() => {
    'audio': audio.map((e) => e.toJson()).toList(),
    'book_matches': bookMatches.map((e) => e.toJson()).toList(),
    'common_words_only': commonWordsOnly,
    'fields': fields.map((e) => e).toList(),
    'maps': maps.map((e) => e.toJson()).toList(),
    'models': models.map((e) => e.toJson()).toList(),
    'query': query,
    'results': results.map((e) => e.toJson()).toList(),
    'tokens': tokens.map((e) => e.toJson()).toList(),
    'total': total,
  };
}

class SearchTokenHit {
  const SearchTokenHit({
    this.filename = '',
    this.hasThumbnail = false,
    this.id = '',
    this.relativePath = '',
    this.tags = const [],
  });

  factory SearchTokenHit.fromJson(Map<String, Object?> json) => SearchTokenHit(
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final String filename;
  final bool hasThumbnail;
  final String id;
  final String relativePath;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
  };
}

class SessionDateCancelOut {
  const SessionDateCancelOut({this.isCancelled, this.sessionDate = ''});

  factory SessionDateCancelOut.fromJson(Map<String, Object?> json) => SessionDateCancelOut(
    isCancelled: readBool(json['is_cancelled']),
    sessionDate: readString(json['session_date']) ?? '',
  );

  final bool? isCancelled;
  final String sessionDate;

  Map<String, Object?> toJson() => {'is_cancelled': isCancelled, 'session_date': sessionDate};
}

/// One live session row, as built by `core._session_payload`.
class SessionOut {
  const SessionOut({
    this.createdAt,
    this.current = false,
    this.expiresAt,
    this.id = '',
    this.ipAddress,
    this.lastUsedAt,
    this.origin = '',
    this.userAgent,
  });

  factory SessionOut.fromJson(Map<String, Object?> json) => SessionOut(
    createdAt: readString(json['created_at']),
    current: readBool(json['current']) ?? false,
    expiresAt: readString(json['expires_at']),
    id: readString(json['id']) ?? '',
    ipAddress: readString(json['ip_address']),
    lastUsedAt: readString(json['last_used_at']),
    origin: readString(json['origin']) ?? '',
    userAgent: readString(json['user_agent']),
  );

  final String? createdAt;
  final bool current;
  final String? expiresAt;
  final String id;
  final String? ipAddress;
  final String? lastUsedAt;
  final String origin;
  final String? userAgent;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'current': current,
    'expires_at': expiresAt,
    'id': id,
    'ip_address': ipAddress,
    'last_used_at': lastUsedAt,
    'origin': origin,
    'user_agent': userAgent,
  };
}

/// One saved track/pad. ``loop`` is only meaningful for a soundboard pad.
class SetEntryIn {
  const SetEntryIn({this.audioId = '', this.loop = false});

  factory SetEntryIn.fromJson(Map<String, Object?> json) => SetEntryIn(
    audioId: readString(json['audio_id']) ?? '',
    loop: readBool(json['loop']) ?? false,
  );

  final String audioId;
  final bool loop;

  Map<String, Object?> toJson() => {'audio_id': audioId, 'loop': loop};
}

/// A resolved entry: the saved id plus the track's current metadata.
///
/// Titles are resolved on read rather than stored, so a title edited in the
/// library shows through on every set that references it.
class SetEntryOut {
  const SetEntryOut({
    this.artist = '',
    this.audioId = '',
    this.hasArtwork = false,
    this.loop = false,
    this.title = '',
  });

  factory SetEntryOut.fromJson(Map<String, Object?> json) => SetEntryOut(
    artist: readString(json['artist']) ?? '',
    audioId: readString(json['audio_id']) ?? '',
    hasArtwork: readBool(json['has_artwork']) ?? false,
    loop: readBool(json['loop']) ?? false,
    title: readString(json['title']) ?? '',
  );

  final String artist;
  final String audioId;
  final bool hasArtwork;
  final bool loop;
  final String title;

  Map<String, Object?> toJson() => {
    'artist': artist,
    'audio_id': audioId,
    'has_artwork': hasArtwork,
    'loop': loop,
    'title': title,
  };
}

/// The full admin settings payload, as built by `services.app_settings.to_typed`.
///
/// Every field is derived from the string-valued `app_settings` table through
/// `_DEFAULTS`, so each one is always present and already coerced to its final
/// type — none can come back null. The `*_env_locked` booleans say whether the
/// matching field is pinned by an environment variable and so read-only in the
/// admin UI.
class SettingsResponse {
  const SettingsResponse({
    this.bookFolderMediaInGalleries = false,
    this.bookFolderMediaInGalleriesEnvLocked = false,
    this.cleanupOnRescan = false,
    this.customLoginMessage = '',
    this.customLoginMessageEnabled = false,
    this.disableFolderCategoryInference = false,
    this.disableFolderCategoryInferenceEnvLocked = false,
    this.guestAccessEnabled = false,
    this.guestAccessEnvLocked = false,
    this.hideArmies = false,
    this.hideArmory = false,
    this.hideAudio = false,
    this.hideCampaigns = false,
    this.hideLeagues = false,
    this.hideLibrary = false,
    this.hideMaps = false,
    this.hideModels = false,
    this.hideTokens = false,
    this.libraryWatchEnabled = false,
    this.libraryWatchEnvLocked = false,
    this.libraryWatchMode = '',
    this.libraryWatchModeEnvLocked = false,
    this.libraryWatchPollInterval = 0,
    this.libraryWatchState = const LibraryWatchState(),
    this.oidcAdminGroup = '',
    this.oidcAdminGroupEnvLocked = false,
    this.oidcAuthorizationEndpoint = '',
    this.oidcAuthorizationEndpointEnvLocked = false,
    this.oidcAutoLaunch = false,
    this.oidcAutoLaunchEnvLocked = false,
    this.oidcAutoRegister = false,
    this.oidcAutoRegisterEnvLocked = false,
    this.oidcButtonBgColor = '',
    this.oidcButtonBgColorEnvLocked = false,
    this.oidcButtonBorderColor = '',
    this.oidcButtonBorderColorEnvLocked = false,
    this.oidcButtonIconEnvLocked = false,
    this.oidcButtonIconUrl = '',
    this.oidcButtonRadius = '',
    this.oidcButtonRadiusEnvLocked = false,
    this.oidcButtonText = '',
    this.oidcButtonTextColor = '',
    this.oidcButtonTextColorEnvLocked = false,
    this.oidcButtonTextEnvLocked = false,
    this.oidcClientId = '',
    this.oidcClientIdEnvLocked = false,
    this.oidcClientSecretEnvLocked = false,
    this.oidcClientSecretLength = 0,
    this.oidcClientSecretSet = false,
    this.oidcConfigured = false,
    this.oidcEnabled = false,
    this.oidcEnabledEnvLocked = false,
    this.oidcEndSessionEndpoint = '',
    this.oidcEndSessionEndpointEnvLocked = false,
    this.oidcGmGroup = '',
    this.oidcGmGroupEnvLocked = false,
    this.oidcGroupsClaim = '',
    this.oidcGroupsClaimEnvLocked = false,
    this.oidcIssuerUrl = '',
    this.oidcIssuerUrlEnvLocked = false,
    this.oidcJwksUri = '',
    this.oidcJwksUriEnvLocked = false,
    this.oidcMatchBy = '',
    this.oidcMatchByEnvLocked = false,
    this.oidcPermissionsClaim = '',
    this.oidcPermissionsClaimEnvLocked = false,
    this.oidcPlayerGroup = '',
    this.oidcPlayerGroupEnvLocked = false,
    this.oidcRedirectUri = '',
    this.oidcSigningAlg = '',
    this.oidcSigningAlgEnvLocked = false,
    this.oidcTokenEndpoint = '',
    this.oidcTokenEndpointEnvLocked = false,
    this.oidcTokenIssuer = '',
    this.oidcTokenIssuerEnvLocked = false,
    this.oidcUserinfoEndpoint = '',
    this.oidcUserinfoEndpointEnvLocked = false,
    this.passwordAuthEnabled = false,
    this.passwordAuthEnvLocked = false,
    this.rescanScheduleEnabled = false,
    this.rescanScheduleHour = 0,
    this.rescanScheduleInterval = '',
    this.rescanScheduleMinute = 0,
    this.rescanScheduleWeekday = 0,
    this.restrictedCategories = const {},
    this.shareLinksEnabled = false,
    this.shareLinksRoleGm = false,
    this.shareLinksRolePlayer = false,
    this.showStatAudio = false,
    this.showStatBooks = false,
    this.showStatLibrarySize = false,
    this.showStatMaps = false,
    this.showStatModels = false,
    this.showStatPages = false,
    this.showStatSize = false,
    this.showStatSystems = false,
    this.showStatTokens = false,
    this.sidebarStats,
  });

  factory SettingsResponse.fromJson(Map<String, Object?> json) => SettingsResponse(
    bookFolderMediaInGalleries: readBool(json['book_folder_media_in_galleries']) ?? false,
    bookFolderMediaInGalleriesEnvLocked:
        readBool(json['book_folder_media_in_galleries_env_locked']) ?? false,
    cleanupOnRescan: readBool(json['cleanup_on_rescan']) ?? false,
    customLoginMessage: readString(json['custom_login_message']) ?? '',
    customLoginMessageEnabled: readBool(json['custom_login_message_enabled']) ?? false,
    disableFolderCategoryInference: readBool(json['disable_folder_category_inference']) ?? false,
    disableFolderCategoryInferenceEnvLocked:
        readBool(json['disable_folder_category_inference_env_locked']) ?? false,
    guestAccessEnabled: readBool(json['guest_access_enabled']) ?? false,
    guestAccessEnvLocked: readBool(json['guest_access_env_locked']) ?? false,
    hideArmies: readBool(json['hide_armies']) ?? false,
    hideArmory: readBool(json['hide_armory']) ?? false,
    hideAudio: readBool(json['hide_audio']) ?? false,
    hideCampaigns: readBool(json['hide_campaigns']) ?? false,
    hideLeagues: readBool(json['hide_leagues']) ?? false,
    hideLibrary: readBool(json['hide_library']) ?? false,
    hideMaps: readBool(json['hide_maps']) ?? false,
    hideModels: readBool(json['hide_models']) ?? false,
    hideTokens: readBool(json['hide_tokens']) ?? false,
    libraryWatchEnabled: readBool(json['library_watch_enabled']) ?? false,
    libraryWatchEnvLocked: readBool(json['library_watch_env_locked']) ?? false,
    libraryWatchMode: readString(json['library_watch_mode']) ?? '',
    libraryWatchModeEnvLocked: readBool(json['library_watch_mode_env_locked']) ?? false,
    libraryWatchPollInterval: readInt(json['library_watch_poll_interval']) ?? 0,
    libraryWatchState:
        readObject(json['library_watch_state'], LibraryWatchState.fromJson) ??
        const LibraryWatchState(),
    oidcAdminGroup: readString(json['oidc_admin_group']) ?? '',
    oidcAdminGroupEnvLocked: readBool(json['oidc_admin_group_env_locked']) ?? false,
    oidcAuthorizationEndpoint: readString(json['oidc_authorization_endpoint']) ?? '',
    oidcAuthorizationEndpointEnvLocked:
        readBool(json['oidc_authorization_endpoint_env_locked']) ?? false,
    oidcAutoLaunch: readBool(json['oidc_auto_launch']) ?? false,
    oidcAutoLaunchEnvLocked: readBool(json['oidc_auto_launch_env_locked']) ?? false,
    oidcAutoRegister: readBool(json['oidc_auto_register']) ?? false,
    oidcAutoRegisterEnvLocked: readBool(json['oidc_auto_register_env_locked']) ?? false,
    oidcButtonBgColor: readString(json['oidc_button_bg_color']) ?? '',
    oidcButtonBgColorEnvLocked: readBool(json['oidc_button_bg_color_env_locked']) ?? false,
    oidcButtonBorderColor: readString(json['oidc_button_border_color']) ?? '',
    oidcButtonBorderColorEnvLocked: readBool(json['oidc_button_border_color_env_locked']) ?? false,
    oidcButtonIconEnvLocked: readBool(json['oidc_button_icon_env_locked']) ?? false,
    oidcButtonIconUrl: readString(json['oidc_button_icon_url']) ?? '',
    oidcButtonRadius: readString(json['oidc_button_radius']) ?? '',
    oidcButtonRadiusEnvLocked: readBool(json['oidc_button_radius_env_locked']) ?? false,
    oidcButtonText: readString(json['oidc_button_text']) ?? '',
    oidcButtonTextColor: readString(json['oidc_button_text_color']) ?? '',
    oidcButtonTextColorEnvLocked: readBool(json['oidc_button_text_color_env_locked']) ?? false,
    oidcButtonTextEnvLocked: readBool(json['oidc_button_text_env_locked']) ?? false,
    oidcClientId: readString(json['oidc_client_id']) ?? '',
    oidcClientIdEnvLocked: readBool(json['oidc_client_id_env_locked']) ?? false,
    oidcClientSecretEnvLocked: readBool(json['oidc_client_secret_env_locked']) ?? false,
    oidcClientSecretLength: readInt(json['oidc_client_secret_length']) ?? 0,
    oidcClientSecretSet: readBool(json['oidc_client_secret_set']) ?? false,
    oidcConfigured: readBool(json['oidc_configured']) ?? false,
    oidcEnabled: readBool(json['oidc_enabled']) ?? false,
    oidcEnabledEnvLocked: readBool(json['oidc_enabled_env_locked']) ?? false,
    oidcEndSessionEndpoint: readString(json['oidc_end_session_endpoint']) ?? '',
    oidcEndSessionEndpointEnvLocked:
        readBool(json['oidc_end_session_endpoint_env_locked']) ?? false,
    oidcGmGroup: readString(json['oidc_gm_group']) ?? '',
    oidcGmGroupEnvLocked: readBool(json['oidc_gm_group_env_locked']) ?? false,
    oidcGroupsClaim: readString(json['oidc_groups_claim']) ?? '',
    oidcGroupsClaimEnvLocked: readBool(json['oidc_groups_claim_env_locked']) ?? false,
    oidcIssuerUrl: readString(json['oidc_issuer_url']) ?? '',
    oidcIssuerUrlEnvLocked: readBool(json['oidc_issuer_url_env_locked']) ?? false,
    oidcJwksUri: readString(json['oidc_jwks_uri']) ?? '',
    oidcJwksUriEnvLocked: readBool(json['oidc_jwks_uri_env_locked']) ?? false,
    oidcMatchBy: readString(json['oidc_match_by']) ?? '',
    oidcMatchByEnvLocked: readBool(json['oidc_match_by_env_locked']) ?? false,
    oidcPermissionsClaim: readString(json['oidc_permissions_claim']) ?? '',
    oidcPermissionsClaimEnvLocked: readBool(json['oidc_permissions_claim_env_locked']) ?? false,
    oidcPlayerGroup: readString(json['oidc_player_group']) ?? '',
    oidcPlayerGroupEnvLocked: readBool(json['oidc_player_group_env_locked']) ?? false,
    oidcRedirectUri: readString(json['oidc_redirect_uri']) ?? '',
    oidcSigningAlg: readString(json['oidc_signing_alg']) ?? '',
    oidcSigningAlgEnvLocked: readBool(json['oidc_signing_alg_env_locked']) ?? false,
    oidcTokenEndpoint: readString(json['oidc_token_endpoint']) ?? '',
    oidcTokenEndpointEnvLocked: readBool(json['oidc_token_endpoint_env_locked']) ?? false,
    oidcTokenIssuer: readString(json['oidc_token_issuer']) ?? '',
    oidcTokenIssuerEnvLocked: readBool(json['oidc_token_issuer_env_locked']) ?? false,
    oidcUserinfoEndpoint: readString(json['oidc_userinfo_endpoint']) ?? '',
    oidcUserinfoEndpointEnvLocked: readBool(json['oidc_userinfo_endpoint_env_locked']) ?? false,
    passwordAuthEnabled: readBool(json['password_auth_enabled']) ?? false,
    passwordAuthEnvLocked: readBool(json['password_auth_env_locked']) ?? false,
    rescanScheduleEnabled: readBool(json['rescan_schedule_enabled']) ?? false,
    rescanScheduleHour: readInt(json['rescan_schedule_hour']) ?? 0,
    rescanScheduleInterval: readString(json['rescan_schedule_interval']) ?? '',
    rescanScheduleMinute: readInt(json['rescan_schedule_minute']) ?? 0,
    rescanScheduleWeekday: readInt(json['rescan_schedule_weekday']) ?? 0,
    restrictedCategories: readMap(json['restricted_categories'], (e) => e) ?? const {},
    shareLinksEnabled: readBool(json['share_links_enabled']) ?? false,
    shareLinksRoleGm: readBool(json['share_links_role_gm']) ?? false,
    shareLinksRolePlayer: readBool(json['share_links_role_player']) ?? false,
    showStatAudio: readBool(json['show_stat_audio']) ?? false,
    showStatBooks: readBool(json['show_stat_books']) ?? false,
    showStatLibrarySize: readBool(json['show_stat_library_size']) ?? false,
    showStatMaps: readBool(json['show_stat_maps']) ?? false,
    showStatModels: readBool(json['show_stat_models']) ?? false,
    showStatPages: readBool(json['show_stat_pages']) ?? false,
    showStatSize: readBool(json['show_stat_size']) ?? false,
    showStatSystems: readBool(json['show_stat_systems']) ?? false,
    showStatTokens: readBool(json['show_stat_tokens']) ?? false,
    sidebarStats: readList(json['sidebar_stats'], (e) => readString(e)),
  );

  final bool bookFolderMediaInGalleries;
  final bool bookFolderMediaInGalleriesEnvLocked;
  final bool cleanupOnRescan;
  final String customLoginMessage;
  final bool customLoginMessageEnabled;
  final bool disableFolderCategoryInference;
  final bool disableFolderCategoryInferenceEnvLocked;
  final bool guestAccessEnabled;
  final bool guestAccessEnvLocked;
  final bool hideArmies;
  final bool hideArmory;
  final bool hideAudio;
  final bool hideCampaigns;
  final bool hideLeagues;
  final bool hideLibrary;
  final bool hideMaps;
  final bool hideModels;
  final bool hideTokens;
  final bool libraryWatchEnabled;
  final bool libraryWatchEnvLocked;
  final String libraryWatchMode;
  final bool libraryWatchModeEnvLocked;
  final int libraryWatchPollInterval;
  final LibraryWatchState libraryWatchState;
  final String oidcAdminGroup;
  final bool oidcAdminGroupEnvLocked;
  final String oidcAuthorizationEndpoint;
  final bool oidcAuthorizationEndpointEnvLocked;
  final bool oidcAutoLaunch;
  final bool oidcAutoLaunchEnvLocked;
  final bool oidcAutoRegister;
  final bool oidcAutoRegisterEnvLocked;
  final String oidcButtonBgColor;
  final bool oidcButtonBgColorEnvLocked;
  final String oidcButtonBorderColor;
  final bool oidcButtonBorderColorEnvLocked;
  final bool oidcButtonIconEnvLocked;
  final String oidcButtonIconUrl;
  final String oidcButtonRadius;
  final bool oidcButtonRadiusEnvLocked;
  final String oidcButtonText;
  final String oidcButtonTextColor;
  final bool oidcButtonTextColorEnvLocked;
  final bool oidcButtonTextEnvLocked;
  final String oidcClientId;
  final bool oidcClientIdEnvLocked;
  final bool oidcClientSecretEnvLocked;
  final int oidcClientSecretLength;
  final bool oidcClientSecretSet;
  final bool oidcConfigured;
  final bool oidcEnabled;
  final bool oidcEnabledEnvLocked;
  final String oidcEndSessionEndpoint;
  final bool oidcEndSessionEndpointEnvLocked;
  final String oidcGmGroup;
  final bool oidcGmGroupEnvLocked;
  final String oidcGroupsClaim;
  final bool oidcGroupsClaimEnvLocked;
  final String oidcIssuerUrl;
  final bool oidcIssuerUrlEnvLocked;
  final String oidcJwksUri;
  final bool oidcJwksUriEnvLocked;
  final String oidcMatchBy;
  final bool oidcMatchByEnvLocked;
  final String oidcPermissionsClaim;
  final bool oidcPermissionsClaimEnvLocked;
  final String oidcPlayerGroup;
  final bool oidcPlayerGroupEnvLocked;
  final String oidcRedirectUri;
  final String oidcSigningAlg;
  final bool oidcSigningAlgEnvLocked;
  final String oidcTokenEndpoint;
  final bool oidcTokenEndpointEnvLocked;
  final String oidcTokenIssuer;
  final bool oidcTokenIssuerEnvLocked;
  final String oidcUserinfoEndpoint;
  final bool oidcUserinfoEndpointEnvLocked;
  final bool passwordAuthEnabled;
  final bool passwordAuthEnvLocked;
  final bool rescanScheduleEnabled;
  final int rescanScheduleHour;
  final String rescanScheduleInterval;
  final int rescanScheduleMinute;
  final int rescanScheduleWeekday;
  final Map<String, Object?> restrictedCategories;
  final bool shareLinksEnabled;
  final bool shareLinksRoleGm;
  final bool shareLinksRolePlayer;
  final bool showStatAudio;
  final bool showStatBooks;
  final bool showStatLibrarySize;
  final bool showStatMaps;
  final bool showStatModels;
  final bool showStatPages;
  final bool showStatSize;
  final bool showStatSystems;
  final bool showStatTokens;
  final List<String>? sidebarStats;

  Map<String, Object?> toJson() => {
    'book_folder_media_in_galleries': bookFolderMediaInGalleries,
    'book_folder_media_in_galleries_env_locked': bookFolderMediaInGalleriesEnvLocked,
    'cleanup_on_rescan': cleanupOnRescan,
    'custom_login_message': customLoginMessage,
    'custom_login_message_enabled': customLoginMessageEnabled,
    'disable_folder_category_inference': disableFolderCategoryInference,
    'disable_folder_category_inference_env_locked': disableFolderCategoryInferenceEnvLocked,
    'guest_access_enabled': guestAccessEnabled,
    'guest_access_env_locked': guestAccessEnvLocked,
    'hide_armies': hideArmies,
    'hide_armory': hideArmory,
    'hide_audio': hideAudio,
    'hide_campaigns': hideCampaigns,
    'hide_leagues': hideLeagues,
    'hide_library': hideLibrary,
    'hide_maps': hideMaps,
    'hide_models': hideModels,
    'hide_tokens': hideTokens,
    'library_watch_enabled': libraryWatchEnabled,
    'library_watch_env_locked': libraryWatchEnvLocked,
    'library_watch_mode': libraryWatchMode,
    'library_watch_mode_env_locked': libraryWatchModeEnvLocked,
    'library_watch_poll_interval': libraryWatchPollInterval,
    'library_watch_state': libraryWatchState.toJson(),
    'oidc_admin_group': oidcAdminGroup,
    'oidc_admin_group_env_locked': oidcAdminGroupEnvLocked,
    'oidc_authorization_endpoint': oidcAuthorizationEndpoint,
    'oidc_authorization_endpoint_env_locked': oidcAuthorizationEndpointEnvLocked,
    'oidc_auto_launch': oidcAutoLaunch,
    'oidc_auto_launch_env_locked': oidcAutoLaunchEnvLocked,
    'oidc_auto_register': oidcAutoRegister,
    'oidc_auto_register_env_locked': oidcAutoRegisterEnvLocked,
    'oidc_button_bg_color': oidcButtonBgColor,
    'oidc_button_bg_color_env_locked': oidcButtonBgColorEnvLocked,
    'oidc_button_border_color': oidcButtonBorderColor,
    'oidc_button_border_color_env_locked': oidcButtonBorderColorEnvLocked,
    'oidc_button_icon_env_locked': oidcButtonIconEnvLocked,
    'oidc_button_icon_url': oidcButtonIconUrl,
    'oidc_button_radius': oidcButtonRadius,
    'oidc_button_radius_env_locked': oidcButtonRadiusEnvLocked,
    'oidc_button_text': oidcButtonText,
    'oidc_button_text_color': oidcButtonTextColor,
    'oidc_button_text_color_env_locked': oidcButtonTextColorEnvLocked,
    'oidc_button_text_env_locked': oidcButtonTextEnvLocked,
    'oidc_client_id': oidcClientId,
    'oidc_client_id_env_locked': oidcClientIdEnvLocked,
    'oidc_client_secret_env_locked': oidcClientSecretEnvLocked,
    'oidc_client_secret_length': oidcClientSecretLength,
    'oidc_client_secret_set': oidcClientSecretSet,
    'oidc_configured': oidcConfigured,
    'oidc_enabled': oidcEnabled,
    'oidc_enabled_env_locked': oidcEnabledEnvLocked,
    'oidc_end_session_endpoint': oidcEndSessionEndpoint,
    'oidc_end_session_endpoint_env_locked': oidcEndSessionEndpointEnvLocked,
    'oidc_gm_group': oidcGmGroup,
    'oidc_gm_group_env_locked': oidcGmGroupEnvLocked,
    'oidc_groups_claim': oidcGroupsClaim,
    'oidc_groups_claim_env_locked': oidcGroupsClaimEnvLocked,
    'oidc_issuer_url': oidcIssuerUrl,
    'oidc_issuer_url_env_locked': oidcIssuerUrlEnvLocked,
    'oidc_jwks_uri': oidcJwksUri,
    'oidc_jwks_uri_env_locked': oidcJwksUriEnvLocked,
    'oidc_match_by': oidcMatchBy,
    'oidc_match_by_env_locked': oidcMatchByEnvLocked,
    'oidc_permissions_claim': oidcPermissionsClaim,
    'oidc_permissions_claim_env_locked': oidcPermissionsClaimEnvLocked,
    'oidc_player_group': oidcPlayerGroup,
    'oidc_player_group_env_locked': oidcPlayerGroupEnvLocked,
    'oidc_redirect_uri': oidcRedirectUri,
    'oidc_signing_alg': oidcSigningAlg,
    'oidc_signing_alg_env_locked': oidcSigningAlgEnvLocked,
    'oidc_token_endpoint': oidcTokenEndpoint,
    'oidc_token_endpoint_env_locked': oidcTokenEndpointEnvLocked,
    'oidc_token_issuer': oidcTokenIssuer,
    'oidc_token_issuer_env_locked': oidcTokenIssuerEnvLocked,
    'oidc_userinfo_endpoint': oidcUserinfoEndpoint,
    'oidc_userinfo_endpoint_env_locked': oidcUserinfoEndpointEnvLocked,
    'password_auth_enabled': passwordAuthEnabled,
    'password_auth_env_locked': passwordAuthEnvLocked,
    'rescan_schedule_enabled': rescanScheduleEnabled,
    'rescan_schedule_hour': rescanScheduleHour,
    'rescan_schedule_interval': rescanScheduleInterval,
    'rescan_schedule_minute': rescanScheduleMinute,
    'rescan_schedule_weekday': rescanScheduleWeekday,
    'restricted_categories': restrictedCategories,
    'share_links_enabled': shareLinksEnabled,
    'share_links_role_gm': shareLinksRoleGm,
    'share_links_role_player': shareLinksRolePlayer,
    'show_stat_audio': showStatAudio,
    'show_stat_books': showStatBooks,
    'show_stat_library_size': showStatLibrarySize,
    'show_stat_maps': showStatMaps,
    'show_stat_models': showStatModels,
    'show_stat_pages': showStatPages,
    'show_stat_size': showStatSize,
    'show_stat_systems': showStatSystems,
    'show_stat_tokens': showStatTokens,
    'sidebar_stats': sidebarStats?.map((e) => e).toList(),
  };
}

class SetupRequest {
  const SetupRequest({this.password = '', this.username = ''});

  factory SetupRequest.fromJson(Map<String, Object?> json) => SetupRequest(
    password: readString(json['password']) ?? '',
    username: readString(json['username']) ?? '',
  );

  final String password;
  final String username;

  Map<String, Object?> toJson() => {'password': password, 'username': username};
}

class ShareLinkOut {
  const ShareLinkOut({
    this.createdAt,
    this.expiresAt,
    this.fileUrl,
    this.filename = '',
    this.hasPassword = false,
    this.id = '',
    this.label = '',
    this.lastUsedAt,
    this.resourceId = '',
    this.resourceName = '',
    this.resourceType = '',
    this.revokedAt,
    this.state = '',
    this.url,
    this.useCount = 0,
    this.userId,
    this.username,
    this.variant,
    this.variantOptions,
  });

  factory ShareLinkOut.fromJson(Map<String, Object?> json) => ShareLinkOut(
    createdAt: readString(json['created_at']),
    expiresAt: readString(json['expires_at']),
    fileUrl: readString(json['file_url']),
    filename: readString(json['filename']) ?? '',
    hasPassword: readBool(json['has_password']) ?? false,
    id: readString(json['id']) ?? '',
    label: readString(json['label']) ?? '',
    lastUsedAt: readString(json['last_used_at']),
    resourceId: readString(json['resource_id']) ?? '',
    resourceName: readString(json['resource_name']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    revokedAt: readString(json['revoked_at']),
    state: readString(json['state']) ?? '',
    url: readString(json['url']),
    useCount: readInt(json['use_count']) ?? 0,
    userId: readString(json['user_id']),
    username: readString(json['username']),
    variant: readString(json['variant']),
    variantOptions: readMap(json['variant_options'], (e) => e),
  );

  final String? createdAt;
  final String? expiresAt;
  final String? fileUrl;
  final String filename;
  final bool hasPassword;
  final String id;
  final String label;
  final String? lastUsedAt;
  final String resourceId;
  final String resourceName;
  final String resourceType;
  final String? revokedAt;
  final String state;
  final String? url;
  final int useCount;
  final String? userId;
  final String? username;
  final String? variant;
  final Map<String, Object?>? variantOptions;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'expires_at': expiresAt,
    'file_url': fileUrl,
    'filename': filename,
    'has_password': hasPassword,
    'id': id,
    'label': label,
    'last_used_at': lastUsedAt,
    'resource_id': resourceId,
    'resource_name': resourceName,
    'resource_type': resourceType,
    'revoked_at': revokedAt,
    'state': state,
    'url': url,
    'use_count': useCount,
    'user_id': userId,
    'username': username,
    'variant': variant,
    'variant_options': variantOptions,
  };
}

/// One blank sheet a member can duplicate.
class SheetSourceOut {
  const SheetSourceOut({this.id = '', this.name = ''});

  factory SheetSourceOut.fromJson(Map<String, Object?> json) =>
      SheetSourceOut(id: readString(json['id']) ?? '', name: readString(json['name']) ?? '');

  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

class SheetSourcesOut {
  const SheetSourcesOut({this.books = const [], this.files = const []});

  factory SheetSourcesOut.fromJson(Map<String, Object?> json) => SheetSourcesOut(
    books: readList(json['books'], (e) => readObject(e, SheetSourceOut.fromJson)) ?? const [],
    files: readList(json['files'], (e) => readObject(e, SheetSourceOut.fromJson)) ?? const [],
  );

  final List<SheetSourceOut> books;
  final List<SheetSourceOut> files;

  Map<String, Object?> toJson() => {
    'books': books.map((e) => e.toJson()).toList(),
    'files': files.map((e) => e.toJson()).toList(),
  };
}

/// The values the shelf's filter menus offer, over the whole visible shelf.
class ShelfFacetsResponse {
  const ShelfFacetsResponse({
    this.categories = const [],
    this.genres = const [],
    this.productCodePrefixes = const [],
    this.tags = const [],
  });

  factory ShelfFacetsResponse.fromJson(Map<String, Object?> json) => ShelfFacetsResponse(
    categories: readList(json['categories'], (e) => readString(e)) ?? const [],
    genres: readList(json['genres'], (e) => readString(e)) ?? const [],
    productCodePrefixes: readList(json['product_code_prefixes'], (e) => readString(e)) ?? const [],
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
  );

  final List<String> categories;
  final List<String> genres;
  final List<String> productCodePrefixes;
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'categories': categories.map((e) => e).toList(),
    'genres': genres.map((e) => e).toList(),
    'product_code_prefixes': productCodePrefixes.map((e) => e).toList(),
    'tags': tags.map((e) => e).toList(),
  };
}

/// One stored directory on the shelf holding matching books.
class ShelfFolderGroup {
  const ShelfFolderGroup({
    this.category = '',
    this.count = 0,
    this.dir = '',
    this.first,
    this.path = '',
  });

  factory ShelfFolderGroup.fromJson(Map<String, Object?> json) => ShelfFolderGroup(
    category: readString(json['category']) ?? '',
    count: readInt(json['count']) ?? 0,
    dir: readString(json['dir']) ?? '',
    first: json['first'],
    path: readString(json['path']) ?? '',
  );

  final String category;
  final int count;
  final String dir;
  final Object? first;
  final String path;

  Map<String, Object?> toJson() => {
    'category': category,
    'count': count,
    'dir': dir,
    'first': first,
    'path': path,
  };
}

class ShelfGroupsResponse {
  const ShelfGroupsResponse({this.groups = const [], this.total = 0});

  factory ShelfGroupsResponse.fromJson(Map<String, Object?> json) => ShelfGroupsResponse(
    groups: readList(json['groups'], (e) => readObject(e, ShelfFolderGroup.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<ShelfFolderGroup> groups;
  final int total;

  Map<String, Object?> toJson() => {
    'groups': groups.map((e) => e.toJson()).toList(),
    'total': total,
  };
}

/// Outcome of a sidecar backfill run.
class SidecarExportResponse {
  const SidecarExportResponse({
    this.covers = 0,
    this.errors = const [],
    this.failed = 0,
    this.readOnly = false,
    this.skippedForeign = 0,
    this.skippedLinked = 0,
    this.skippedMissing = 0,
    this.written = 0,
  });

  factory SidecarExportResponse.fromJson(Map<String, Object?> json) => SidecarExportResponse(
    covers: readInt(json['covers']) ?? 0,
    errors: readList(json['errors'], (e) => readString(e)) ?? const [],
    failed: readInt(json['failed']) ?? 0,
    readOnly: readBool(json['read_only']) ?? false,
    skippedForeign: readInt(json['skipped_foreign']) ?? 0,
    skippedLinked: readInt(json['skipped_linked']) ?? 0,
    skippedMissing: readInt(json['skipped_missing']) ?? 0,
    written: readInt(json['written']) ?? 0,
  );

  final int covers;
  final List<String> errors;
  final int failed;
  final bool readOnly;
  final int skippedForeign;
  final int skippedLinked;
  final int skippedMissing;
  final int written;

  Map<String, Object?> toJson() => {
    'covers': covers,
    'errors': errors.map((e) => e).toList(),
    'failed': failed,
    'read_only': readOnly,
    'skipped_foreign': skippedForeign,
    'skipped_linked': skippedLinked,
    'skipped_missing': skippedMissing,
    'written': written,
  };
}

/// Metadata sidecar export configuration (issue #300).
class SidecarSettings {
  const SidecarSettings({this.covers = false, this.formats, this.overwriteForeign = false});

  factory SidecarSettings.fromJson(Map<String, Object?> json) => SidecarSettings(
    covers: readBool(json['covers']) ?? false,
    formats: readList(json['formats'], (e) => readString(e)),
    overwriteForeign: readBool(json['overwrite_foreign']) ?? false,
  );

  final bool covers;
  final List<String>? formats;
  final bool overwriteForeign;

  Map<String, Object?> toJson() => {
    'covers': covers,
    'formats': formats?.map((e) => e).toList(),
    'overwrite_foreign': overwriteForeign,
  };
}

class SkippedItem {
  const SkippedItem({this.detail, this.id = '', this.reason = ''});

  factory SkippedItem.fromJson(Map<String, Object?> json) => SkippedItem(
    detail: readString(json['detail']),
    id: readString(json['id']) ?? '',
    reason: readString(json['reason']) ?? '',
  );

  final String? detail;
  final String id;
  final String reason;

  Map<String, Object?> toJson() => {'detail': detail, 'id': id, 'reason': reason};
}

/// What the UI may know about a source's token - never the token itself.
class SourceCredentialInfo {
  const SourceCredentialInfo({this.envLocked = false, this.header = '', this.unreadable = false});

  factory SourceCredentialInfo.fromJson(Map<String, Object?> json) => SourceCredentialInfo(
    envLocked: readBool(json['env_locked']) ?? false,
    header: readString(json['header']) ?? '',
    unreadable: readBool(json['unreadable']) ?? false,
  );

  final bool envLocked;
  final String header;
  final bool unreadable;

  Map<String, Object?> toJson() => {
    'env_locked': envLocked,
    'header': header,
    'unreadable': unreadable,
  };
}

/// An access token for one configured index source (issue #642).
///
/// ``header`` defaults to ``Authorization``, sent as ``Bearer <token>``; any
/// other header name (GitLab's ``PRIVATE-TOKEN``) carries the token as is.
class SourceCredentialSet {
  const SourceCredentialSet({this.header, this.token = '', this.url = ''});

  factory SourceCredentialSet.fromJson(Map<String, Object?> json) => SourceCredentialSet(
    header: readString(json['header']),
    token: readString(json['token']) ?? '',
    url: readString(json['url']) ?? '',
  );

  final String? header;
  final String token;
  final String url;

  Map<String, Object?> toJson() => {'header': header, 'token': token, 'url': url};
}

class SourceCredentialsResponse {
  const SourceCredentialsResponse({this.sourceCredentials});

  factory SourceCredentialsResponse.fromJson(Map<String, Object?> json) =>
      SourceCredentialsResponse(
        sourceCredentials: readMap(
          json['source_credentials'],
          (e) => readObject(e, SourceCredentialInfo.fromJson),
        ),
      );

  final Map<String, SourceCredentialInfo>? sourceCredentials;

  Map<String, Object?> toJson() => {'source_credentials': sourceCredentials};
}

/// One suggested (system) book for the create wizard.
class SuggestedResourceOut {
  const SuggestedResourceOut({
    this.hasThumbnail,
    this.name = '',
    this.resourceId = '',
    this.resourceType = '',
    this.subtitle,
    this.suggested = false,
  });

  factory SuggestedResourceOut.fromJson(Map<String, Object?> json) => SuggestedResourceOut(
    hasThumbnail: readBool(json['has_thumbnail']),
    name: readString(json['name']) ?? '',
    resourceId: readString(json['resource_id']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
    subtitle: readString(json['subtitle']),
    suggested: readBool(json['suggested']) ?? false,
  );

  final bool? hasThumbnail;
  final String name;
  final String resourceId;
  final String resourceType;
  final String? subtitle;
  final bool suggested;

  Map<String, Object?> toJson() => {
    'has_thumbnail': hasThumbnail,
    'name': name,
    'resource_id': resourceId,
    'resource_type': resourceType,
    'subtitle': subtitle,
    'suggested': suggested,
  };
}

/// One page of a system's books matching the shelf filters (issue #221).
class SystemBooksPage {
  const SystemBooksPage({this.books = const [], this.total = 0});

  factory SystemBooksPage.fromJson(Map<String, Object?> json) => SystemBooksPage(
    books: readList(json['books'], (e) => readObject(e, BookOut.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<BookOut> books;
  final int total;

  Map<String, Object?> toJson() => {'books': books.map((e) => e.toJson()).toList(), 'total': total};
}

/// `get_system` adds the system's books and, for a container, its children.
class SystemDetail {
  const SystemDetail({
    this.accessLevel = '',
    this.bookCount = 0,
    this.books = const [],
    this.categoryDepth = 2,
    this.characterBuilderUrl,
    this.characterBuilderUrls = const [],
    this.childCount = 0,
    this.children = const [],
    this.codexId,
    this.collectionBookCount = 0,
    this.collectionPageCount = 0,
    this.containerKind = '',
    this.coverBookId,
    this.coverImage,
    this.description,
    this.diceMaterials = const [],
    this.edition = '',
    this.gameType = 'ttrpg',
    this.genre,
    this.genres = const [],
    this.hasCover = false,
    this.id = '',
    this.isExplicit = false,
    this.isOnePage = false,
    this.isSystemAgnostic = false,
    this.license = '',
    this.name = '',
    this.nameIsCustom = false,
    this.parentId,
    this.parentIsOnePage = false,
    this.parentName = '',
    this.parentSystem = '',
    this.publishers = const [],
    this.scopePath,
    this.slug = '',
    this.systemFamily = '',
    this.tags = const [],
    this.totalPageCount = 0,
    this.urls = const [],
    this.year,
  });

  factory SystemDetail.fromJson(Map<String, Object?> json) => SystemDetail(
    accessLevel: readString(json['access_level']) ?? '',
    bookCount: readInt(json['book_count']) ?? 0,
    books: readList(json['books'], (e) => readObject(e, BookOut.fromJson)) ?? const [],
    categoryDepth: readInt(json['category_depth']) ?? 2,
    characterBuilderUrl: readString(json['character_builder_url']),
    characterBuilderUrls:
        readList(json['character_builder_urls'], (e) => readObject(e, LinkRef.fromJson)) ??
        const [],
    childCount: readInt(json['child_count']) ?? 0,
    children: readList(json['children'], (e) => readObject(e, SystemSummary.fromJson)) ?? const [],
    codexId: readString(json['codex_id']),
    collectionBookCount: readInt(json['collection_book_count']) ?? 0,
    collectionPageCount: readInt(json['collection_page_count']) ?? 0,
    containerKind: readString(json['container_kind']) ?? '',
    coverBookId: readString(json['cover_book_id']),
    coverImage: readString(json['cover_image']),
    description: readString(json['description']),
    diceMaterials: readList(json['dice_materials'], (e) => readString(e)) ?? const [],
    edition: readString(json['edition']) ?? '',
    gameType: readString(json['game_type']) ?? 'ttrpg',
    genre: readString(json['genre']),
    genres: readList(json['genres'], (e) => readString(e)) ?? const [],
    hasCover: readBool(json['has_cover']) ?? false,
    id: readString(json['id']) ?? '',
    isExplicit: readBool(json['is_explicit']) ?? false,
    isOnePage: readBool(json['is_one_page']) ?? false,
    isSystemAgnostic: readBool(json['is_system_agnostic']) ?? false,
    license: readString(json['license']) ?? '',
    name: readString(json['name']) ?? '',
    nameIsCustom: readBool(json['name_is_custom']) ?? false,
    parentId: readString(json['parent_id']),
    parentIsOnePage: readBool(json['parent_is_one_page']) ?? false,
    parentName: readString(json['parent_name']) ?? '',
    parentSystem: readString(json['parent_system']) ?? '',
    publishers:
        readList(json['publishers'], (e) => readObject(e, PublisherRef.fromJson)) ?? const [],
    scopePath: readString(json['scope_path']),
    slug: readString(json['slug']) ?? '',
    systemFamily: readString(json['system_family']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    totalPageCount: readInt(json['total_page_count']) ?? 0,
    urls: readList(json['urls'], (e) => readObject(e, LinkRef.fromJson)) ?? const [],
    year: readInt(json['year']),
  );

  final String accessLevel;
  final int bookCount;
  final List<BookOut> books;
  final int categoryDepth;
  final String? characterBuilderUrl;
  final List<LinkRef> characterBuilderUrls;
  final int childCount;
  final List<SystemSummary> children;
  final String? codexId;
  final int collectionBookCount;
  final int collectionPageCount;
  final String containerKind;
  final String? coverBookId;
  final String? coverImage;
  final String? description;
  final List<String> diceMaterials;
  final String edition;
  final String gameType;
  final String? genre;
  final List<String> genres;
  final bool hasCover;
  final String id;
  final bool isExplicit;
  final bool isOnePage;
  final bool isSystemAgnostic;
  final String license;
  final String name;
  final bool nameIsCustom;
  final String? parentId;
  final bool parentIsOnePage;
  final String parentName;
  final String parentSystem;
  final List<PublisherRef> publishers;
  final String? scopePath;
  final String slug;
  final String systemFamily;
  final List<String> tags;
  final int totalPageCount;
  final List<LinkRef> urls;
  final int? year;

  Map<String, Object?> toJson() => {
    'access_level': accessLevel,
    'book_count': bookCount,
    'books': books.map((e) => e.toJson()).toList(),
    'category_depth': categoryDepth,
    'character_builder_url': characterBuilderUrl,
    'character_builder_urls': characterBuilderUrls.map((e) => e.toJson()).toList(),
    'child_count': childCount,
    'children': children.map((e) => e.toJson()).toList(),
    'codex_id': codexId,
    'collection_book_count': collectionBookCount,
    'collection_page_count': collectionPageCount,
    'container_kind': containerKind,
    'cover_book_id': coverBookId,
    'cover_image': coverImage,
    'description': description,
    'dice_materials': diceMaterials.map((e) => e).toList(),
    'edition': edition,
    'game_type': gameType,
    'genre': genre,
    'genres': genres.map((e) => e).toList(),
    'has_cover': hasCover,
    'id': id,
    'is_explicit': isExplicit,
    'is_one_page': isOnePage,
    'is_system_agnostic': isSystemAgnostic,
    'license': license,
    'name': name,
    'name_is_custom': nameIsCustom,
    'parent_id': parentId,
    'parent_is_one_page': parentIsOnePage,
    'parent_name': parentName,
    'parent_system': parentSystem,
    'publishers': publishers.map((e) => e.toJson()).toList(),
    'scope_path': scopePath,
    'slug': slug,
    'system_family': systemFamily,
    'tags': tags.map((e) => e).toList(),
    'total_page_count': totalPageCount,
    'urls': urls.map((e) => e.toJson()).toList(),
    'year': year,
  };
}

class SystemFamiliesResponse {
  const SystemFamiliesResponse({this.families = const []});

  factory SystemFamiliesResponse.fromJson(Map<String, Object?> json) => SystemFamiliesResponse(
    families: readList(json['families'], (e) => readObject(e, LookupOut.fromJson)) ?? const [],
  );

  final List<LookupOut> families;

  Map<String, Object?> toJson() => {'families': families.map((e) => e.toJson()).toList()};
}

/// A game system, as built by `_serializers.serialize_system_summary`.
class SystemSummary {
  const SystemSummary({
    this.accessLevel = '',
    this.bookCount = 0,
    this.categoryDepth = 2,
    this.characterBuilderUrl,
    this.characterBuilderUrls = const [],
    this.childCount = 0,
    this.codexId,
    this.collectionBookCount = 0,
    this.collectionPageCount = 0,
    this.containerKind = '',
    this.coverBookId,
    this.coverImage,
    this.description,
    this.diceMaterials = const [],
    this.edition = '',
    this.gameType = 'ttrpg',
    this.genre,
    this.genres = const [],
    this.hasCover = false,
    this.id = '',
    this.isExplicit = false,
    this.isOnePage = false,
    this.isSystemAgnostic = false,
    this.license = '',
    this.name = '',
    this.nameIsCustom = false,
    this.parentId,
    this.parentIsOnePage = false,
    this.parentName = '',
    this.parentSystem = '',
    this.publishers = const [],
    this.slug = '',
    this.systemFamily = '',
    this.tags = const [],
    this.totalPageCount = 0,
    this.urls = const [],
    this.year,
  });

  factory SystemSummary.fromJson(Map<String, Object?> json) => SystemSummary(
    accessLevel: readString(json['access_level']) ?? '',
    bookCount: readInt(json['book_count']) ?? 0,
    categoryDepth: readInt(json['category_depth']) ?? 2,
    characterBuilderUrl: readString(json['character_builder_url']),
    characterBuilderUrls:
        readList(json['character_builder_urls'], (e) => readObject(e, LinkRef.fromJson)) ??
        const [],
    childCount: readInt(json['child_count']) ?? 0,
    codexId: readString(json['codex_id']),
    collectionBookCount: readInt(json['collection_book_count']) ?? 0,
    collectionPageCount: readInt(json['collection_page_count']) ?? 0,
    containerKind: readString(json['container_kind']) ?? '',
    coverBookId: readString(json['cover_book_id']),
    coverImage: readString(json['cover_image']),
    description: readString(json['description']),
    diceMaterials: readList(json['dice_materials'], (e) => readString(e)) ?? const [],
    edition: readString(json['edition']) ?? '',
    gameType: readString(json['game_type']) ?? 'ttrpg',
    genre: readString(json['genre']),
    genres: readList(json['genres'], (e) => readString(e)) ?? const [],
    hasCover: readBool(json['has_cover']) ?? false,
    id: readString(json['id']) ?? '',
    isExplicit: readBool(json['is_explicit']) ?? false,
    isOnePage: readBool(json['is_one_page']) ?? false,
    isSystemAgnostic: readBool(json['is_system_agnostic']) ?? false,
    license: readString(json['license']) ?? '',
    name: readString(json['name']) ?? '',
    nameIsCustom: readBool(json['name_is_custom']) ?? false,
    parentId: readString(json['parent_id']),
    parentIsOnePage: readBool(json['parent_is_one_page']) ?? false,
    parentName: readString(json['parent_name']) ?? '',
    parentSystem: readString(json['parent_system']) ?? '',
    publishers:
        readList(json['publishers'], (e) => readObject(e, PublisherRef.fromJson)) ?? const [],
    slug: readString(json['slug']) ?? '',
    systemFamily: readString(json['system_family']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    totalPageCount: readInt(json['total_page_count']) ?? 0,
    urls: readList(json['urls'], (e) => readObject(e, LinkRef.fromJson)) ?? const [],
    year: readInt(json['year']),
  );

  final String accessLevel;
  final int bookCount;
  final int categoryDepth;
  final String? characterBuilderUrl;
  final List<LinkRef> characterBuilderUrls;
  final int childCount;
  final String? codexId;
  final int collectionBookCount;
  final int collectionPageCount;
  final String containerKind;
  final String? coverBookId;
  final String? coverImage;
  final String? description;
  final List<String> diceMaterials;
  final String edition;
  final String gameType;
  final String? genre;
  final List<String> genres;
  final bool hasCover;
  final String id;
  final bool isExplicit;
  final bool isOnePage;
  final bool isSystemAgnostic;
  final String license;
  final String name;
  final bool nameIsCustom;
  final String? parentId;
  final bool parentIsOnePage;
  final String parentName;
  final String parentSystem;
  final List<PublisherRef> publishers;
  final String slug;
  final String systemFamily;
  final List<String> tags;
  final int totalPageCount;
  final List<LinkRef> urls;
  final int? year;

  Map<String, Object?> toJson() => {
    'access_level': accessLevel,
    'book_count': bookCount,
    'category_depth': categoryDepth,
    'character_builder_url': characterBuilderUrl,
    'character_builder_urls': characterBuilderUrls.map((e) => e.toJson()).toList(),
    'child_count': childCount,
    'codex_id': codexId,
    'collection_book_count': collectionBookCount,
    'collection_page_count': collectionPageCount,
    'container_kind': containerKind,
    'cover_book_id': coverBookId,
    'cover_image': coverImage,
    'description': description,
    'dice_materials': diceMaterials.map((e) => e).toList(),
    'edition': edition,
    'game_type': gameType,
    'genre': genre,
    'genres': genres.map((e) => e).toList(),
    'has_cover': hasCover,
    'id': id,
    'is_explicit': isExplicit,
    'is_one_page': isOnePage,
    'is_system_agnostic': isSystemAgnostic,
    'license': license,
    'name': name,
    'name_is_custom': nameIsCustom,
    'parent_id': parentId,
    'parent_is_one_page': parentIsOnePage,
    'parent_name': parentName,
    'parent_system': parentSystem,
    'publishers': publishers.map((e) => e.toJson()).toList(),
    'slug': slug,
    'system_family': systemFamily,
    'tags': tags.map((e) => e).toList(),
    'total_page_count': totalPageCount,
    'urls': urls.map((e) => e.toJson()).toList(),
    'year': year,
  };
}

/// One page of the items inside a tagged folder.
class TagFolderItemsResponse {
  const TagFolderItemsResponse({this.items = const [], this.total = 0});

  factory TagFolderItemsResponse.fromJson(Map<String, Object?> json) => TagFolderItemsResponse(
    items: readList(json['items'], (e) => e) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<Object?> items;
  final int total;

  Map<String, Object?> toJson() => {'items': items.map((e) => e).toList(), 'total': total};
}

/// A tag's summary plus one page of the items carrying it directly.
class TagItemsResponse {
  const TagItemsResponse({
    this.category = '',
    this.counts = const {},
    this.display = '',
    this.folders = const [],
    this.internal = '',
    this.items = const [],
    this.total = 0,
  });

  factory TagItemsResponse.fromJson(Map<String, Object?> json) => TagItemsResponse(
    category: readString(json['category']) ?? '',
    counts: readMap(json['counts'], (e) => readInt(e)) ?? const {},
    display: readString(json['display']) ?? '',
    folders: readList(json['folders'], (e) => readObject(e, TaggedFolder.fromJson)) ?? const [],
    internal: readString(json['internal']) ?? '',
    items: readList(json['items'], (e) => e) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final String category;
  final Map<String, int> counts;
  final String display;
  final List<TaggedFolder> folders;
  final String internal;
  final List<Object?> items;
  final int total;

  Map<String, Object?> toJson() => {
    'category': category,
    'counts': counts,
    'display': display,
    'folders': folders.map((e) => e.toJson()).toList(),
    'internal': internal,
    'items': items.map((e) => e).toList(),
    'total': total,
  };
}

/// One row of the tags listing, after folder tags are merged in.
///
/// `category` comes from `tag_service.effective_category`, which always returns
/// a string. A folder-only tag has no `Tag` row, so its entry is built from
/// scratch by `_merge_folder_tags` — the same four keys either way, plus the
/// `is_favorite` flag the handler stamps on every row before returning.
class TagListItem {
  const TagListItem({
    this.category = '',
    this.count = 0,
    this.display = '',
    this.internal = '',
    this.isFavorite = false,
  });

  factory TagListItem.fromJson(Map<String, Object?> json) => TagListItem(
    category: readString(json['category']) ?? '',
    count: readInt(json['count']) ?? 0,
    display: readString(json['display']) ?? '',
    internal: readString(json['internal']) ?? '',
    isFavorite: readBool(json['is_favorite']) ?? false,
  );

  final String category;
  final int count;
  final String display;
  final String internal;
  final bool isFavorite;

  Map<String, Object?> toJson() => {
    'category': category,
    'count': count,
    'display': display,
    'internal': internal,
    'is_favorite': isFavorite,
  };
}

/// The result of a rename or merge — no `category` is returned by either.
class TagRenamedResponse {
  const TagRenamedResponse({this.display = '', this.internal = ''});

  factory TagRenamedResponse.fromJson(Map<String, Object?> json) => TagRenamedResponse(
    display: readString(json['display']) ?? '',
    internal: readString(json['internal']) ?? '',
  );

  final String display;
  final String internal;

  Map<String, Object?> toJson() => {'display': display, 'internal': internal};
}

class TaggedAudioItem {
  const TaggedAudioItem({
    this.duration = 0,
    this.fileSize,
    this.filename = '',
    this.hasArtwork = false,
    this.itemId = '',
    this.itemType = '',
    this.title = '',
  });

  factory TaggedAudioItem.fromJson(Map<String, Object?> json) => TaggedAudioItem(
    duration: readDouble(json['duration']) ?? 0,
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasArtwork: readBool(json['has_artwork']) ?? false,
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    title: readString(json['title']) ?? '',
  );

  final double duration;
  final int? fileSize;
  final String filename;
  final bool hasArtwork;
  final String itemId;
  final String itemType;
  final String title;

  Map<String, Object?> toJson() => {
    'duration': duration,
    'file_size': fileSize,
    'filename': filename,
    'has_artwork': hasArtwork,
    'item_id': itemId,
    'item_type': itemType,
    'title': title,
  };
}

class TaggedBookItem {
  const TaggedBookItem({
    this.category,
    this.hasThumbnail,
    this.indexFailed,
    this.indexed,
    this.itemId = '',
    this.itemType = '',
    this.pageCount,
    this.title = '',
  });

  factory TaggedBookItem.fromJson(Map<String, Object?> json) => TaggedBookItem(
    category: readString(json['category']),
    hasThumbnail: readBool(json['has_thumbnail']),
    indexFailed: readBool(json['index_failed']),
    indexed: readBool(json['indexed']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    pageCount: readInt(json['page_count']),
    title: readString(json['title']) ?? '',
  );

  final String? category;
  final bool? hasThumbnail;
  final bool? indexFailed;
  final bool? indexed;
  final String itemId;
  final String itemType;
  final int? pageCount;
  final String title;

  Map<String, Object?> toJson() => {
    'category': category,
    'has_thumbnail': hasThumbnail,
    'index_failed': indexFailed,
    'indexed': indexed,
    'item_id': itemId,
    'item_type': itemType,
    'page_count': pageCount,
    'title': title,
  };
}

/// A folder carrying the tag, with how many items it holds.
///
/// The items come a page at a time from ``/tags/{internal}/folder-items``,
/// addressed by ``key`` (the folder record's own path; ``path`` is for display).
class TaggedFolder {
  const TaggedFolder({this.count = 0, this.key = '', this.path = '', this.resourceType = ''});

  factory TaggedFolder.fromJson(Map<String, Object?> json) => TaggedFolder(
    count: readInt(json['count']) ?? 0,
    key: readString(json['key']) ?? '',
    path: readString(json['path']) ?? '',
    resourceType: readString(json['resource_type']) ?? '',
  );

  final int count;
  final String key;
  final String path;
  final String resourceType;

  Map<String, Object?> toJson() => {
    'count': count,
    'key': key,
    'path': path,
    'resource_type': resourceType,
  };
}

class TaggedMapItem {
  const TaggedMapItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.itemId = '',
    this.itemType = '',
  });

  factory TaggedMapItem.fromJson(Map<String, Object?> json) => TaggedMapItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String itemId;
  final String itemType;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'item_id': itemId,
    'item_type': itemType,
  };
}

class TaggedModelItem {
  const TaggedModelItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.isPresupported = false,
    this.isUnsupported = false,
    this.itemId = '',
    this.itemType = '',
    this.triangleCount,
  });

  factory TaggedModelItem.fromJson(Map<String, Object?> json) => TaggedModelItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    isPresupported: readBool(json['is_presupported']) ?? false,
    isUnsupported: readBool(json['is_unsupported']) ?? false,
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    triangleCount: readInt(json['triangle_count']),
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final bool isPresupported;
  final bool isUnsupported;
  final String itemId;
  final String itemType;
  final int? triangleCount;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'is_presupported': isPresupported,
    'is_unsupported': isUnsupported,
    'item_id': itemId,
    'item_type': itemType,
    'triangle_count': triangleCount,
  };
}

class TaggedSystemItem {
  const TaggedSystemItem({
    this.coverBookId,
    this.itemId = '',
    this.itemType = '',
    this.name = '',
    this.publishers = const [],
  });

  factory TaggedSystemItem.fromJson(Map<String, Object?> json) => TaggedSystemItem(
    coverBookId: readString(json['cover_book_id']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
    name: readString(json['name']) ?? '',
    publishers:
        readList(json['publishers'], (e) => readObject(e, PublisherRef.fromJson)) ?? const [],
  );

  final String? coverBookId;
  final String itemId;
  final String itemType;
  final String name;
  final List<PublisherRef> publishers;

  Map<String, Object?> toJson() => {
    'cover_book_id': coverBookId,
    'item_id': itemId,
    'item_type': itemType,
    'name': name,
    'publishers': publishers.map((e) => e.toJson()).toList(),
  };
}

class TaggedTokenItem {
  const TaggedTokenItem({
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.itemId = '',
    this.itemType = '',
  });

  factory TaggedTokenItem.fromJson(Map<String, Object?> json) => TaggedTokenItem(
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    itemId: readString(json['item_id']) ?? '',
    itemType: readString(json['item_type']) ?? '',
  );

  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String itemId;
  final String itemType;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'item_id': itemId,
    'item_type': itemType,
  };
}

class TagsResponse {
  const TagsResponse({this.tags = const []});

  factory TagsResponse.fromJson(Map<String, Object?> json) => TagsResponse(
    tags: readList(json['tags'], (e) => readObject(e, TagListItem.fromJson)) ?? const [],
  );

  final List<TagListItem> tags;

  Map<String, Object?> toJson() => {'tags': tags.map((e) => e.toJson()).toList()};
}

/// One PDF outline node; `children` nests the levels below it.
class TocEntry {
  const TocEntry({this.children = const [], this.level = 0, this.page = 0, this.title = ''});

  factory TocEntry.fromJson(Map<String, Object?> json) => TocEntry(
    children: readList(json['children'], (e) => readObject(e, TocEntry.fromJson)) ?? const [],
    level: readInt(json['level']) ?? 0,
    page: readInt(json['page']) ?? 0,
    title: readString(json['title']) ?? '',
  );

  final List<TocEntry> children;
  final int level;
  final int page;
  final String title;

  Map<String, Object?> toJson() => {
    'children': children.map((e) => e.toJson()).toList(),
    'level': level,
    'page': page,
    'title': title,
  };
}

class TocResponse {
  const TocResponse({this.toc = const []});

  factory TocResponse.fromJson(Map<String, Object?> json) =>
      TocResponse(toc: readList(json['toc'], (e) => readObject(e, TocEntry.fromJson)) ?? const []);

  final List<TocEntry> toc;

  Map<String, Object?> toJson() => {'toc': toc.map((e) => e.toJson()).toList()};
}

/// `GET /tokens/{id}` — token metadata, folder context, and image size.
///
/// `pixel_width`/`pixel_height` are None for archives and for any image PIL
/// cannot open.
class TokenDetailResponse {
  const TokenDetailResponse({
    this.addedAt,
    this.description,
    this.fileSize,
    this.filename = '',
    this.folderPath = '',
    this.folderTags = const [],
    this.hasThumbnail,
    this.id = '',
    this.isArchive = false,
    this.isExplicit = false,
    this.isMissing = false,
    this.isVideo = false,
    this.pixelHeight,
    this.pixelWidth,
    this.relativePath = '',
    this.sourceSystemId,
    this.tags = const [],
    this.variantCount = 0,
    this.variantKind = '',
    this.variantKinds,
    this.variantLabel = '',
    this.variantMainFilename = '',
    this.variantMainId,
    this.variantMainKind = '',
    this.variantMainLabel = '',
    this.variantParentId,
    this.variants = const [],
  });

  factory TokenDetailResponse.fromJson(Map<String, Object?> json) => TokenDetailResponse(
    addedAt: readString(json['added_at']),
    description: readString(json['description']),
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    folderPath: readString(json['folder_path']) ?? '',
    folderTags: readList(json['folder_tags'], (e) => readString(e)) ?? const [],
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isExplicit: readBool(json['is_explicit']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    isVideo: readBool(json['is_video']) ?? false,
    pixelHeight: readInt(json['pixel_height']),
    pixelWidth: readInt(json['pixel_width']),
    relativePath: readString(json['relative_path']) ?? '',
    sourceSystemId: readString(json['source_system_id']),
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKind: readString(json['variant_kind']) ?? '',
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
    variantLabel: readString(json['variant_label']) ?? '',
    variantMainFilename: readString(json['variant_main_filename']) ?? '',
    variantMainId: readString(json['variant_main_id']),
    variantMainKind: readString(json['variant_main_kind']) ?? '',
    variantMainLabel: readString(json['variant_main_label']) ?? '',
    variantParentId: readString(json['variant_parent_id']),
    variants: readList(json['variants'], (e) => readObject(e, VariantEntry.fromJson)) ?? const [],
  );

  final String? addedAt;
  final String? description;
  final int? fileSize;
  final String filename;
  final String folderPath;
  final List<String> folderTags;
  final bool? hasThumbnail;
  final String id;
  final bool isArchive;
  final bool isExplicit;
  final bool isMissing;
  final bool isVideo;
  final int? pixelHeight;
  final int? pixelWidth;
  final String relativePath;
  final String? sourceSystemId;
  final List<String> tags;
  final int variantCount;
  final String variantKind;
  final List<String>? variantKinds;
  final String variantLabel;
  final String variantMainFilename;
  final String? variantMainId;
  final String variantMainKind;
  final String variantMainLabel;
  final String? variantParentId;
  final List<VariantEntry> variants;

  Map<String, Object?> toJson() => {
    'added_at': addedAt,
    'description': description,
    'file_size': fileSize,
    'filename': filename,
    'folder_path': folderPath,
    'folder_tags': folderTags.map((e) => e).toList(),
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_archive': isArchive,
    'is_explicit': isExplicit,
    'is_missing': isMissing,
    'is_video': isVideo,
    'pixel_height': pixelHeight,
    'pixel_width': pixelWidth,
    'relative_path': relativePath,
    'source_system_id': sourceSystemId,
    'tags': tags.map((e) => e).toList(),
    'variant_count': variantCount,
    'variant_kind': variantKind,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
    'variant_label': variantLabel,
    'variant_main_filename': variantMainFilename,
    'variant_main_id': variantMainId,
    'variant_main_kind': variantMainKind,
    'variant_main_label': variantMainLabel,
    'variant_parent_id': variantParentId,
    'variants': variants.map((e) => e.toJson()).toList(),
  };
}

class TokenFoldersResponse {
  const TokenFoldersResponse({this.folders = const [], this.frameFolders = const []});

  factory TokenFoldersResponse.fromJson(Map<String, Object?> json) => TokenFoldersResponse(
    folders: readList(json['folders'], (e) => readObject(e, FolderTagsOut.fromJson)) ?? const [],
    frameFolders: readList(json['frame_folders'], (e) => readString(e)) ?? const [],
  );

  final List<FolderTagsOut> folders;
  final List<String> frameFolders;

  Map<String, Object?> toJson() => {
    'folders': folders.map((e) => e.toJson()).toList(),
    'frame_folders': frameFolders.map((e) => e).toList(),
  };
}

class TokenListResponse {
  const TokenListResponse({this.tokens = const [], this.total = 0});

  factory TokenListResponse.fromJson(Map<String, Object?> json) => TokenListResponse(
    tokens: readList(json['tokens'], (e) => readObject(e, TokenOut.fromJson)) ?? const [],
    total: readInt(json['total']) ?? 0,
  );

  final List<TokenOut> tokens;
  final int total;

  Map<String, Object?> toJson() => {
    'tokens': tokens.map((e) => e.toJson()).toList(),
    'total': total,
  };
}

/// One token, as returned by the list endpoint.
///
/// `description`/`file_size`/`has_thumbnail` are declared `default=...` on
/// `Token` rather than NOT NULL, so NULL is still representable (the default
/// applies at insert only, and rows predating a column migration keep NULL) —
/// hence Optional. `is_explicit`/`is_missing`/`is_archive` are coalesced with
/// `bool(...)` by the handler and stay required.
class TokenOut {
  const TokenOut({
    this.addedAt,
    this.description,
    this.fileSize,
    this.filename = '',
    this.hasThumbnail,
    this.id = '',
    this.isArchive = false,
    this.isExplicit = false,
    this.isMissing = false,
    this.isVideo = false,
    this.relativePath = '',
    this.tags = const [],
    this.variantCount = 0,
    this.variantKinds,
  });

  factory TokenOut.fromJson(Map<String, Object?> json) => TokenOut(
    addedAt: readString(json['added_at']),
    description: readString(json['description']),
    fileSize: readInt(json['file_size']),
    filename: readString(json['filename']) ?? '',
    hasThumbnail: readBool(json['has_thumbnail']),
    id: readString(json['id']) ?? '',
    isArchive: readBool(json['is_archive']) ?? false,
    isExplicit: readBool(json['is_explicit']) ?? false,
    isMissing: readBool(json['is_missing']) ?? false,
    isVideo: readBool(json['is_video']) ?? false,
    relativePath: readString(json['relative_path']) ?? '',
    tags: readList(json['tags'], (e) => readString(e)) ?? const [],
    variantCount: readInt(json['variant_count']) ?? 0,
    variantKinds: readList(json['variant_kinds'], (e) => readString(e)),
  );

  final String? addedAt;
  final String? description;
  final int? fileSize;
  final String filename;
  final bool? hasThumbnail;
  final String id;
  final bool isArchive;
  final bool isExplicit;
  final bool isMissing;
  final bool isVideo;
  final String relativePath;
  final List<String> tags;
  final int variantCount;
  final List<String>? variantKinds;

  Map<String, Object?> toJson() => {
    'added_at': addedAt,
    'description': description,
    'file_size': fileSize,
    'filename': filename,
    'has_thumbnail': hasThumbnail,
    'id': id,
    'is_archive': isArchive,
    'is_explicit': isExplicit,
    'is_missing': isMissing,
    'is_video': isVideo,
    'relative_path': relativePath,
    'tags': tags.map((e) => e).toList(),
    'variant_count': variantCount,
    'variant_kinds': variantKinds?.map((e) => e).toList(),
  };
}

class TokenUpdate {
  const TokenUpdate({this.description, this.isExplicit, this.tags});

  factory TokenUpdate.fromJson(Map<String, Object?> json) => TokenUpdate(
    description: readString(json['description']),
    isExplicit: readBool(json['is_explicit']),
    tags: readList(json['tags'], (e) => readString(e)),
  );

  final String? description;
  final bool? isExplicit;
  final List<String>? tags;

  Map<String, Object?> toJson() => {
    'description': description,
    'is_explicit': isExplicit,
    'tags': tags?.map((e) => e).toList(),
  };
}

/// A player the character could be handed to.
class TransferCandidate {
  const TransferCandidate({this.name = '', this.userId = ''});

  factory TransferCandidate.fromJson(Map<String, Object?> json) => TransferCandidate(
    name: readString(json['name']) ?? '',
    userId: readString(json['user_id']) ?? '',
  );

  final String name;
  final String userId;

  Map<String, Object?> toJson() => {'name': name, 'user_id': userId};
}

/// The visibility subset any authenticated user may read.
class UISettingsResponse {
  const UISettingsResponse({
    this.apiKeysEnabled = false,
    this.campaignUploadMaxFileMb = 0,
    this.campaignUploadMaxTotalMb = 0,
    this.campaignUploadsDisabled = false,
    this.guestAccessEnabled = false,
    this.hideArmies = false,
    this.hideArmory = false,
    this.hideAudio = false,
    this.hideCampaigns = false,
    this.hideLeagues = false,
    this.hideLibrary = false,
    this.hideMaps = false,
    this.hideModels = false,
    this.hideTokens = false,
    this.libraryWritable = false,
    this.mcpEnabled = false,
    this.shareLinksEnabled = false,
    this.showStatAudio = false,
    this.showStatBooks = false,
    this.showStatLibrarySize = false,
    this.showStatMaps = false,
    this.showStatModels = false,
    this.showStatPages = false,
    this.showStatSize = false,
    this.showStatSystems = false,
    this.showStatTokens = false,
    this.sidebarStats,
  });

  factory UISettingsResponse.fromJson(Map<String, Object?> json) => UISettingsResponse(
    apiKeysEnabled: readBool(json['api_keys_enabled']) ?? false,
    campaignUploadMaxFileMb: readInt(json['campaign_upload_max_file_mb']) ?? 0,
    campaignUploadMaxTotalMb: readInt(json['campaign_upload_max_total_mb']) ?? 0,
    campaignUploadsDisabled: readBool(json['campaign_uploads_disabled']) ?? false,
    guestAccessEnabled: readBool(json['guest_access_enabled']) ?? false,
    hideArmies: readBool(json['hide_armies']) ?? false,
    hideArmory: readBool(json['hide_armory']) ?? false,
    hideAudio: readBool(json['hide_audio']) ?? false,
    hideCampaigns: readBool(json['hide_campaigns']) ?? false,
    hideLeagues: readBool(json['hide_leagues']) ?? false,
    hideLibrary: readBool(json['hide_library']) ?? false,
    hideMaps: readBool(json['hide_maps']) ?? false,
    hideModels: readBool(json['hide_models']) ?? false,
    hideTokens: readBool(json['hide_tokens']) ?? false,
    libraryWritable: readBool(json['library_writable']) ?? false,
    mcpEnabled: readBool(json['mcp_enabled']) ?? false,
    shareLinksEnabled: readBool(json['share_links_enabled']) ?? false,
    showStatAudio: readBool(json['show_stat_audio']) ?? false,
    showStatBooks: readBool(json['show_stat_books']) ?? false,
    showStatLibrarySize: readBool(json['show_stat_library_size']) ?? false,
    showStatMaps: readBool(json['show_stat_maps']) ?? false,
    showStatModels: readBool(json['show_stat_models']) ?? false,
    showStatPages: readBool(json['show_stat_pages']) ?? false,
    showStatSize: readBool(json['show_stat_size']) ?? false,
    showStatSystems: readBool(json['show_stat_systems']) ?? false,
    showStatTokens: readBool(json['show_stat_tokens']) ?? false,
    sidebarStats: readList(json['sidebar_stats'], (e) => readString(e)),
  );

  final bool apiKeysEnabled;
  final int campaignUploadMaxFileMb;
  final int campaignUploadMaxTotalMb;
  final bool campaignUploadsDisabled;
  final bool guestAccessEnabled;
  final bool hideArmies;
  final bool hideArmory;
  final bool hideAudio;
  final bool hideCampaigns;
  final bool hideLeagues;
  final bool hideLibrary;
  final bool hideMaps;
  final bool hideModels;
  final bool hideTokens;
  final bool libraryWritable;
  final bool mcpEnabled;
  final bool shareLinksEnabled;
  final bool showStatAudio;
  final bool showStatBooks;
  final bool showStatLibrarySize;
  final bool showStatMaps;
  final bool showStatModels;
  final bool showStatPages;
  final bool showStatSize;
  final bool showStatSystems;
  final bool showStatTokens;
  final List<String>? sidebarStats;

  Map<String, Object?> toJson() => {
    'api_keys_enabled': apiKeysEnabled,
    'campaign_upload_max_file_mb': campaignUploadMaxFileMb,
    'campaign_upload_max_total_mb': campaignUploadMaxTotalMb,
    'campaign_uploads_disabled': campaignUploadsDisabled,
    'guest_access_enabled': guestAccessEnabled,
    'hide_armies': hideArmies,
    'hide_armory': hideArmory,
    'hide_audio': hideAudio,
    'hide_campaigns': hideCampaigns,
    'hide_leagues': hideLeagues,
    'hide_library': hideLibrary,
    'hide_maps': hideMaps,
    'hide_models': hideModels,
    'hide_tokens': hideTokens,
    'library_writable': libraryWritable,
    'mcp_enabled': mcpEnabled,
    'share_links_enabled': shareLinksEnabled,
    'show_stat_audio': showStatAudio,
    'show_stat_books': showStatBooks,
    'show_stat_library_size': showStatLibrarySize,
    'show_stat_maps': showStatMaps,
    'show_stat_models': showStatModels,
    'show_stat_pages': showStatPages,
    'show_stat_size': showStatSize,
    'show_stat_systems': showStatSystems,
    'show_stat_tokens': showStatTokens,
    'sidebar_stats': sidebarStats?.map((e) => e).toList(),
  };
}

class UpdateAllResponse {
  const UpdateAllResponse({this.failed = const [], this.status = '', this.updated = const []});

  factory UpdateAllResponse.fromJson(Map<String, Object?> json) => UpdateAllResponse(
    failed: readList(json['failed'], (e) => readObject(e, AddonUpdateFailure.fromJson)) ?? const [],
    status: readString(json['status']) ?? '',
    updated: readList(json['updated'], (e) => readObject(e, AddonUpdated.fromJson)) ?? const [],
  );

  final List<AddonUpdateFailure> failed;
  final String status;
  final List<AddonUpdated> updated;

  Map<String, Object?> toJson() => {
    'failed': failed.map((e) => e.toJson()).toList(),
    'status': status,
    'updated': updated.map((e) => e.toJson()).toList(),
  };
}

class UserCreate {
  const UserCreate({
    this.allowExplicit,
    this.apiKeysEnabled,
    this.campaignAccess,
    this.email,
    this.password,
    this.role = 'player',
    this.shareLinks,
    this.username = '',
  });

  factory UserCreate.fromJson(Map<String, Object?> json) => UserCreate(
    allowExplicit: readBool(json['allow_explicit']),
    apiKeysEnabled: readBool(json['api_keys_enabled']),
    campaignAccess: readBool(json['campaign_access']),
    email: readString(json['email']),
    password: readString(json['password']),
    role: readString(json['role']) ?? 'player',
    shareLinks: readString(json['share_links']),
    username: readString(json['username']) ?? '',
  );

  final bool? allowExplicit;
  final bool? apiKeysEnabled;
  final bool? campaignAccess;
  final String? email;
  final String? password;
  final String role;
  final String? shareLinks;
  final String username;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'api_keys_enabled': apiKeysEnabled,
    'campaign_access': campaignAccess,
    'email': email,
    'password': password,
    'role': role,
    'share_links': shareLinks,
    'username': username,
  };
}

class UserImporterInstalled {
  const UserImporterInstalled({this.id = '', this.name = '', this.version = ''});

  factory UserImporterInstalled.fromJson(Map<String, Object?> json) => UserImporterInstalled(
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    version: readString(json['version']) ?? '',
  );

  final String id;
  final String name;
  final String version;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'version': version};
}

/// A user row in the admin list, and the body returned by create/convert.
///
/// The three handlers emit slightly different subsets of these keys — the admin
/// list and `convert_guest` include `display_name`/`created_at`, `create_user`
/// does not — so every key that is not in all of them is Optional.
class UserOut {
  const UserOut({
    this.allowExplicit = false,
    this.apiKeysEnabled = false,
    this.campaignAccess = false,
    this.campaignCount = 0,
    this.createdAt,
    this.displayName,
    this.email,
    this.explicitLocked = false,
    this.id = '',
    this.lastActiveAt,
    this.lastLoginAt,
    this.oidcLinked = false,
    this.role,
    this.shareLinks = 'role',
    this.shareLinksAllowed = false,
    this.shareLinksSource = 'role',
    this.username = '',
  });

  factory UserOut.fromJson(Map<String, Object?> json) => UserOut(
    allowExplicit: readBool(json['allow_explicit']) ?? false,
    apiKeysEnabled: readBool(json['api_keys_enabled']) ?? false,
    campaignAccess: readBool(json['campaign_access']) ?? false,
    campaignCount: readInt(json['campaign_count']) ?? 0,
    createdAt: readString(json['created_at']),
    displayName: readString(json['display_name']),
    email: readString(json['email']),
    explicitLocked: readBool(json['explicit_locked']) ?? false,
    id: readString(json['id']) ?? '',
    lastActiveAt: readString(json['last_active_at']),
    lastLoginAt: readString(json['last_login_at']),
    oidcLinked: readBool(json['oidc_linked']) ?? false,
    role: readString(json['role']),
    shareLinks: readString(json['share_links']) ?? 'role',
    shareLinksAllowed: readBool(json['share_links_allowed']) ?? false,
    shareLinksSource: readString(json['share_links_source']) ?? 'role',
    username: readString(json['username']) ?? '',
  );

  final bool allowExplicit;
  final bool apiKeysEnabled;
  final bool campaignAccess;
  final int campaignCount;
  final String? createdAt;
  final String? displayName;
  final String? email;
  final bool explicitLocked;
  final String id;
  final String? lastActiveAt;
  final String? lastLoginAt;
  final bool oidcLinked;
  final String? role;
  final String shareLinks;
  final bool shareLinksAllowed;
  final String shareLinksSource;
  final String username;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'api_keys_enabled': apiKeysEnabled,
    'campaign_access': campaignAccess,
    'campaign_count': campaignCount,
    'created_at': createdAt,
    'display_name': displayName,
    'email': email,
    'explicit_locked': explicitLocked,
    'id': id,
    'last_active_at': lastActiveAt,
    'last_login_at': lastLoginAt,
    'oidc_linked': oidcLinked,
    'role': role,
    'share_links': shareLinks,
    'share_links_allowed': shareLinksAllowed,
    'share_links_source': shareLinksSource,
    'username': username,
  };
}

class UserUpdate {
  const UserUpdate({
    this.allowExplicit,
    this.apiKeysEnabled,
    this.campaignAccess,
    this.email,
    this.password,
    this.role,
    this.shareLinks,
  });

  factory UserUpdate.fromJson(Map<String, Object?> json) => UserUpdate(
    allowExplicit: readBool(json['allow_explicit']),
    apiKeysEnabled: readBool(json['api_keys_enabled']),
    campaignAccess: readBool(json['campaign_access']),
    email: readString(json['email']),
    password: readString(json['password']),
    role: readString(json['role']),
    shareLinks: readString(json['share_links']),
  );

  final bool? allowExplicit;
  final bool? apiKeysEnabled;
  final bool? campaignAccess;
  final String? email;
  final String? password;
  final String? role;
  final String? shareLinks;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'api_keys_enabled': apiKeysEnabled,
    'campaign_access': campaignAccess,
    'email': email,
    'password': password,
    'role': role,
    'share_links': shareLinks,
  };
}

/// `update_user` returns a deliberately narrower body than `UserOut`.
class UserUpdateResponse {
  const UserUpdateResponse({
    this.allowExplicit = false,
    this.apiKeysEnabled = false,
    this.campaignAccess = false,
    this.email,
    this.id = '',
    this.role,
    this.shareLinks = 'role',
    this.shareLinksAllowed = false,
    this.shareLinksSource = 'role',
    this.username = '',
  });

  factory UserUpdateResponse.fromJson(Map<String, Object?> json) => UserUpdateResponse(
    allowExplicit: readBool(json['allow_explicit']) ?? false,
    apiKeysEnabled: readBool(json['api_keys_enabled']) ?? false,
    campaignAccess: readBool(json['campaign_access']) ?? false,
    email: readString(json['email']),
    id: readString(json['id']) ?? '',
    role: readString(json['role']),
    shareLinks: readString(json['share_links']) ?? 'role',
    shareLinksAllowed: readBool(json['share_links_allowed']) ?? false,
    shareLinksSource: readString(json['share_links_source']) ?? 'role',
    username: readString(json['username']) ?? '',
  );

  final bool allowExplicit;
  final bool apiKeysEnabled;
  final bool campaignAccess;
  final String? email;
  final String id;
  final String? role;
  final String shareLinks;
  final bool shareLinksAllowed;
  final String shareLinksSource;
  final String username;

  Map<String, Object?> toJson() => {
    'allow_explicit': allowExplicit,
    'api_keys_enabled': apiKeysEnabled,
    'campaign_access': campaignAccess,
    'email': email,
    'id': id,
    'role': role,
    'share_links': shareLinks,
    'share_links_allowed': shareLinksAllowed,
    'share_links_source': shareLinksSource,
    'username': username,
  };
}

/// One schema validator that fired against a character.
class ValidatorResult {
  const ValidatorResult({this.field, this.message = '', this.rule = '', this.severity = 'warning'});

  factory ValidatorResult.fromJson(Map<String, Object?> json) => ValidatorResult(
    field: readString(json['field']),
    message: readString(json['message']) ?? '',
    rule: readString(json['rule']) ?? '',
    severity: readString(json['severity']) ?? 'warning',
  );

  final String? field;
  final String message;
  final String rule;
  final String severity;

  Map<String, Object?> toJson() => {
    'field': field,
    'message': message,
    'rule': rule,
    'severity': severity,
  };
}

/// One row of a version picker: another copy of the same thing.
///
/// Mirrors `services.variants.serialize_variant`. The collection-specific
/// fields are optional rather than branching this model per resource type —
/// a map has no page count, a token has no title.
class VariantEntry {
  const VariantEntry({
    this.fileSize = 0,
    this.filename = '',
    this.id = '',
    this.isMissing = false,
    this.kind = '',
    this.label = '',
    this.mimeType,
    this.pageCount,
    this.relativePath = '',
    this.title,
  });

  factory VariantEntry.fromJson(Map<String, Object?> json) => VariantEntry(
    fileSize: readInt(json['file_size']) ?? 0,
    filename: readString(json['filename']) ?? '',
    id: readString(json['id']) ?? '',
    isMissing: readBool(json['is_missing']) ?? false,
    kind: readString(json['kind']) ?? '',
    label: readString(json['label']) ?? '',
    mimeType: readString(json['mime_type']),
    pageCount: readInt(json['page_count']),
    relativePath: readString(json['relative_path']) ?? '',
    title: readString(json['title']),
  );

  final int fileSize;
  final String filename;
  final String id;
  final bool isMissing;
  final String kind;
  final String label;
  final String? mimeType;
  final int? pageCount;
  final String relativePath;
  final String? title;

  Map<String, Object?> toJson() => {
    'file_size': fileSize,
    'filename': filename,
    'id': id,
    'is_missing': isMissing,
    'kind': kind,
    'label': label,
    'mime_type': mimeType,
    'page_count': pageCount,
    'relative_path': relativePath,
    'title': title,
  };
}

/// The parent of an item that is itself a variant, named for the UI.
///
/// `VariantEntry` describes a family member seen from the parent; this is the
/// same relationship read from the other end, plus the size of the family it
/// heads. The duplicate compare view needs it to turn "promote its main version
/// instead" from a description of a dead end into something the user can act
/// on.
class VariantMain {
  const VariantMain({
    this.filename = '',
    this.id = '',
    this.relativePath = '',
    this.title,
    this.variantCount = 0,
  });

  factory VariantMain.fromJson(Map<String, Object?> json) => VariantMain(
    filename: readString(json['filename']) ?? '',
    id: readString(json['id']) ?? '',
    relativePath: readString(json['relative_path']) ?? '',
    title: readString(json['title']),
    variantCount: readInt(json['variant_count']) ?? 0,
  );

  final String filename;
  final String id;
  final String relativePath;
  final String? title;
  final int variantCount;

  Map<String, Object?> toJson() => {
    'filename': filename,
    'id': id,
    'relative_path': relativePath,
    'title': title,
    'variant_count': variantCount,
  };
}

class VariantRule {
  const VariantRule({
    this.collection,
    this.kind,
    this.label = '',
    this.match = '',
    this.value = '',
  });

  factory VariantRule.fromJson(Map<String, Object?> json) => VariantRule(
    collection: readString(json['collection']),
    kind: readString(json['kind']),
    label: readString(json['label']) ?? '',
    match: readString(json['match']) ?? '',
    value: readString(json['value']) ?? '',
  );

  final String? collection;
  final String? kind;
  final String label;
  final String match;
  final String value;

  Map<String, Object?> toJson() => {
    'collection': collection,
    'kind': kind,
    'label': label,
    'match': match,
    'value': value,
  };
}

class VariantRulesIn {
  const VariantRulesIn({this.rules = const []});

  factory VariantRulesIn.fromJson(Map<String, Object?> json) => VariantRulesIn(
    rules: readList(json['rules'], (e) => readObject(e, VariantRule.fromJson)) ?? const [],
  );

  final List<VariantRule> rules;

  Map<String, Object?> toJson() => {'rules': rules.map((e) => e.toJson()).toList()};
}

class VariantRulesResponse {
  const VariantRulesResponse({this.rules = const []});

  factory VariantRulesResponse.fromJson(Map<String, Object?> json) => VariantRulesResponse(
    rules: readList(json['rules'], (e) => readObject(e, VariantRule.fromJson)) ?? const [],
  );

  final List<VariantRule> rules;

  Map<String, Object?> toJson() => {'rules': rules.map((e) => e.toJson()).toList()};
}

/// Parsed Universal VTT metadata (`GET /maps/{id}/vtt/data`).
///
/// Every field is Optional/defaulted: exporters differ in which keys they write,
/// and a file may legitimately have no lights, portals, or walls.
class VttDataResponse {
  const VttDataResponse({
    this.format,
    this.gridHeight,
    this.gridWidth,
    this.hasImage = false,
    this.lightCount = 0,
    this.objectWallCount = 0,
    this.pixelsPerGrid,
    this.portalCount = 0,
    this.wallCount = 0,
  });

  factory VttDataResponse.fromJson(Map<String, Object?> json) => VttDataResponse(
    format: readDouble(json['format']),
    gridHeight: readDouble(json['grid_height']),
    gridWidth: readDouble(json['grid_width']),
    hasImage: readBool(json['has_image']) ?? false,
    lightCount: readInt(json['light_count']) ?? 0,
    objectWallCount: readInt(json['object_wall_count']) ?? 0,
    pixelsPerGrid: readInt(json['pixels_per_grid']),
    portalCount: readInt(json['portal_count']) ?? 0,
    wallCount: readInt(json['wall_count']) ?? 0,
  );

  final double? format;
  final double? gridHeight;
  final double? gridWidth;
  final bool hasImage;
  final int lightCount;
  final int objectWallCount;
  final int? pixelsPerGrid;
  final int portalCount;
  final int wallCount;

  Map<String, Object?> toJson() => {
    'format': format,
    'grid_height': gridHeight,
    'grid_width': gridWidth,
    'has_image': hasImage,
    'light_count': lightCount,
    'object_wall_count': objectWallCount,
    'pixels_per_grid': pixelsPerGrid,
    'portal_count': portalCount,
    'wall_count': wallCount,
  };
}

/// A page linking here. ``via_pin`` when a pin on its map is (one of) the links.
class WikiBacklinkOut {
  const WikiBacklinkOut({
    this.icon,
    this.iconColor,
    this.id = '',
    this.pageType,
    this.parentId,
    this.sessionDate,
    this.slug = '',
    this.sortOrder,
    this.title = '',
    this.updatedAt,
    this.viaPin = false,
    this.visibility,
  });

  factory WikiBacklinkOut.fromJson(Map<String, Object?> json) => WikiBacklinkOut(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    slug: readString(json['slug']) ?? '',
    sortOrder: readInt(json['sort_order']),
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
    viaPin: readBool(json['via_pin']) ?? false,
    visibility: readString(json['visibility']),
  );

  final String? icon;
  final String? iconColor;
  final String id;
  final String? pageType;
  final String? parentId;
  final String? sessionDate;
  final String slug;
  final int? sortOrder;
  final String title;
  final String? updatedAt;
  final bool viaPin;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'slug': slug,
    'sort_order': sortOrder,
    'title': title,
    'updated_at': updatedAt,
    'via_pin': viaPin,
    'visibility': visibility,
  };
}

/// One ATX heading from ``wikilinks.extract_headings``.
class WikiHeadingOut {
  const WikiHeadingOut({this.level = 0, this.text = ''});

  factory WikiHeadingOut.fromJson(Map<String, Object?> json) =>
      WikiHeadingOut(level: readInt(json['level']) ?? 0, text: readString(json['text']) ?? '');

  final int level;
  final String text;

  Map<String, Object?> toJson() => {'level': level, 'text': text};
}

/// ``list_history`` - a page's versions, newest first.
class WikiHistoryOut {
  const WikiHistoryOut({this.canRestore = false, this.pageId = '', this.revisions = const []});

  factory WikiHistoryOut.fromJson(Map<String, Object?> json) => WikiHistoryOut(
    canRestore: readBool(json['can_restore']) ?? false,
    pageId: readString(json['page_id']) ?? '',
    revisions:
        readList(json['revisions'], (e) => readObject(e, WikiRevisionSummaryOut.fromJson)) ??
        const [],
  );

  final bool canRestore;
  final String pageId;
  final List<WikiRevisionSummaryOut> revisions;

  Map<String, Object?> toJson() => {
    'can_restore': canRestore,
    'page_id': pageId,
    'revisions': revisions.map((e) => e.toJson()).toList(),
  };
}

class WikiImportOut {
  const WikiImportOut({this.format = '', this.imported = 0, this.pages = const []});

  factory WikiImportOut.fromJson(Map<String, Object?> json) => WikiImportOut(
    format: readString(json['format']) ?? '',
    imported: readInt(json['imported']) ?? 0,
    pages: readList(json['pages'], (e) => readObject(e, WikiPageSummaryOut.fromJson)) ?? const [],
  );

  final String format;
  final int imported;
  final List<WikiPageSummaryOut> pages;

  Map<String, Object?> toJson() => {
    'format': format,
    'imported': imported,
    'pages': pages.map((e) => e.toJson()).toList(),
  };
}

/// What a map page shows, from ``_wiki_maps.resolve_page_map``.
///
/// ``source`` is ``library`` (a library map, by ``id``), ``file`` (the
/// campaign's own image, by ``id``), ``missing`` (its picture has gone, so
/// the page renders a placeholder with Replace map and keeps its pins),
/// ``none`` (no picture chosen yet), or ``hidden`` (a picture this viewer may
/// not see, such as a map the campaign links as GM-only; no id or name).
class WikiMapOut {
  const WikiMapOut({this.hasThumbnail = false, this.id, this.name, this.source = ''});

  factory WikiMapOut.fromJson(Map<String, Object?> json) => WikiMapOut(
    hasThumbnail: readBool(json['has_thumbnail']) ?? false,
    id: readString(json['id']),
    name: readString(json['name']),
    source: readString(json['source']) ?? '',
  );

  final bool hasThumbnail;
  final String? id;
  final String? name;
  final String source;

  Map<String, Object?> toJson() => {
    'has_thumbnail': hasThumbnail,
    'id': id,
    'name': name,
    'source': source,
  };
}

class WikiMapPinCreate {
  const WikiMapPinCreate({
    this.icon,
    this.iconColor,
    this.label = '',
    this.targetPageId,
    this.targetTitle,
    this.visibility = 'page',
    this.x = 0,
    this.y = 0,
  });

  factory WikiMapPinCreate.fromJson(Map<String, Object?> json) => WikiMapPinCreate(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    label: readString(json['label']) ?? '',
    targetPageId: readString(json['target_page_id']),
    targetTitle: readString(json['target_title']),
    visibility: readString(json['visibility']) ?? 'page',
    x: readDouble(json['x']) ?? 0,
    y: readDouble(json['y']) ?? 0,
  );

  final String? icon;
  final String? iconColor;
  final String label;
  final String? targetPageId;
  final String? targetTitle;
  final String visibility;
  final double x;
  final double y;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'label': label,
    'target_page_id': targetPageId,
    'target_title': targetTitle,
    'visibility': visibility,
    'x': x,
    'y': y,
  };
}

/// One pin as this viewer may see it, from ``_wiki_maps.pin_out``.
class WikiMapPinOut {
  const WikiMapPinOut({
    this.canEdit = false,
    this.icon,
    this.iconColor,
    this.id = '',
    this.label = '',
    this.sortOrder = 0,
    this.targetIcon,
    this.targetIconColor,
    this.targetPageId,
    this.targetTitle,
    this.visibility = '',
    this.x = 0,
    this.y = 0,
  });

  factory WikiMapPinOut.fromJson(Map<String, Object?> json) => WikiMapPinOut(
    canEdit: readBool(json['can_edit']) ?? false,
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    label: readString(json['label']) ?? '',
    sortOrder: readInt(json['sort_order']) ?? 0,
    targetIcon: readString(json['target_icon']),
    targetIconColor: readString(json['target_icon_color']),
    targetPageId: readString(json['target_page_id']),
    targetTitle: readString(json['target_title']),
    visibility: readString(json['visibility']) ?? '',
    x: readDouble(json['x']) ?? 0,
    y: readDouble(json['y']) ?? 0,
  );

  final bool canEdit;
  final String? icon;
  final String? iconColor;
  final String id;
  final String label;
  final int sortOrder;
  final String? targetIcon;
  final String? targetIconColor;
  final String? targetPageId;
  final String? targetTitle;
  final String visibility;
  final double x;
  final double y;

  Map<String, Object?> toJson() => {
    'can_edit': canEdit,
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'label': label,
    'sort_order': sortOrder,
    'target_icon': targetIcon,
    'target_icon_color': targetIconColor,
    'target_page_id': targetPageId,
    'target_title': targetTitle,
    'visibility': visibility,
    'x': x,
    'y': y,
  };
}

class WikiMapPinUpdate {
  const WikiMapPinUpdate({
    this.icon,
    this.iconColor,
    this.label,
    this.targetPageId,
    this.targetTitle,
    this.visibility,
    this.x,
    this.y,
  });

  factory WikiMapPinUpdate.fromJson(Map<String, Object?> json) => WikiMapPinUpdate(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    label: readString(json['label']),
    targetPageId: readString(json['target_page_id']),
    targetTitle: readString(json['target_title']),
    visibility: readString(json['visibility']),
    x: readDouble(json['x']),
    y: readDouble(json['y']),
  );

  final String? icon;
  final String? iconColor;
  final String? label;
  final String? targetPageId;
  final String? targetTitle;
  final String? visibility;
  final double? x;
  final double? y;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'label': label,
    'target_page_id': targetPageId,
    'target_title': targetTitle,
    'visibility': visibility,
    'x': x,
    'y': y,
  };
}

class WikiPageCreate {
  const WikiPageCreate({
    this.autosave = false,
    this.body = '',
    this.icon,
    this.iconColor,
    this.mapFileId,
    this.mapId,
    this.pageType = 'note',
    this.parentId,
    this.sessionDate,
    this.sharedUserIds,
    this.sharedWriteUserIds,
    this.title = '',
    this.visibility = 'gm',
  });

  factory WikiPageCreate.fromJson(Map<String, Object?> json) => WikiPageCreate(
    autosave: readBool(json['autosave']) ?? false,
    body: readString(json['body']) ?? '',
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    mapFileId: readString(json['map_file_id']),
    mapId: readString(json['map_id']),
    pageType: readString(json['page_type']) ?? 'note',
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    sharedWriteUserIds: readList(json['shared_write_user_ids'], (e) => readString(e)),
    title: readString(json['title']) ?? '',
    visibility: readString(json['visibility']) ?? 'gm',
  );

  final bool autosave;
  final String body;
  final String? icon;
  final String? iconColor;
  final String? mapFileId;
  final String? mapId;
  final String pageType;
  final String? parentId;
  final String? sessionDate;
  final List<String>? sharedUserIds;
  final List<String>? sharedWriteUserIds;
  final String title;
  final String visibility;

  Map<String, Object?> toJson() => {
    'autosave': autosave,
    'body': body,
    'icon': icon,
    'icon_color': iconColor,
    'map_file_id': mapFileId,
    'map_id': mapId,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'shared_write_user_ids': sharedWriteUserIds?.map((e) => e).toList(),
    'title': title,
    'visibility': visibility,
  };
}

/// One page in full, from ``get_page``.
class WikiPageDetailOut {
  const WikiPageDetailOut({
    this.backlinks = const [],
    this.body,
    this.campaignId = '',
    this.canClassify = false,
    this.canDelete = false,
    this.canEdit = false,
    this.createdById,
    this.createdByName,
    this.icon,
    this.iconColor,
    this.id = '',
    this.isHidden = false,
    this.isMine = false,
    this.map,
    this.pageType,
    this.parentId,
    this.pins = const [],
    this.sessionDate,
    this.sharedUserIds = const [],
    this.sharedWriteUserIds = const [],
    this.slug = '',
    this.title = '',
    this.updatedAt,
    this.visibility,
  });

  factory WikiPageDetailOut.fromJson(Map<String, Object?> json) => WikiPageDetailOut(
    backlinks:
        readList(json['backlinks'], (e) => readObject(e, WikiBacklinkOut.fromJson)) ?? const [],
    body: readString(json['body']),
    campaignId: readString(json['campaign_id']) ?? '',
    canClassify: readBool(json['can_classify']) ?? false,
    canDelete: readBool(json['can_delete']) ?? false,
    canEdit: readBool(json['can_edit']) ?? false,
    createdById: readString(json['created_by_id']),
    createdByName: readString(json['created_by_name']),
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    isHidden: readBool(json['is_hidden']) ?? false,
    isMine: readBool(json['is_mine']) ?? false,
    map: readObject(json['map'], WikiMapOut.fromJson),
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    pins: readList(json['pins'], (e) => readObject(e, WikiMapPinOut.fromJson)) ?? const [],
    sessionDate: readString(json['session_date']),
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)) ?? const [],
    sharedWriteUserIds: readList(json['shared_write_user_ids'], (e) => readString(e)) ?? const [],
    slug: readString(json['slug']) ?? '',
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
    visibility: readString(json['visibility']),
  );

  final List<WikiBacklinkOut> backlinks;
  final String? body;
  final String campaignId;
  final bool canClassify;
  final bool canDelete;
  final bool canEdit;
  final String? createdById;
  final String? createdByName;
  final String? icon;
  final String? iconColor;
  final String id;
  final bool isHidden;
  final bool isMine;
  final WikiMapOut? map;
  final String? pageType;
  final String? parentId;
  final List<WikiMapPinOut> pins;
  final String? sessionDate;
  final List<String> sharedUserIds;
  final List<String> sharedWriteUserIds;
  final String slug;
  final String title;
  final String? updatedAt;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'backlinks': backlinks.map((e) => e.toJson()).toList(),
    'body': body,
    'campaign_id': campaignId,
    'can_classify': canClassify,
    'can_delete': canDelete,
    'can_edit': canEdit,
    'created_by_id': createdById,
    'created_by_name': createdByName,
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'is_hidden': isHidden,
    'is_mine': isMine,
    'map': map?.toJson(),
    'page_type': pageType,
    'parent_id': parentId,
    'pins': pins.map((e) => e.toJson()).toList(),
    'session_date': sessionDate,
    'shared_user_ids': sharedUserIds.map((e) => e).toList(),
    'shared_write_user_ids': sharedWriteUserIds.map((e) => e).toList(),
    'slug': slug,
    'title': title,
    'updated_at': updatedAt,
    'visibility': visibility,
  };
}

/// ``hide_page`` / ``unhide_page`` — ``{"ok", "hidden"}``.
class WikiPageHiddenOut {
  const WikiPageHiddenOut({this.hidden = false, this.ok = false});

  factory WikiPageHiddenOut.fromJson(Map<String, Object?> json) => WikiPageHiddenOut(
    hidden: readBool(json['hidden']) ?? false,
    ok: readBool(json['ok']) ?? false,
  );

  final bool hidden;
  final bool ok;

  Map<String, Object?> toJson() => {'hidden': hidden, 'ok': ok};
}

/// A page in ``list_pages``: the summary plus this viewer's permissions.
class WikiPageListItem {
  const WikiPageListItem({
    this.canClassify = false,
    this.canDelete = false,
    this.canEdit = false,
    this.icon,
    this.iconColor,
    this.id = '',
    this.isHidden = false,
    this.isMine = false,
    this.pageType,
    this.parentId,
    this.sessionDate,
    this.slug = '',
    this.sortOrder,
    this.title = '',
    this.updatedAt,
    this.visibility,
  });

  factory WikiPageListItem.fromJson(Map<String, Object?> json) => WikiPageListItem(
    canClassify: readBool(json['can_classify']) ?? false,
    canDelete: readBool(json['can_delete']) ?? false,
    canEdit: readBool(json['can_edit']) ?? false,
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    isHidden: readBool(json['is_hidden']) ?? false,
    isMine: readBool(json['is_mine']) ?? false,
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    slug: readString(json['slug']) ?? '',
    sortOrder: readInt(json['sort_order']),
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
    visibility: readString(json['visibility']),
  );

  final bool canClassify;
  final bool canDelete;
  final bool canEdit;
  final String? icon;
  final String? iconColor;
  final String id;
  final bool isHidden;
  final bool isMine;
  final String? pageType;
  final String? parentId;
  final String? sessionDate;
  final String slug;
  final int? sortOrder;
  final String title;
  final String? updatedAt;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'can_classify': canClassify,
    'can_delete': canDelete,
    'can_edit': canEdit,
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'is_hidden': isHidden,
    'is_mine': isMine,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'slug': slug,
    'sort_order': sortOrder,
    'title': title,
    'updated_at': updatedAt,
    'visibility': visibility,
  };
}

/// A search hit: the summary plus a body excerpt (may be empty).
class WikiPageSearchHit {
  const WikiPageSearchHit({
    this.icon,
    this.iconColor,
    this.id = '',
    this.pageType,
    this.parentId,
    this.sessionDate,
    this.slug = '',
    this.snippet = '',
    this.sortOrder,
    this.title = '',
    this.updatedAt,
    this.visibility,
  });

  factory WikiPageSearchHit.fromJson(Map<String, Object?> json) => WikiPageSearchHit(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    slug: readString(json['slug']) ?? '',
    snippet: readString(json['snippet']) ?? '',
    sortOrder: readInt(json['sort_order']),
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
    visibility: readString(json['visibility']),
  );

  final String? icon;
  final String? iconColor;
  final String id;
  final String? pageType;
  final String? parentId;
  final String? sessionDate;
  final String slug;
  final String snippet;
  final int? sortOrder;
  final String title;
  final String? updatedAt;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'slug': slug,
    'snippet': snippet,
    'sort_order': sortOrder,
    'title': title,
    'updated_at': updatedAt,
    'visibility': visibility,
  };
}

/// A page's metadata, as built by ``wiki._page_summary``.
///
/// ``create_page`` / ``update_page`` return exactly this; the list and search
/// endpoints extend it (see the subclasses below).
class WikiPageSummaryOut {
  const WikiPageSummaryOut({
    this.icon,
    this.iconColor,
    this.id = '',
    this.pageType,
    this.parentId,
    this.sessionDate,
    this.slug = '',
    this.sortOrder,
    this.title = '',
    this.updatedAt,
    this.visibility,
  });

  factory WikiPageSummaryOut.fromJson(Map<String, Object?> json) => WikiPageSummaryOut(
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    slug: readString(json['slug']) ?? '',
    sortOrder: readInt(json['sort_order']),
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
    visibility: readString(json['visibility']),
  );

  final String? icon;
  final String? iconColor;
  final String id;
  final String? pageType;
  final String? parentId;
  final String? sessionDate;
  final String slug;
  final int? sortOrder;
  final String title;
  final String? updatedAt;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'slug': slug,
    'sort_order': sortOrder,
    'title': title,
    'updated_at': updatedAt,
    'visibility': visibility,
  };
}

/// One autocomplete entry backing the `[[link]]` picker.
class WikiPageTitleOut {
  const WikiPageTitleOut({
    this.ambiguous = false,
    this.headings = const [],
    this.id = '',
    this.parentTitle,
    this.slug = '',
    this.title = '',
  });

  factory WikiPageTitleOut.fromJson(Map<String, Object?> json) => WikiPageTitleOut(
    ambiguous: readBool(json['ambiguous']) ?? false,
    headings: readList(json['headings'], (e) => readObject(e, WikiHeadingOut.fromJson)) ?? const [],
    id: readString(json['id']) ?? '',
    parentTitle: readString(json['parent_title']),
    slug: readString(json['slug']) ?? '',
    title: readString(json['title']) ?? '',
  );

  final bool ambiguous;
  final List<WikiHeadingOut> headings;
  final String id;
  final String? parentTitle;
  final String slug;
  final String title;

  Map<String, Object?> toJson() => {
    'ambiguous': ambiguous,
    'headings': headings.map((e) => e.toJson()).toList(),
    'id': id,
    'parent_title': parentTitle,
    'slug': slug,
    'title': title,
  };
}

class WikiPageUpdate {
  const WikiPageUpdate({
    this.autosave = false,
    this.baseBody,
    this.body,
    this.icon,
    this.iconColor,
    this.mapFileId,
    this.mapId,
    this.pageType,
    this.parentId,
    this.sessionDate,
    this.sharedUserIds,
    this.sharedWriteUserIds,
    this.title,
    this.visibility,
  });

  factory WikiPageUpdate.fromJson(Map<String, Object?> json) => WikiPageUpdate(
    autosave: readBool(json['autosave']) ?? false,
    baseBody: readString(json['base_body']),
    body: readString(json['body']),
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    mapFileId: readString(json['map_file_id']),
    mapId: readString(json['map_id']),
    pageType: readString(json['page_type']),
    parentId: readString(json['parent_id']),
    sessionDate: readString(json['session_date']),
    sharedUserIds: readList(json['shared_user_ids'], (e) => readString(e)),
    sharedWriteUserIds: readList(json['shared_write_user_ids'], (e) => readString(e)),
    title: readString(json['title']),
    visibility: readString(json['visibility']),
  );

  final bool autosave;
  final String? baseBody;
  final String? body;
  final String? icon;
  final String? iconColor;
  final String? mapFileId;
  final String? mapId;
  final String? pageType;
  final String? parentId;
  final String? sessionDate;
  final List<String>? sharedUserIds;
  final List<String>? sharedWriteUserIds;
  final String? title;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'autosave': autosave,
    'base_body': baseBody,
    'body': body,
    'icon': icon,
    'icon_color': iconColor,
    'map_file_id': mapFileId,
    'map_id': mapId,
    'page_type': pageType,
    'parent_id': parentId,
    'session_date': sessionDate,
    'shared_user_ids': sharedUserIds?.map((e) => e).toList(),
    'shared_write_user_ids': sharedWriteUserIds?.map((e) => e).toList(),
    'title': title,
    'visibility': visibility,
  };
}

class WikiReorder {
  const WikiReorder({this.orderedIds = const []});

  factory WikiReorder.fromJson(Map<String, Object?> json) =>
      WikiReorder(orderedIds: readList(json['ordered_ids'], (e) => readString(e)) ?? const []);

  final List<String> orderedIds;

  Map<String, Object?> toJson() => {'ordered_ids': orderedIds.map((e) => e).toList()};
}

/// ``get_revision`` - one version of a page with its text.
class WikiRevisionOut {
  const WikiRevisionOut({
    this.body = '',
    this.createdAt,
    this.editedById,
    this.editedByName,
    this.id = '',
    this.pageId = '',
    this.title = '',
    this.updatedAt,
  });

  factory WikiRevisionOut.fromJson(Map<String, Object?> json) => WikiRevisionOut(
    body: readString(json['body']) ?? '',
    createdAt: readString(json['created_at']),
    editedById: readString(json['edited_by_id']),
    editedByName: readString(json['edited_by_name']),
    id: readString(json['id']) ?? '',
    pageId: readString(json['page_id']) ?? '',
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
  );

  final String body;
  final String? createdAt;
  final String? editedById;
  final String? editedByName;
  final String id;
  final String pageId;
  final String title;
  final String? updatedAt;

  Map<String, Object?> toJson() => {
    'body': body,
    'created_at': createdAt,
    'edited_by_id': editedById,
    'edited_by_name': editedByName,
    'id': id,
    'page_id': pageId,
    'title': title,
    'updated_at': updatedAt,
  };
}

/// One version in a page's history, without its text.
class WikiRevisionSummaryOut {
  const WikiRevisionSummaryOut({
    this.createdAt,
    this.editedById,
    this.editedByName,
    this.id = '',
    this.isCurrent = false,
    this.title = '',
    this.updatedAt,
  });

  factory WikiRevisionSummaryOut.fromJson(Map<String, Object?> json) => WikiRevisionSummaryOut(
    createdAt: readString(json['created_at']),
    editedById: readString(json['edited_by_id']),
    editedByName: readString(json['edited_by_name']),
    id: readString(json['id']) ?? '',
    isCurrent: readBool(json['is_current']) ?? false,
    title: readString(json['title']) ?? '',
    updatedAt: readString(json['updated_at']),
  );

  final String? createdAt;
  final String? editedById;
  final String? editedByName;
  final String id;
  final bool isCurrent;
  final String title;
  final String? updatedAt;

  Map<String, Object?> toJson() => {
    'created_at': createdAt,
    'edited_by_id': editedById,
    'edited_by_name': editedByName,
    'id': id,
    'is_current': isCurrent,
    'title': title,
    'updated_at': updatedAt,
  };
}

class WikiSearchOut {
  const WikiSearchOut({this.query = '', this.results = const []});

  factory WikiSearchOut.fromJson(Map<String, Object?> json) => WikiSearchOut(
    query: readString(json['query']) ?? '',
    results:
        readList(json['results'], (e) => readObject(e, WikiPageSearchHit.fromJson)) ?? const [],
  );

  final String query;
  final List<WikiPageSearchHit> results;

  Map<String, Object?> toJson() => {
    'query': query,
    'results': results.map((e) => e.toJson()).toList(),
  };
}

class WikiTemplateBrowseOut {
  const WikiTemplateBrowseOut({
    this.campaignSystem = '',
    this.defaultIndexUrl,
    this.downloadedIds = const [],
    this.folders = const [],
    this.generated = '',
    this.indexUrl = '',
    this.isCustomUrl = false,
  });

  factory WikiTemplateBrowseOut.fromJson(Map<String, Object?> json) => WikiTemplateBrowseOut(
    campaignSystem: readString(json['campaign_system']) ?? '',
    defaultIndexUrl: readString(json['default_index_url']),
    downloadedIds: readList(json['downloaded_ids'], (e) => readString(e)) ?? const [],
    folders:
        readList(json['folders'], (e) => readObject(e, CatalogueFolderOut.fromJson)) ?? const [],
    generated: readString(json['generated']) ?? '',
    indexUrl: readString(json['index_url']) ?? '',
    isCustomUrl: readBool(json['is_custom_url']) ?? false,
  );

  final String campaignSystem;
  final String? defaultIndexUrl;
  final List<String> downloadedIds;
  final List<CatalogueFolderOut> folders;
  final String generated;
  final String indexUrl;
  final bool isCustomUrl;

  Map<String, Object?> toJson() => {
    'campaign_system': campaignSystem,
    'default_index_url': defaultIndexUrl,
    'downloaded_ids': downloadedIds.map((e) => e).toList(),
    'folders': folders.map((e) => e.toJson()).toList(),
    'generated': generated,
    'index_url': indexUrl,
    'is_custom_url': isCustomUrl,
  };
}

class WikiTemplateDefaults {
  const WikiTemplateDefaults({
    this.icon = '',
    this.iconColor = '',
    this.pageType = 'note',
    this.title = '',
    this.visibility = 'gm',
  });

  factory WikiTemplateDefaults.fromJson(Map<String, Object?> json) => WikiTemplateDefaults(
    icon: readString(json['icon']) ?? '',
    iconColor: readString(json['icon_color']) ?? '',
    pageType: readString(json['page_type']) ?? 'note',
    title: readString(json['title']) ?? '',
    visibility: readString(json['visibility']) ?? 'gm',
  );

  final String icon;
  final String iconColor;
  final String pageType;
  final String title;
  final String visibility;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'page_type': pageType,
    'title': title,
    'visibility': visibility,
  };
}

/// The page defaults a template seeds a new page with.
///
/// Read out of the body's frontmatter with ``.get(key, "")`` defaults, so every
/// field is a plain string even when the block is absent.
class WikiTemplateDefaultsOut {
  const WikiTemplateDefaultsOut({
    this.icon = '',
    this.iconColor = '',
    this.pageType = '',
    this.title = '',
    this.visibility = '',
  });

  factory WikiTemplateDefaultsOut.fromJson(Map<String, Object?> json) => WikiTemplateDefaultsOut(
    icon: readString(json['icon']) ?? '',
    iconColor: readString(json['icon_color']) ?? '',
    pageType: readString(json['page_type']) ?? '',
    title: readString(json['title']) ?? '',
    visibility: readString(json['visibility']) ?? '',
  );

  final String icon;
  final String iconColor;
  final String pageType;
  final String title;
  final String visibility;

  Map<String, Object?> toJson() => {
    'icon': icon,
    'icon_color': iconColor,
    'page_type': pageType,
    'title': title,
    'visibility': visibility,
  };
}

/// A template including its body, from ``wiki_templates._detail``.
class WikiTemplateDetailOut {
  const WikiTemplateDetailOut({
    this.body = '',
    this.category = '',
    this.createdAt,
    this.defaults = const WikiTemplateDefaultsOut(),
    this.description = '',
    this.id = '',
    this.name = '',
    this.sourceId,
    this.sourceUrl,
    this.sourceVersion,
    this.system = '',
  });

  factory WikiTemplateDetailOut.fromJson(Map<String, Object?> json) => WikiTemplateDetailOut(
    body: readString(json['body']) ?? '',
    category: readString(json['category']) ?? '',
    createdAt: readString(json['created_at']),
    defaults:
        readObject(json['defaults'], WikiTemplateDefaultsOut.fromJson) ??
        const WikiTemplateDefaultsOut(),
    description: readString(json['description']) ?? '',
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    sourceId: readString(json['source_id']),
    sourceUrl: readString(json['source_url']),
    sourceVersion: readString(json['source_version']),
    system: readString(json['system']) ?? '',
  );

  final String body;
  final String category;
  final String? createdAt;
  final WikiTemplateDefaultsOut defaults;
  final String description;
  final String id;
  final String name;
  final String? sourceId;
  final String? sourceUrl;
  final String? sourceVersion;
  final String system;

  Map<String, Object?> toJson() => {
    'body': body,
    'category': category,
    'created_at': createdAt,
    'defaults': defaults.toJson(),
    'description': description,
    'id': id,
    'name': name,
    'source_id': sourceId,
    'source_url': sourceUrl,
    'source_version': sourceVersion,
    'system': system,
  };
}

class WikiTemplateInput {
  const WikiTemplateInput({
    this.body = '',
    this.category = '',
    this.defaults,
    this.description = '',
    this.name = '',
  });

  factory WikiTemplateInput.fromJson(Map<String, Object?> json) => WikiTemplateInput(
    body: readString(json['body']) ?? '',
    category: readString(json['category']) ?? '',
    defaults: readObject(json['defaults'], WikiTemplateDefaults.fromJson),
    description: readString(json['description']) ?? '',
    name: readString(json['name']) ?? '',
  );

  final String body;
  final String category;
  final WikiTemplateDefaults? defaults;
  final String description;
  final String name;

  Map<String, Object?> toJson() => {
    'body': body,
    'category': category,
    'defaults': defaults?.toJson(),
    'description': description,
    'name': name,
  };
}

class WikiTemplateListOut {
  const WikiTemplateListOut({
    this.authoredSystem = '',
    this.campaignSystem = '',
    this.categories = const [],
    this.downloadsEnabled = false,
    this.templates = const [],
  });

  factory WikiTemplateListOut.fromJson(Map<String, Object?> json) => WikiTemplateListOut(
    authoredSystem: readString(json['authored_system']) ?? '',
    campaignSystem: readString(json['campaign_system']) ?? '',
    categories: readList(json['categories'], (e) => readString(e)) ?? const [],
    downloadsEnabled: readBool(json['downloads_enabled']) ?? false,
    templates:
        readList(json['templates'], (e) => readObject(e, WikiTemplateSummaryOut.fromJson)) ??
        const [],
  );

  final String authoredSystem;
  final String campaignSystem;
  final List<String> categories;
  final bool downloadsEnabled;
  final List<WikiTemplateSummaryOut> templates;

  Map<String, Object?> toJson() => {
    'authored_system': authoredSystem,
    'campaign_system': campaignSystem,
    'categories': categories.map((e) => e).toList(),
    'downloads_enabled': downloadsEnabled,
    'templates': templates.map((e) => e.toJson()).toList(),
  };
}

/// One template's metadata, from ``wiki_templates._summary``.
///
/// ``system``/``category``/``description`` are coalesced by the serializer
/// (``t.system or ""``), so they are required despite being nullable columns.
class WikiTemplateSummaryOut {
  const WikiTemplateSummaryOut({
    this.category = '',
    this.createdAt,
    this.description = '',
    this.id = '',
    this.name = '',
    this.sourceId,
    this.sourceUrl,
    this.sourceVersion,
    this.system = '',
  });

  factory WikiTemplateSummaryOut.fromJson(Map<String, Object?> json) => WikiTemplateSummaryOut(
    category: readString(json['category']) ?? '',
    createdAt: readString(json['created_at']),
    description: readString(json['description']) ?? '',
    id: readString(json['id']) ?? '',
    name: readString(json['name']) ?? '',
    sourceId: readString(json['source_id']),
    sourceUrl: readString(json['source_url']),
    sourceVersion: readString(json['source_version']),
    system: readString(json['system']) ?? '',
  );

  final String category;
  final String? createdAt;
  final String description;
  final String id;
  final String name;
  final String? sourceId;
  final String? sourceUrl;
  final String? sourceVersion;
  final String system;

  Map<String, Object?> toJson() => {
    'category': category,
    'created_at': createdAt,
    'description': description,
    'id': id,
    'name': name,
    'source_id': sourceId,
    'source_url': sourceUrl,
    'source_version': sourceVersion,
    'system': system,
  };
}

class WikiTemplateUpdate {
  const WikiTemplateUpdate({this.body, this.category, this.defaults, this.description, this.name});

  factory WikiTemplateUpdate.fromJson(Map<String, Object?> json) => WikiTemplateUpdate(
    body: readString(json['body']),
    category: readString(json['category']),
    defaults: readObject(json['defaults'], WikiTemplateDefaults.fromJson),
    description: readString(json['description']),
    name: readString(json['name']),
  );

  final String? body;
  final String? category;
  final WikiTemplateDefaults? defaults;
  final String? description;
  final String? name;

  Map<String, Object?> toJson() => {
    'body': body,
    'category': category,
    'defaults': defaults?.toJson(),
    'description': description,
    'name': name,
  };
}

/// One page in the wiki's trash.
class WikiTrashItemOut {
  const WikiTrashItemOut({
    this.canPurge = false,
    this.canRestore = false,
    this.createdByName,
    this.deletedAt,
    this.deletedByName,
    this.expiresAt,
    this.icon,
    this.iconColor,
    this.id = '',
    this.pageType,
    this.title = '',
    this.visibility,
  });

  factory WikiTrashItemOut.fromJson(Map<String, Object?> json) => WikiTrashItemOut(
    canPurge: readBool(json['can_purge']) ?? false,
    canRestore: readBool(json['can_restore']) ?? false,
    createdByName: readString(json['created_by_name']),
    deletedAt: readString(json['deleted_at']),
    deletedByName: readString(json['deleted_by_name']),
    expiresAt: readString(json['expires_at']),
    icon: readString(json['icon']),
    iconColor: readString(json['icon_color']),
    id: readString(json['id']) ?? '',
    pageType: readString(json['page_type']),
    title: readString(json['title']) ?? '',
    visibility: readString(json['visibility']),
  );

  final bool canPurge;
  final bool canRestore;
  final String? createdByName;
  final String? deletedAt;
  final String? deletedByName;
  final String? expiresAt;
  final String? icon;
  final String? iconColor;
  final String id;
  final String? pageType;
  final String title;
  final String? visibility;

  Map<String, Object?> toJson() => {
    'can_purge': canPurge,
    'can_restore': canRestore,
    'created_by_name': createdByName,
    'deleted_at': deletedAt,
    'deleted_by_name': deletedByName,
    'expires_at': expiresAt,
    'icon': icon,
    'icon_color': iconColor,
    'id': id,
    'page_type': pageType,
    'title': title,
    'visibility': visibility,
  };
}

// GENERATED FILE - do not edit by hand.
//
// Grimoire's OpenAPI schemas as Dart classes, produced by
// tool/generate_models.py from the schemas listed in tool/models.txt.
// Regenerate after the Grimoire API changes; `--check` fails while stale.

import '../json.dart';

class AuthConfigResponse {
  const AuthConfigResponse({
    this.customLoginMessage = '',
    this.customLoginMessageEnabled = false,
    this.guestAccessEnabled = false,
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

/// A labeled link as returned, with any non-http(s) URL blanked.
class LinkRef {
  const LinkRef({this.label = '', this.url = ''});

  factory LinkRef.fromJson(Map<String, Object?> json) =>
      LinkRef(label: readString(json['label']) ?? '', url: readString(json['url']) ?? '');

  final String label;
  final String url;

  Map<String, Object?> toJson() => {'label': label, 'url': url};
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

/// Body shared by setup/login/refresh, as built by `_helpers.issue_login`.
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

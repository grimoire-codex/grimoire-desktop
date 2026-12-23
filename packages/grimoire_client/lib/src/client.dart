import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException, TlsException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import 'credentials.dart';
import 'errors.dart';
import 'generated/models.g.dart';
import 'media.dart';
import 'shelf.dart';

/// Name of the HttpOnly cookie carrying the refresh token (`backend/sessions.py`).
const refreshCookieName = 'grimoire_refresh';

/// A typed client for one Grimoire server.
///
/// It attaches the credentials to every request and, on a 401, refreshes the
/// access token once and retries. Only one refresh runs at a time: the server
/// rotates the refresh token and treats a reused one as a replay, revoking the
/// whole session, so two parallel refreshes would sign the user out.
class GrimoireClient {
  GrimoireClient({
    required this.baseUrl,
    this._credentials = Credentials.none,
    http.Client? httpClient,
    this.userAgent,
    this.onCredentialsChanged,
    this.timeout = const Duration(seconds: 30),
    this.busyDelays = const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4)],
  }) : _http = httpClient ?? http.Client();

  /// The server's base URL, without `/api` (see `normalizeServerUrl`).
  final Uri baseUrl;

  /// Sent as `User-Agent`; Grimoire shows it in the user's list of sign-ins.
  final String? userAgent;

  /// Called whenever sign-in, refresh or sign-out changes the credentials, so
  /// the app can persist them. A failed refresh reports [Credentials.none].
  final void Function(Credentials credentials)? onCredentialsChanged;

  final Duration timeout;

  /// How long to wait before each new request for a page the server was too
  /// busy to render: one retry per entry, as the web reader backs off.
  final List<Duration> busyDelays;

  /// Told after every request whether the server could be reached: false when
  /// nothing answered, or a proxy answered that the server behind it is gone.
  void Function(bool reached)? onReached;

  final http.Client _http;
  Credentials _credentials;
  Future<bool>? _refreshing;

  Credentials get credentials => _credentials;

  void close() => _http.close();

  // ---------------------------------------------------------------- auth

  /// Whether the server is up. Needs no sign-in.
  Future<HealthResponse> health() async =>
      HealthResponse.fromJson(await _json('GET', '/api/health', auth: false));

  /// Whether the server has its first admin yet. Needs no sign-in.
  Future<AuthStatusResponse> authStatus() async =>
      AuthStatusResponse.fromJson(await _json('GET', '/api/auth/status', auth: false));

  /// Which sign-in methods the server offers. Needs no sign-in.
  Future<AuthConfigResponse> authConfig() async =>
      AuthConfigResponse.fromJson(await _json('GET', '/api/auth/config', auth: false));

  /// Signs in with a username and password, keeping the new token pair.
  Future<LoginResponse> login(String username, String password) =>
      _signIn('/api/auth/login', LoginRequest(username: username, password: password).toJson());

  /// The page that signs in through the server's identity provider, for a
  /// browser to open. It comes back to [returnTo] with a `code` for
  /// [appSignIn], or an `error`, and [state] either way. [challenge] is the
  /// PKCE (S256) challenge of the verifier the code is traded in with.
  Uri appSignInPage({required Uri returnTo, required String state, required String challenge}) =>
      resolve('/api/auth/openid/login', {
        'redirect_uri': '$returnTo',
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      });

  /// Trades the one-time [code] the browser came back with for a session,
  /// keeping the new token pair.
  Future<LoginResponse> appSignIn(String code, String verifier) => _signIn(
    '/api/auth/openid/app-token',
    AppTokenRequest(code: code, codeVerifier: verifier).toJson(),
  );

  /// Creates the first admin on a new server and signs in as them.
  Future<LoginResponse> setup(String username, String password) =>
      _signIn('/api/auth/setup', SetupRequest(username: username, password: password).toJson());

  /// Signs in with a campaign guest's invite code, keeping the new token pair.
  /// The answer names the campaign the code belongs to, or, for a league's
  /// guest, the league.
  Future<GuestLoginResponse> guestLogin(String code) async {
    final response = await _send(
      'POST',
      '/api/auth/guest-login',
      body: GuestLoginRequest(code: code).toJson(),
      auth: false,
    );
    final login = GuestLoginResponse.fromJson(_decodeObject(response));
    _setCredentials(Credentials(accessToken: login.token, refreshToken: _refreshCookie(response)));
    return login;
  }

  /// Uses an API key from now on, in place of any token pair.
  void useApiKey(String apiKey) => _setCredentials(Credentials(apiKey: apiKey.trim()));

  /// The signed-in user. Also the way to check that an API key works.
  Future<AuthMeResponse> me() async => AuthMeResponse.fromJson(await _json('GET', '/api/auth/me'));

  // ------------------------------------------------------ your account

  /// The devices signed in to this account, this one marked `current`.
  Future<List<SessionOut>> sessions() async =>
      _list(await _jsonAny('GET', '/api/auth/sessions'), SessionOut.fromJson);

  /// Signs device [sessionId] out.
  Future<void> revokeSession(String sessionId) =>
      _send('DELETE', '/api/auth/sessions/${_seg(sessionId)}');

  /// Signs out every device but this one; how many were.
  Future<int> revokeOtherSessions() async =>
      RevokeOtherSessionsResponse.fromJson(await _json('DELETE', '/api/auth/sessions/others'))
          .revoked;

  /// Saves the preferences [changes] sets; the rest stay as they are.
  Future<PreferencesResponse> updatePreferences(PreferencesUpdate changes) async =>
      PreferencesResponse.fromJson(
        await _json('PATCH', '/api/users/me/preferences', body: _withoutNulls(changes.toJson())),
      );

  /// Goes back to the sidebar stats the admin chose.
  Future<PreferencesResponse> useDefaultSidebarStats() async => PreferencesResponse.fromJson(
    await _json('PATCH', '/api/users/me/preferences', body: {'sidebar_stats': null}),
  );

  /// Changes the password; this device stays signed in.
  Future<void> changePassword(String current, String next) => _send(
    'PATCH',
    '/api/users/me/password',
    body: PasswordChange(currentPassword: current, newPassword: next).toJson(),
  );

  /// Deletes this account for good. Refused for an admin.
  Future<void> deleteAccount() => _send('DELETE', '/api/users/me');

  /// This user's OPDS feed for e-reader apps: whether it's on, and its URLs.
  Future<OpdsStatusResponse> opds() async =>
      OpdsStatusResponse.fromJson(await _json('GET', '/api/users/me/opds'));

  /// Turns the feed on, or gives it a new URL, the old one stopping at once.
  Future<OpdsStatusResponse> regenerateOpds() async =>
      OpdsStatusResponse.fromJson(await _json('POST', '/api/users/me/opds/generate'));

  /// Turns the feed off; its URL stops working.
  Future<OpdsStatusResponse> disableOpds() async =>
      OpdsStatusResponse.fromJson(await _json('DELETE', '/api/users/me/opds'));

  /// This user's API keys, or with [all] every user's (admins only).
  Future<List<ApiKeyOut>> apiKeys({bool all = false}) async => _list(
    await _jsonAny('GET', '/api/api-keys', query: {if (all) 'all': 'true'}),
    ApiKeyOut.fromJson,
  );

  /// What a key can be given: each area and the levels this user may grant.
  Future<List<ApiKeyPermissionOut>> apiKeyPermissions() async =>
      _list(await _jsonAny('GET', '/api/api-keys/permissions'), ApiKeyPermissionOut.fromJson);

  /// Makes a key; its secret comes back this once.
  Future<ApiKeyWithSecret> createApiKey(ApiKeyCreate key) async => ApiKeyWithSecret.fromJson(
    await _json('POST', '/api/api-keys', body: _withoutNulls(key.toJson())),
  );

  /// Renames a key, or changes its areas or when it expires. [neverExpires]
  /// sends an explicit null expiry; [ApiKeyUpdate.expiresAt] left null keeps it.
  Future<ApiKeyOut> updateApiKey(
    String keyId,
    ApiKeyUpdate changes, {
    bool neverExpires = false,
  }) async => ApiKeyOut.fromJson(
    await _json(
      'PATCH',
      '/api/api-keys/${_seg(keyId)}',
      body: {..._withoutNulls(changes.toJson()), if (neverExpires) 'expires_at': null},
    ),
  );

  /// Gives a key a new secret, which comes back this once; the old one stops.
  Future<ApiKeyWithSecret> regenerateApiKey(String keyId) async =>
      ApiKeyWithSecret.fromJson(await _json('POST', '/api/api-keys/${_seg(keyId)}/regenerate'));

  Future<void> revokeApiKey(String keyId) => _send('DELETE', '/api/api-keys/${_seg(keyId)}');

  // ------------------------------------------------------------ people

  /// Every permanent account (admins only); guests are listed by [guestAccounts].
  Future<List<UserOut>> users() async =>
      _list(await _jsonAny('GET', '/api/users'), UserOut.fromJson);

  Future<UserOut> createUser(UserCreate user) async =>
      UserOut.fromJson(await _json('POST', '/api/users', body: _withoutNulls(user.toJson())));

  /// Changes what [changes] sets on account [userId]; an empty email clears it.
  Future<UserUpdateResponse> updateUser(String userId, UserUpdate changes) async =>
      UserUpdateResponse.fromJson(
        await _json('PATCH', '/api/users/${_seg(userId)}', body: _withoutNulls(changes.toJson())),
      );

  Future<void> deleteUser(String userId) => _send('DELETE', '/api/users/${_seg(userId)}');

  /// The code-only accounts GMs invited, with their campaign or league.
  Future<List<GuestAccountOut>> guestAccounts() async =>
      _list(await _jsonAny('GET', '/api/users/guests'), GuestAccountOut.fromJson);

  /// Makes guest [userId] a permanent account, keeping what it belongs to.
  Future<UserOut> convertGuest(String userId, GuestConvert account) async => UserOut.fromJson(
    await _json(
      'POST',
      '/api/users/${_seg(userId)}/convert',
      body: _withoutNulls(account.toJson()),
    ),
  );

  /// Folds guests [sourceIds] into account [targetId], deleting them.
  Future<GuestMergeResponse> mergeGuests(String targetId, List<String> sourceIds) async =>
      GuestMergeResponse.fromJson(
        await _json(
          'POST',
          '/api/users/${_seg(targetId)}/merge',
          body: GuestMerge(sourceIds: sourceIds).toJson(),
        ),
      );

  /// The restricted systems and books GM [userId] may see anyway.
  Future<List<AccessGrantOut>> accessGrants(String userId) async => _list(
    await _jsonAny('GET', '/api/users/${_seg(userId)}/access-grants'),
    AccessGrantOut.fromJson,
  );

  /// Lets GM [userId] past one restriction; granting it again changes the level.
  Future<AccessGrantOut> grantAccess(String userId, AccessGrantCreate grant) async =>
      AccessGrantOut.fromJson(
        await _json('POST', '/api/users/${_seg(userId)}/access-grants', body: grant.toJson()),
      );

  Future<void> revokeAccessGrant(String userId, String grantId) =>
      _send('DELETE', '/api/users/${_seg(userId)}/access-grants/${_seg(grantId)}');

  /// Every restricted book, read 500 at a time: the list can't be filtered by
  /// restriction, and a library may hold thousands.
  Future<List<BookListItem>> restrictedBooks() async {
    final found = <BookListItem>[];
    for (var offset = 0; ; offset += 500) {
      final page = await books(limit: 500, offset: offset);
      found.addAll(page.books.where((b) => b.effectiveAccessLevel.isNotEmpty));
      if (page.books.isEmpty || offset + page.books.length >= page.total) return found;
    }
  }

  /// The campaigns account [userId] owns (admins only).
  Future<List<AdminCampaignOut>> userCampaigns(String userId) async => _list(
    await _jsonAny('GET', '/api/campaigns/admin/by-user/${_seg(userId)}'),
    AdminCampaignOut.fromJson,
  );

  // ------------------------------------------------------------ server settings

  /// Every server setting (admins only), with which ones the environment pins.
  Future<SettingsResponse> serverSettings() async =>
      SettingsResponse.fromJson(await _json('GET', '/api/settings'));

  /// Changes the settings [changes] names, by their JSON names; the server
  /// answers with all of them as they now stand. Sign-in settings need a
  /// signed-in session: an API key is refused them.
  Future<SettingsResponse> updateServerSettings(Map<String, Object?> changes) async =>
      SettingsResponse.fromJson(await _json('PATCH', '/api/settings', body: changes));

  /// The folders whose books only GMs or admins can see.
  Future<List<FolderAccessRuleOut>> folderRestrictions() async =>
      FolderAccessRulesResponse.fromJson(await _json('GET', '/api/settings/folder-access')).rules;

  /// Restricts every book beneath library folder [path] to [level] (`gm` or
  /// `admin`), replacing the level it had.
  Future<FolderAccessRuleOut> restrictFolder(String path, String level) async =>
      FolderAccessRuleOut.fromJson(
        await _json(
          'PUT',
          '/api/settings/folder-access',
          body: FolderAccessRuleIn(path: path, level: level).toJson(),
        ),
      );

  Future<void> liftFolderRestriction(String path) =>
      _send('DELETE', '/api/settings/folder-access', query: {'path': path});

  /// One library folder's listing (admins only); [path] is relative to the
  /// library, empty for its root. Folders come first.
  Future<BrowseResponse> browseFolder(String path) async =>
      BrowseResponse.fromJson(await _json('GET', '/api/files/browse', query: {'path': path}));

  /// The endpoints in single sign-on provider [issuerUrl]'s discovery document.
  Future<DiscoverResponse> discoverOidc(String issuerUrl) async => DiscoverResponse.fromJson(
    await _json(
      'POST',
      '/api/auth/openid/discover',
      body: DiscoverRequest(issuerUrl: issuerUrl).toJson(),
    ),
  );

  /// Links every account linked through a sign-in provider to the one set up
  /// now; how many links that came to.
  Future<int> keepOidcLinks() async =>
      LinksResponse.fromJson(await _json('POST', '/api/auth/openid/keep-links')).links;

  /// Clears the links made through any provider but the one set up now.
  Future<int> forgetOidcLinks() async =>
      LinksResponse.fromJson(await _json('POST', '/api/auth/openid/forget-links')).links;

  Future<SettingsResponse> uploadOidcButtonIcon(Upload icon) async =>
      SettingsResponse.fromJson(await _json('POST', '/api/settings/oidc-button-icon', body: icon));

  Future<SettingsResponse> removeOidcButtonIcon() async =>
      SettingsResponse.fromJson(await _json('DELETE', '/api/settings/oidc-button-icon'));

  /// The sign-in button's icon, from [iconUrl] as the settings give it.
  Future<Uint8List> oidcButtonIcon(String iconUrl) {
    final url = Uri.parse(iconUrl);
    return _bytes(url.path, query: url.queryParameters);
  }

  // ------------------------------------------------------------ library tools

  /// The library scan as it stands (admins only): running or not, its phase
  /// and counters, and what the last one found.
  Future<ScanStatusResponse> scanStatus() async =>
      ScanStatusResponse.fromJson(await _json('GET', '/api/scan-status'));

  /// Starts a rescan of the library, or of folder [scope] within it.
  /// [metadataMode] is `new`, `missing` or `replace`. Answers `scan_started`,
  /// or `already_running` when one is under way.
  Future<String> rescan({String? scope, String metadataMode = 'new'}) async =>
      '${(await _json(
        'POST',
        '/api/rescan',
        body: RescanRequest(scope: scope, metadataMode: metadataMode).toJson(),
      ))['status']}';

  /// Asks the running scan to stop: `stop_requested`, or `cleared_stale` for
  /// one whose process had died, or `not_running`.
  Future<String> cancelScan() async => '${(await _json('POST', '/api/cancel-scan'))['status']}';

  /// What a cleanup would remove, without removing anything.
  Future<CleanupPreviewResponse> cleanupPreview() async => CleanupPreviewResponse.fromJson(
    await _json('GET', '/api/maintenance/cleanup-missing/preview'),
  );

  /// Removes the records whose files are gone. Refused (409) while the
  /// library folder looks unmounted, or a scan runs.
  Future<CleanupResponse> cleanupMissing() async =>
      CleanupResponse.fromJson(await _json('POST', '/api/maintenance/cleanup-missing'));

  /// Every books folder with a naming pattern, and the fields a pattern may use.
  Future<FolderRulesResponse> namingRules() async =>
      FolderRulesResponse.fromJson(await _json('GET', '/api/naming/folders'));

  Future<FolderRuleOut> saveNamingRule(String path, String pattern) async => FolderRuleOut.fromJson(
    await _json(
      'PUT',
      '/api/naming/folders',
      body: FolderRuleIn(path: path, pattern: pattern).toJson(),
    ),
  );

  Future<void> removeNamingRule(String path) =>
      _send('DELETE', '/api/naming/folders', query: {'path': path});

  /// What [pattern] (the saved one when null) reads from, and would name, the
  /// books in folder [path]. Changes nothing.
  Future<PreviewResponse> namingPreview(String path, {String? pattern}) async =>
      PreviewResponse.fromJson(
        await _json(
          'POST',
          '/api/naming/preview',
          body: _withoutNulls(PreviewRequest(path: path, pattern: pattern).toJson()),
        ),
      );

  /// Sets books [ids]' titles from their filenames, by the saved pattern.
  Future<ApplyTitlesResponse> applyNamingTitles(String path, List<String> ids) async =>
      ApplyTitlesResponse.fromJson(
        await _json(
          'POST',
          '/api/naming/apply-titles',
          body: ApplyRequest(path: path, ids: ids).toJson(),
        ),
      );

  /// Renames books [ids]' files onto the saved pattern.
  Future<NamingRenameResponse> renameToPattern(String path, List<String> ids) async =>
      NamingRenameResponse.fromJson(
        await _json(
          'POST',
          '/api/naming/rename',
          body: ApplyRequest(path: path, ids: ids).toJson(),
        ),
      );

  /// The library's own filename markers for variant kinds, in order.
  Future<List<VariantRule>> variantRules() async =>
      VariantRulesResponse.fromJson(await _json('GET', '/api/naming/variant-rules')).rules;

  /// Replaces every variant rule with [rules], in order.
  Future<List<VariantRule>> saveVariantRules(List<VariantRule> rules) async =>
      VariantRulesResponse.fromJson(
        await _json(
          'PUT',
          '/api/naming/variant-rules',
          body: VariantRulesIn(rules: rules).toJson(),
        ),
      ).rules;

  // ------------------------------------------------------------ backups and logs

  /// Every backup, newest first, with where they are kept (admins only).
  Future<BackupListResponse> backups() async =>
      BackupListResponse.fromJson(await _json('GET', '/api/backups'));

  /// Backs up now. Database writes wait while it runs.
  Future<BackupItem> createBackup() async =>
      BackupItem.fromJson(await _json('POST', '/api/backups'));

  Future<BackupSettingsResponse> backupSettings() async =>
      BackupSettingsResponse.fromJson(await _json('GET', '/api/backups/settings'));

  /// Changes the backup settings [changes] names, by their JSON names.
  Future<BackupSettingsResponse> saveBackupSettings(Map<String, Object?> changes) async =>
      BackupSettingsResponse.fromJson(await _json('PUT', '/api/backups/settings', body: changes));

  /// Backup [backupId]'s archive, read as it arrives.
  Future<StreamedDownload> streamBackup(String backupId) =>
      _stream('/api/backups/${_seg(backupId)}/download');

  Future<void> deleteBackup(String backupId) => _send('DELETE', '/api/backups/${_seg(backupId)}');

  /// The server's recent log lines at [level] and above, oldest first: the
  /// newest [limit] after skipping [offset] from the end, or with [afterSeq]
  /// only those since. [user] keeps the lines of that username's requests.
  Future<LogsResponse> logs({
    String level = 'info',
    int limit = 1000,
    int offset = 0,
    int? afterSeq,
    String? user,
  }) async => LogsResponse.fromJson(
    await _json(
      'GET',
      '/api/logs',
      query: {
        'level': level,
        'limit': '$limit',
        if (afterSeq == null) 'offset': '$offset' else 'after_seq': '$afterSeq',
        if (user != null && user.isNotEmpty) 'user': user,
      },
    ),
  );

  // ------------------------------------------------------------ catalogue

  /// Every genre, top-level and tiered.
  Future<List<GenreOut>> genres() async =>
      GenresResponse.fromJson(await _json('GET', '/api/genres')).genres;

  Future<GenreOut> addGenre(String name, {String? parentId}) async => GenreOut.fromJson(
    await _json(
      'POST',
      '/api/genres',
      body: GenreCreate(name: name, parentId: parentId).toJson(),
    ),
  );

  /// One of the flat lookup lists, by its path: `system-families`,
  /// `parent-systems` or `licenses`.
  Future<List<LookupOut>> lookupValues(String list) async {
    final body = await _json('GET', '/api/${_seg(list)}');
    return switch (list) {
      'system-families' => SystemFamiliesResponse.fromJson(body).families,
      'parent-systems' => ParentSystemsResponse.fromJson(body).parentSystems,
      _ => LicensesResponse.fromJson(body).licenses,
    };
  }

  Future<void> addLookupValue(String list, String name) =>
      _send('POST', '/api/${_seg(list)}', body: {'name': name});

  Future<List<DiceMaterialOut>> diceMaterials() async =>
      DiceMaterialsResponse.fromJson(await _json('GET', '/api/dice-materials')).diceMaterials;

  Future<DiceMaterialOut> addDiceMaterial(String name, String group) async =>
      DiceMaterialOut.fromJson(
        await _json(
          'POST',
          '/api/dice-materials',
          body: DiceMaterialCreate(name: name, group: group).toJson(),
        ),
      );

  /// Removes value [id] from lookup list [list] (`genres` too). One still in
  /// use is refused (409, with its name and how many use it) unless [force].
  Future<LookupDeleteResponse> removeLookupValue(
    String list,
    String id, {
    bool force = false,
  }) async => LookupDeleteResponse.fromJson(
    await _json('DELETE', '/api/${_seg(list)}/${_seg(id)}', query: {if (force) 'force': 'true'}),
  );

  Future<SidecarSettings> sidecarSettings() async =>
      SidecarSettings.fromJson(await _json('GET', '/api/maintenance/sidecars/settings'));

  Future<SidecarSettings> saveSidecarSettings(SidecarSettings settings) async =>
      SidecarSettings.fromJson(
        await _json('PUT', '/api/maintenance/sidecars/settings', body: settings.toJson()),
      );

  /// Writes the saved sidecar formats beside every book in the library.
  Future<SidecarExportResponse> exportSidecars() async =>
      SidecarExportResponse.fromJson(await _json('POST', '/api/maintenance/sidecars/export'));

  /// Whether Grimoire Codex DB is on here (its API token is set), and where.
  Future<CodexStatus> codexStatus() async =>
      CodexStatus.fromJson(await _json('GET', '/api/codex/status'));

  Future<CodexSettingsResponse> codexSettings() async =>
      CodexSettingsResponse.fromJson(await _json('GET', '/api/codex/settings'));

  Future<CodexSettingsResponse> saveCodexSettings(CodexSettingsUpdate changes) async =>
      CodexSettingsResponse.fromJson(
        await _json('PUT', '/api/codex/settings', body: _withoutNulls(changes.toJson())),
      );

  Future<CodexTestResponse> testCodex() async =>
      CodexTestResponse.fromJson(await _json('POST', '/api/codex/test'));

  /// Marks every linked book and system owned in the token account's collection.
  Future<CodexCollectionSyncResponse> syncCodexCollection() async =>
      CodexCollectionSyncResponse.fromJson(await _json('POST', '/api/codex/collection/sync'));

  // ------------------------------------------------------------ add-ons

  /// Installed add-ons, those the sources offer, and the sources themselves.
  Future<AddonListResponse> addons() async =>
      AddonListResponse.fromJson(await _json('GET', '/api/addons'));

  /// Reads every source's index again; [RefreshIndexResponse.errors] lists
  /// the sources that couldn't be read.
  Future<RefreshIndexResponse> refreshAddons() async =>
      RefreshIndexResponse.fromJson(await _json('POST', '/api/addons/refresh'));

  Future<UpdateAllResponse> updateAllAddons() async =>
      UpdateAllResponse.fromJson(await _json('POST', '/api/addons/update-all'));

  Future<void> saveAddonSettings(AddonSettingsUpdate changes) =>
      _send('PATCH', '/api/addons/settings', body: _withoutNulls(changes.toJson()));

  /// Installs (or updates) add-on [id] for everyone, from [indexUrl] (the
  /// one it was listed from when null). [approveScript] consents to the code
  /// it runs; only Settings asks that.
  Future<void> installAddon(String id, {bool approveScript = false, String? indexUrl}) => _send(
    'POST',
    '/api/addons/${_seg(id)}/install',
    body: {
      'approve_script': approveScript,
      if (indexUrl != null && indexUrl.isNotEmpty) 'index_url': indexUrl,
    },
  );

  Future<void> setAddonEnabled(String id, bool enabled) => _send(
    'PATCH',
    '/api/addons/${_seg(id)}',
    body: _withoutNulls(AddonUpdate(enabled: enabled).toJson()),
  );

  Future<void> removeAddon(String id) => _send('DELETE', '/api/addons/${_seg(id)}');

  /// Saves the token sent to private add-on source [url], in [header].
  Future<SourceCredentialsResponse> setSourceCredential(
    String url,
    String token, {
    String? header,
  }) async => SourceCredentialsResponse.fromJson(
    await _json(
      'PUT',
      '/api/addons/sources/credential',
      body: _withoutNulls(SourceCredentialSet(url: url, token: token, header: header).toJson()),
    ),
  );

  Future<SourceCredentialsResponse> clearSourceCredential(String url) async =>
      SourceCredentialsResponse.fromJson(
        await _json('DELETE', '/api/addons/sources/credential', query: {'url': url}),
      );

  /// The character content packs installed on the server.
  Future<List<PackSummary>> contentPacks() async =>
      PackListResponse.fromJson(await _json('GET', '/api/content/packs')).packs;

  /// Reads the packs in the data folder again, after one was added or changed.
  Future<List<PackSummary>> reloadContentPacks() async =>
      PackListResponse.fromJson(await _json('POST', '/api/content/packs/reload')).packs;

  Future<void> uninstallContentPack(String packId) =>
      _send('DELETE', '/api/rulesets/packs/${_seg(packId)}');

  /// Revokes the session on the server (best effort) and forgets the credentials.
  Future<void> logout() async {
    final refresh = _credentials.refreshToken;
    try {
      if (!_credentials.usesApiKey && refresh != null) {
        await _send(
          'POST',
          '/api/auth/logout',
          auth: false,
          headers: {'Cookie': '$refreshCookieName=$refresh'},
        );
      }
    } on GrimoireException {
      // Signing out locally must work even when the server can't be reached.
    } finally {
      _setCredentials(Credentials.none);
    }
  }

  // ------------------------------------------------------------- library

  /// The top-level game systems, or one container's children with [parentId].
  /// With [includeChildren], every container's children are listed as well.
  Future<List<SystemSummary>> systems({
    String? parentId,
    String sort = 'name',
    String order = 'asc',
    String? gameType,
    bool includeChildren = false,
    int? descriptionChars,
  }) async {
    final body = await _jsonAny(
      'GET',
      '/api/systems',
      query: {
        'parent_id': parentId,
        'sort': sort,
        'order': order,
        'game_type': gameType,
        if (includeChildren) 'include_children': 'true',
        if (descriptionChars != null) 'description_chars': '$descriptionChars',
      },
    );
    return _list(body, SystemSummary.fromJson);
  }

  /// One system, without its books: those come a page at a time from
  /// [systemBooks].
  Future<SystemDetail> system(String systemId) async => SystemDetail.fromJson(
    await _json('GET', '/api/systems/${_seg(systemId)}', query: {'include_books': 'false'}),
  );

  /// A shelf's categories and folders holding books that match [query], with
  /// how many in each.
  Future<ShelfGroupsResponse> bookGroups(String systemId, ShelfQuery query) async =>
      ShelfGroupsResponse.fromJson(
        await _json('GET', '/api/systems/${_seg(systemId)}/book-groups', query: query.toParams()),
      );

  /// What a shelf's filters can offer: its genres, product-code prefixes and tags.
  Future<ShelfFacetsResponse> bookFacets(String systemId) async => ShelfFacetsResponse.fromJson(
    await _json('GET', '/api/systems/${_seg(systemId)}/book-facets'),
  );

  /// The tags on a system's book folders.
  Future<List<BookFolderOut>> bookFolders(String systemId) async => BookFoldersResponse.fromJson(
    await _json('GET', '/api/systems/${_seg(systemId)}/book-folders'),
  ).folders;

  /// Sets the tags on book folder [path] (inside its system's folder).
  Future<BookFolderOut> setBookFolderTags(String systemId, String path, List<String> tags) async =>
      BookFolderOut.fromJson(
        await _json(
          'PATCH',
          '/api/systems/${_seg(systemId)}/book-folders',
          body: {'path': path, 'tags': tags},
        ),
      );

  /// Saves [changes] to a book's metadata: only the fields given change.
  /// Only an admin may send `access_level`.
  Future<void> updateBook(String bookId, Map<String, Object?> changes) =>
      _send('PATCH', '/api/books/${_seg(bookId)}', body: changes);

  /// Saves [changes] to a system's metadata, as [updateBook] does a book's.
  Future<void> updateSystem(String systemId, Map<String, Object?> changes) =>
      _send('PATCH', '/api/systems/${_seg(systemId)}', body: changes);

  /// Deletes a system that holds no books and no other systems.
  Future<void> deleteSystem(String systemId) => _send('DELETE', '/api/systems/${_seg(systemId)}');

  /// Gives a book a cover of its own, in place of the one drawn from its first page.
  Future<void> uploadBookCover(String bookId, Upload image) =>
      _send('POST', '/api/books/${_seg(bookId)}/cover', body: image);

  /// Goes back to the cover drawn from the book's first page.
  Future<void> removeBookCover(String bookId) =>
      _send('DELETE', '/api/books/${_seg(bookId)}/cover');

  /// Gives a system a cover of its own.
  Future<void> uploadSystemCover(String systemId, Upload image) =>
      _send('POST', '/api/systems/${_seg(systemId)}/cover', body: image);

  /// Takes a system's own cover away; it shows its chosen book's again.
  Future<void> removeSystemCover(String systemId) =>
      _send('DELETE', '/api/systems/${_seg(systemId)}/cover');

  // Fetching metadata from a source: a scraper add-on, or Grimoire Codex DB.
  // [kind] is `books` or `systems`.

  /// The sources that can fill in a book's or a system's details.
  Future<List<MetadataSource>> metadataSources(String kind, String id) async =>
      MetadataSourcesResponse.fromJson(
        await _json('GET', '/api/${_seg(kind)}/${_seg(id)}/metadata-sources'),
      ).sources;

  /// What [sourceId] finds for [query].
  Future<List<MetadataCandidate>> metadataSearch(
    String kind,
    String id,
    String sourceId,
    String query,
  ) async => MetadataSearchResponse.fromJson(
    await _json(
      'POST',
      '/api/${_seg(kind)}/${_seg(id)}/metadata-search',
      body: {'source_id': sourceId, 'query': query},
    ),
  ).results;

  /// One match's details beside what is held now, field by field: a match
  /// found by [identity] (from the [query] that found it), or a pasted link or id.
  Future<MetadataFetchResponse> metadataFetch(
    String kind,
    String id,
    String sourceId, {
    String? identity,
    String? paste,
    String query = '',
  }) async => MetadataFetchResponse.fromJson(
    await _json(
      'POST',
      '/api/${_seg(kind)}/${_seg(id)}/metadata-fetch',
      body: {'source_id': sourceId, 'query': query, 'identity': ?identity, 'paste': ?paste},
    ),
  );

  /// A book or system beside its Grimoire Codex DB record, field by field.
  Future<CodexCompareResponse> codexCompare(String kind, String id) async =>
      CodexCompareResponse.fromJson(
        await _json('GET', '/api/codex/${_seg(kind)}/${_seg(id)}/compare'),
      );

  /// Sends a book or system to Grimoire Codex DB: a new record, or corrections.
  Future<CodexSubmitResponse> codexSubmit(
    String kind,
    String id,
    Map<String, Object?> body,
  ) async => CodexSubmitResponse.fromJson(
    await _json('POST', '/api/codex/${_seg(kind)}/${_seg(id)}/submit', body: body),
  );

  /// Forgets which Grimoire Codex DB record a book or system is.
  Future<void> codexUnlink(String kind, String id) =>
      _send('DELETE', '/api/codex/${_seg(kind)}/${_seg(id)}/link');

  // Many at once (GMs and admins). [kind] is `books` or `systems`.

  /// Adds [tags] to every item of [ids], keeping the tags each has.
  Future<BulkTagResult> bulkAddTags(String kind, List<String> ids, List<String> tags) async =>
      BulkTagResult.fromJson(
        await _json('POST', '/api/${_seg(kind)}/bulk/tags', body: {'ids': ids, 'tags': tags}),
      );

  /// Saves each item's changes: `{id, ...fields}`, only the fields it changes.
  /// The answer names the ones saved, and why any were not.
  Future<BulkResult> bulkUpdate(String kind, List<Map<String, Object?>> items) async =>
      BulkResult.fromJson(await _json('POST', '/api/${_seg(kind)}/bulk', body: {'items': items}));

  // Versions (admins): what each is, which leads, and leaving or deleting one.

  /// Says what version [id] is: its [kind] and an optional [label].
  Future<void> describeVersion(String type, String id, String kind, String label) => _send(
    'POST',
    '/api/duplicates/describe',
    body: {'resource_type': type, 'id': id, 'kind': kind, 'label': label},
  );

  /// Makes version [newMainId] the family's main entry in place of [oldMainId],
  /// which becomes a version of it described by [kind] and [label].
  Future<void> promoteVersion(
    String type, {
    required String newMainId,
    required String oldMainId,
    String kind = 'version',
    String label = '',
  }) => _send(
    'POST',
    '/api/duplicates/promote',
    body: {
      'resource_type': type,
      'new_parent_id': newMainId,
      'old_parent_id': oldMainId,
      'kind': kind,
      'label': label,
    },
  );

  /// Takes versions [ids] out of their family: each stands on its own again.
  Future<void> unlinkVersions(String type, List<String> ids) =>
      _send('POST', '/api/duplicates/unlink', body: {'resource_type': type, 'ids': ids});

  /// Deletes version [id]: its entry, and its file too with [deleteFile].
  Future<void> deleteVersion(String type, String id, {required bool deleteFile}) => _send(
    'DELETE',
    '/api/duplicates/items/${_seg(type)}/${_seg(id)}',
    body: {'delete_file': deleteFile},
  );

  // Duplicate detection (admins): a scan, its groups, and settling them.

  /// How the duplicate scan stands, or how the last one ended.
  Future<ScanStatus> duplicateScanStatus() async =>
      ScanStatus.fromJson(await _json('GET', '/api/duplicates/scan-status'));

  /// Starts a scan of [types] (all of them when empty) at [accuracy].
  Future<ScanTriggerResult> startDuplicateScan(List<String> types, String accuracy) async =>
      ScanTriggerResult.fromJson(
        await _json(
          'POST',
          '/api/duplicates/scan',
          body: {'resource_types': types, 'accuracy': accuracy},
        ),
      );

  /// Stops the running scan. Its status says whether one was running
  /// (`not_running`) or a stuck one was cleared (`cleared_stale`).
  Future<ScanTriggerResult> cancelDuplicateScan() async =>
      ScanTriggerResult.fromJson(await _json('POST', '/api/duplicates/cancel-scan'));

  /// The groups the last scan found, most likely first.
  Future<GroupListResponse> duplicateGroups({int limit = 200}) async => GroupListResponse.fromJson(
    await _json('GET', '/api/duplicates/groups', query: {'limit': '$limit'}),
  );

  /// Two to four copies of [type] side by side, with how their fields differ.
  Future<CompareResult> compareDuplicates(String type, List<String> ids) async =>
      CompareResult.fromJson(
        await _json('GET', '/api/duplicates/compare', query: {'resource_type': type, 'ids': ids}),
      );

  /// Merges [mergeIds] into [keepId] (the server's pick when null), moving
  /// everything that points at them; with [dryRun], only says what it would do.
  Future<MergeResult> mergeDuplicates(
    String type, {
    String? keepId,
    required List<String> mergeIds,
    bool deleteFiles = false,
    bool dryRun = false,
  }) async => MergeResult.fromJson(
    await _json(
      'POST',
      '/api/duplicates/merge',
      body: {
        'resource_type': type,
        'keep_id': ?keepId,
        'merge_ids': mergeIds,
        'delete_files': deleteFiles,
        'dry_run': dryRun,
      },
    ),
  );

  /// Several merges ([groupMerge]'s) behind one confirmation.
  Future<MergeBatchResult> mergeDuplicatesBatch(
    List<Map<String, Object?>> merges, {
    bool deleteFiles = false,
    bool dryRun = false,
  }) async => MergeBatchResult.fromJson(
    await _json(
      'POST',
      '/api/duplicates/merge-batch',
      body: {'merges': merges, 'delete_files': deleteFiles, 'dry_run': dryRun},
    ),
  );

  /// Files [children] (`{id, kind, label}`) under [parentId] as its versions.
  /// [parentKind] and [parentLabel] say what the parent is; null leaves them.
  Future<LinkResult> linkVersions(
    String type,
    String parentId,
    List<Map<String, String>> children, {
    String? parentKind,
    String? parentLabel,
  }) async => LinkResult.fromJson(
    await _json(
      'POST',
      '/api/duplicates/link',
      body: {
        'resource_type': type,
        'parent_id': parentId,
        'children': children,
        'parent_kind': ?parentKind,
        'parent_label': ?parentLabel,
      },
    ),
  );

  /// Copies [fields] from copy [sourceId] onto [targetId].
  Future<MergeMetadataResult> copyDuplicateMetadata(
    String type, {
    required String sourceId,
    required String targetId,
    required List<String> fields,
  }) async => MergeMetadataResult.fromJson(
    await _json(
      'POST',
      '/api/duplicates/merge-metadata',
      body: {
        'resource_type': type,
        'source_id': sourceId,
        'target_id': targetId,
        'fields': fields,
        'overwrite': true,
      },
    ),
  );

  /// Marks copies [ids] as not duplicates: later scans leave them apart.
  Future<DismissalOut> dismissDuplicates(String type, List<String> ids, {String note = ''}) async =>
      DismissalOut.fromJson(
        await _json(
          'POST',
          '/api/duplicates/dismiss',
          body: {'resource_type': type, 'member_ids': ids, 'note': note},
        ),
      );

  /// Every set marked as not duplicates.
  Future<List<DismissalOut>> duplicateDismissals() async =>
      DismissalListResponse.fromJson(await _json('GET', '/api/duplicates/dismissals')).dismissals;

  /// Undoes dismissal [id]; the next scan may group them again.
  Future<void> undismissDuplicates(String id) =>
      _send('DELETE', '/api/duplicates/dismissals/${_seg(id)}');

  // A book on other systems' shelves (GMs and admins).

  /// The systems a book is shown on besides its own.
  Future<List<BookSystemLinkRef>> bookSystems(String bookId) async => _list(
    await _jsonAny('GET', '/api/books/${_seg(bookId)}/systems'),
    BookSystemLinkRef.fromJson,
  );

  /// Shows a book on [systemId]'s shelf too, in [category] there.
  Future<List<BookSystemLinkRef>> addBookSystem(
    String bookId,
    String systemId, {
    String? category,
  }) async => _list(
    _decode(
      await _send(
        'POST',
        '/api/books/${_seg(bookId)}/systems',
        body: {'system_id': systemId, 'category': ?category},
      ),
    ),
    BookSystemLinkRef.fromJson,
  );

  /// Moves a linked book to [category] on [systemId]'s shelf.
  Future<List<BookSystemLinkRef>> setBookSystemCategory(
    String bookId,
    String systemId,
    String? category,
  ) async => _list(
    _decode(
      await _send(
        'PATCH',
        '/api/books/${_seg(bookId)}/systems/${_seg(systemId)}',
        body: {'category': category},
      ),
    ),
    BookSystemLinkRef.fromJson,
  );

  /// Takes a book off [systemId]'s shelf; it stays on its own.
  Future<List<BookSystemLinkRef>> removeBookSystem(String bookId, String systemId) async => _list(
    _decode(await _send('DELETE', '/api/books/${_seg(bookId)}/systems/${_seg(systemId)}')),
    BookSystemLinkRef.fromJson,
  );

  /// A book's file as stored, read as it arrives rather than held in memory.
  Future<StreamedDownload> streamBookFile(String bookId) =>
      _stream('/api/books/${_seg(bookId)}/file');

  /// Reads a scanned book again with OCR, at [ocrDpi] (72-600) or the server's
  /// default. GMs and admins.
  Future<void> reocrBook(String bookId, {int? ocrDpi}) =>
      _send('POST', '/api/books/${_seg(bookId)}/reindex', query: {'ocr_dpi': ocrDpi?.toString()});

  /// Reads a book's file again and rebuilds its search index. GMs and admins.
  Future<void> rescanBook(String bookId) => _send('POST', '/api/books/${_seg(bookId)}/rescan');

  /// An archive of books, as the server packs it: a whole system
  /// (`system`), one category (`system_category`) or one folder (`book_folder`).
  Future<StreamedDownload> streamBookArchive(
    String type,
    String systemId, {
    String? category,
    String? folder,
    String format = 'zip',
  }) => _stream(
    '/api/downloads/archive',
    query: {'type': type, 'id': systemId, 'category': category, 'folder': folder, 'fmt': format},
  );

  /// One page of a system's books, optionally filtered.
  /// With [shelf], filtered and sorted as a shelf is; with [category] and
  /// [folder], only the books sitting directly in that folder.
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    int limit = 100,
    int offset = 0,
    String? query,
    String? category,
    String? folder,
    String? sort,
    String? order,
    ShelfQuery? shelf,
  }) async => SystemBooksPage.fromJson(
    await _json(
      'GET',
      '/api/systems/${_seg(systemId)}/books',
      query: {
        ...?shelf?.toParams(),
        'limit': '$limit',
        'offset': '$offset',
        'q': ?query,
        'category': category,
        'folder': folder,
        'sort': ?sort,
        'order': ?order,
      },
    ),
  );

  /// Books across the library, newest or by any sort the server supports.
  Future<BookListResponse> books({
    String? systemId,
    int limit = 50,
    int offset = 0,
    String? sort,
    String? order,
  }) async => BookListResponse.fromJson(
    await _json(
      'GET',
      '/api/books',
      query: {
        'system_id': systemId,
        'limit': '$limit',
        'offset': '$offset',
        'sort': sort,
        'order': order,
      },
    ),
  );

  Future<BookDetail> book(String bookId) async =>
      BookDetail.fromJson(await _json('GET', '/api/books/${_seg(bookId)}'));

  Future<TocResponse> toc(String bookId) async =>
      TocResponse.fromJson(await _json('GET', '/api/books/${_seg(bookId)}/toc'));

  /// Full-text search across the library, or within one system or book.
  Future<SearchResponse> search(
    String query, {
    int limit = 50,
    String? systemId,
    String? bookId,
  }) async => SearchResponse.fromJson(
    await _json(
      'GET',
      '/api/search',
      query: {'q': query, 'limit': '$limit', 'system_id': systemId, 'book_id': bookId},
    ),
  );

  // -------------------------------------------------------------- images

  /// A page rendered by the server (WebP), numbered from 1.
  ///
  /// Grimoire answers 503 once too many pages are rendering at once. That says
  /// nothing about this page, so it is asked for again after [busyDelays].
  Future<Uint8List> pageImage(String bookId, int page, {int width = 1200}) async {
    final path = '/api/books/${_seg(bookId)}/page/$page';
    for (var attempt = 0; ; attempt++) {
      try {
        return await _bytes(path, query: {'width': '$width'});
      } on GrimoireException catch (e) {
        if (e.statusCode != 503 || attempt >= busyDelays.length) rethrow;
        await Future<void>.delayed(busyRetryDelay(e.retryAfter, busyDelays[attempt]));
      }
    }
  }

  // ----------------------------------------------------------- bookmarks

  /// The user's bookmarks in a book, in page order.
  Future<List<BookmarkOut>> bookmarks(String bookId) async => _list(
    await _jsonAny('GET', '/api/bookmarks', query: {'book_id': bookId}),
    BookmarkOut.fromJson,
  );

  /// Bookmarks page [page] (from 1) of a book.
  Future<BookmarkOut> addBookmark(String bookId, int page, {String? label}) async =>
      BookmarkOut.fromJson(
        await _json(
          'POST',
          '/api/bookmarks',
          body: {'book_id': bookId, 'page_number': page, 'label': ?label},
        ),
      );

  /// Renames a bookmark; an empty [label] goes back to naming its page.
  Future<void> renameBookmark(String bookmarkId, String label) =>
      _send('PATCH', '/api/bookmarks/${_seg(bookmarkId)}', body: {'label': label});

  Future<void> deleteBookmark(String bookmarkId) =>
      _send('DELETE', '/api/bookmarks/${_seg(bookmarkId)}');

  /// A book's cover thumbnail. [version] busts caches after a cover change.
  Future<Uint8List> bookThumbnail(String bookId, {String? version}) =>
      _bytes('/api/books/${_seg(bookId)}/thumbnail', query: {'v': version});

  /// A system's own cover art; 404 when it has none (fall back to `coverBookId`).
  Future<Uint8List> systemCover(String systemId, {String? version}) =>
      _bytes('/api/systems/${_seg(systemId)}/cover', query: {'v': version});

  Future<Uint8List> mapThumbnail(String mapId) => _bytes('/api/maps/${_seg(mapId)}/thumbnail');

  Future<Uint8List> tokenThumbnail(String tokenId) =>
      _bytes('/api/tokens/${_seg(tokenId)}/thumbnail');

  Future<Uint8List> audioArtwork(String audioId) => _bytes('/api/audio/${_seg(audioId)}/artwork');

  /// A map drawn as an image: a PDF map's first page rendered, an image map as it is.
  Future<Uint8List> mapImage(String mapId, {int width = 2400}) =>
      _bytes('/api/maps/${_seg(mapId)}/page/1', query: {'width': '$width'});

  /// A library file as it is stored: `map`, `token` or `audio` [type].
  Future<Download> mediaFile(String type, String id) async =>
      Download._of(await _send('GET', '/api/${_collection(type)}/${_seg(id)}/file', accept: '*/*'));

  // ---------------------------------------------------------------- maps

  /// A page of the library's maps matching [filter]: one folder's when
  /// [folder] is given (`''` for the collection's root), else all of them.
  Future<MapListResponse> maps(
    MediaFilter filter, {
    String? folder,
    int limit = 100,
    int offset = 0,
  }) async => MapListResponse.fromJson(
    await _json(
      'GET',
      '/api/maps',
      query: {...filter.toQuery(), 'folder': folder, 'limit': '$limit', 'offset': '$offset'},
    ),
  );

  /// Every folder holding maps that match [filter], with how many each holds
  /// directly.
  Future<FolderGroupsResponse> mapGroups(MediaFilter filter) async => FolderGroupsResponse.fromJson(
    await _json('GET', '/api/maps/groups', query: filter.toQuery(sorted: false)),
  );

  /// The map folders that carry tags, with their tags.
  Future<MapFoldersResponse> mapFolders() async =>
      MapFoldersResponse.fromJson(await _json('GET', '/api/map-folders'));

  /// Replaces the tags of map folder [path]; everything beneath it inherits them.
  Future<void> setMapFolderTags(String path, List<String> tags) => _send(
    'PATCH',
    '/api/map-folders',
    body: FolderTagsUpdate(path: path, tags: tags).toJson(),
  );

  Future<MapDetailResponse> map(String mapId) async =>
      MapDetailResponse.fromJson(await _json('GET', '/api/maps/${_seg(mapId)}'));

  /// Saves the fields [changes] sets. A grid field sent as 0 goes back to the
  /// detected grid. Answers the server's warning when the saved grid makes
  /// cells that aren't square, null when there is none.
  Future<Map<String, Object?>?> updateMap(String mapId, MapUpdate changes) async {
    final out = await _json(
      'PATCH',
      '/api/maps/${_seg(mapId)}',
      body: _withoutNulls(changes.toJson()),
    );
    final warning = out['grid_warning'];
    return warning is Map ? warning.cast<String, Object?>() : null;
  }

  /// Page [page] of map [mapId], drawn [width] pixels wide (at most 3000): a
  /// PDF map's page rendered, an image map scaled down.
  Future<Uint8List> mapPage(String mapId, int page, {int width = 2000}) =>
      _bytes('/api/maps/${_seg(mapId)}/page/$page', query: {'width': '$width'});

  /// The picture inside a Universal VTT (.uvtt, .dd2vtt) map.
  Future<Uint8List> mapVttImage(String mapId) => _bytes('/api/maps/${_seg(mapId)}/vtt/image');

  /// What a Universal VTT map holds: its grid, walls, doors and lights.
  Future<VttDataResponse> mapVttData(String mapId) async =>
      VttDataResponse.fromJson(await _json('GET', '/api/maps/${_seg(mapId)}/vtt/data'));

  /// Tags used by the library's [type] items (`map`, `token`, `audio`),
  /// folder tags included.
  Future<List<TagListItem>> tagsInUse(String type) async =>
      TagsResponse.fromJson(await _json('GET', '/api/tags', query: {'in_use_by': type})).tags;

  /// A library file as stored, read as it arrives rather than held in memory:
  /// `map`, `token` or `audio` [type].
  Future<StreamedDownload> streamMediaFile(String type, String id) =>
      _stream('/api/${_collection(type)}/${_seg(id)}/file');

  /// Map [mapId] with its grid, as a Universal VTT (.uvtt) file.
  Future<StreamedDownload> streamMapUvtt(String mapId) =>
      _stream('/api/maps/${_seg(mapId)}/export.uvtt');

  /// Every file in folder [folder] of a collection (`map_folder`,
  /// `token_folder`, `audio_folder` [type]) as one archive: [format] `zip`,
  /// `tar`, `tar.gz` or `tar.bz2`.
  Future<StreamedDownload> streamFolderArchive(
    String type,
    String folder, {
    String format = 'zip',
  }) => _stream('/api/downloads/archive', query: {'type': type, 'folder': folder, 'fmt': format});

  // -------------------------------------------------------------- tokens

  /// A page of the library's tokens matching [filter], as [maps] does for
  /// maps. Explicit tokens are left out for a user who doesn't see them.
  Future<TokenListResponse> tokens(
    MediaFilter filter, {
    String? folder,
    int limit = 100,
    int offset = 0,
  }) async => TokenListResponse.fromJson(
    await _json(
      'GET',
      '/api/tokens',
      query: {...filter.toQuery(), 'folder': folder, 'limit': '$limit', 'offset': '$offset'},
    ),
  );

  Future<FolderGroupsResponse> tokenGroups(MediaFilter filter) async =>
      FolderGroupsResponse.fromJson(
        await _json('GET', '/api/tokens/groups', query: filter.toQuery(sorted: false)),
      );

  /// The token folders that carry tags, and those holding token-editor frames.
  Future<TokenFoldersResponse> tokenFolders() async =>
      TokenFoldersResponse.fromJson(await _json('GET', '/api/token-folders'));

  Future<void> setTokenFolderTags(String path, List<String> tags) => _send(
    'PATCH',
    '/api/token-folders',
    body: FolderTagsUpdate(path: path, tags: tags).toJson(),
  );

  Future<TokenDetailResponse> token(String tokenId) async =>
      TokenDetailResponse.fromJson(await _json('GET', '/api/tokens/${_seg(tokenId)}'));

  /// Saves the fields [changes] sets: tags, or whether it is explicit.
  Future<void> updateToken(String tokenId, TokenUpdate changes) =>
      _send('PATCH', '/api/tokens/${_seg(tokenId)}', body: _withoutNulls(changes.toJson()));

  /// A token's picture as stored, at full size.
  Future<Uint8List> tokenImage(String tokenId) => _bytes('/api/tokens/${_seg(tokenId)}/file');

  // --------------------------------------------------------------- audio

  /// A page of the library's audio matching [filter], as [maps] does for maps.
  Future<AudioListResponse> audio(
    MediaFilter filter, {
    String? folder,
    int limit = 100,
    int offset = 0,
  }) async => AudioListResponse.fromJson(
    await _json(
      'GET',
      '/api/audio',
      query: {...filter.toQuery(), 'folder': folder, 'limit': '$limit', 'offset': '$offset'},
    ),
  );

  Future<FolderGroupsResponse> audioGroups(MediaFilter filter) async =>
      FolderGroupsResponse.fromJson(
        await _json('GET', '/api/audio/groups', query: filter.toQuery(sorted: false)),
      );

  Future<AudioFoldersResponse> audioFolders() async =>
      AudioFoldersResponse.fromJson(await _json('GET', '/api/audio-folders'));

  Future<void> setAudioFolderTags(String path, List<String> tags) => _send(
    'PATCH',
    '/api/audio-folders',
    body: FolderTagsUpdate(path: path, tags: tags).toJson(),
  );

  /// One track: its tags (title, artist, album), folder and versions.
  Future<AudioDetailResponse> track(String audioId) async =>
      AudioDetailResponse.fromJson(await _json('GET', '/api/audio/${_seg(audioId)}'));

  Future<void> updateTrack(String audioId, AudioUpdate changes) =>
      _send('PATCH', '/api/audio/${_seg(audioId)}', body: _withoutNulls(changes.toJson()));

  /// The chapters of an audiobook or long track; empty when it has none.
  Future<List<AudioChapterOut>> trackChapters(String audioId) async =>
      AudioChaptersResponse.fromJson(await _json('GET', '/api/audio/${_seg(audioId)}/chapters'))
          .chapters;

  /// Gives a track a cover picture of its own.
  Future<void> uploadTrackCover(String audioId, Upload image) =>
      _send('POST', '/api/audio/${_seg(audioId)}/cover', body: image);

  /// Takes a track's own cover away; its folder's or embedded art shows again.
  Future<void> removeTrackCover(String audioId) =>
      _send('DELETE', '/api/audio/${_seg(audioId)}/cover');

  /// A track's sound, as it arrives: bytes [start] up to (not including)
  /// [end], or from [start] to its end, or all of it.
  Future<AudioBytes> streamTrack(String audioId, {int? start, int? end}) async {
    final range = start == null ? null : 'bytes=$start-${end == null ? '' : end - 1}';
    final response = await _openStream(
      '/api/audio/${_seg(audioId)}/file',
      headers: {'Range': ?range},
    );
    final total = RegExp(r'/(\d+)$').firstMatch(response.headers['content-range'] ?? '');
    return AudioBytes(
      response.stream,
      length: response.contentLength,
      total: total == null ? response.contentLength : int.parse(total.group(1)!),
      offset: response.statusCode == 206 ? start : null,
      contentType: response.headers['content-type'] ?? 'audio/mpeg',
    );
  }

  /// The user's saved playlists and soundboards, of [kind] when named.
  Future<List<AudioSetSummary>> audioSets({String? kind}) async =>
      AudioSetsResponse.fromJson(await _json('GET', '/api/audio-sets', query: {'kind': kind})).sets;

  /// One saved set, its tracks named; [AudioSetOut.missing] counts those
  /// gone from the library.
  Future<AudioSetOut> audioSet(String setId) async =>
      AudioSetOut.fromJson(await _json('GET', '/api/audio-sets/${_seg(setId)}'));

  /// Saves a set; one of the same kind and name is replaced.
  Future<AudioSetOut> saveAudioSet(AudioSetCreate set) async => AudioSetOut.fromJson(
    await _json('POST', '/api/audio-sets', body: _withoutNulls(set.toJson())),
  );

  Future<AudioSetOut> updateAudioSet(String setId, AudioSetUpdate changes) async =>
      AudioSetOut.fromJson(
        await _json(
          'PATCH',
          '/api/audio-sets/${_seg(setId)}',
          body: _withoutNulls(changes.toJson()),
        ),
      );

  Future<void> deleteAudioSet(String setId) => _send('DELETE', '/api/audio-sets/${_seg(setId)}');

  static String _collection(String type) => switch (type) {
    'map' => 'maps',
    'token' => 'tokens',
    _ => 'audio',
  };

  // ---------------------------------------------------------- characters

  /// Characters the user can read: their own, and their parties' in campaigns.
  Future<CharacterListResponse> characters({String? schemaRef, String? campaignId}) async =>
      CharacterListResponse.fromJson(
        await _json(
          'GET',
          '/api/characters',
          query: {'schema_ref': schemaRef, 'campaign_id': campaignId},
        ),
      );

  Future<CharacterDetail> character(String characterId) async =>
      CharacterDetail.fromJson(await _json('GET', '/api/characters/${_seg(characterId)}'));

  Future<CharacterDetail> createCharacter(
    String schemaRef, {
    String? name,
    String? campaignId,
  }) async => CharacterDetail.fromJson(
    await _json(
      'POST',
      '/api/characters',
      body: {'schema_ref': schemaRef, 'name': ?name, 'campaign_id': ?campaignId},
    ),
  );

  /// Changes a character. Only what is passed is sent: [data] is merged into
  /// the stored values one top-level key at a time, [unset] hands fields back
  /// to their `default_from`, and an empty [campaignId] leaves the campaign.
  Future<CharacterDetail> updateCharacter(
    String characterId, {
    Map<String, Object?>? data,
    List<String>? unset,
    String? name,
    String? status,
    String? campaignId,
    bool? gmCanEdit,
    Map<String, Object?>? portraitCrop,
  }) async => CharacterDetail.fromJson(
    await _json(
      'PUT',
      '/api/characters/${_seg(characterId)}',
      body: {
        'data': ?data,
        if (unset != null && unset.isNotEmpty) 'unset': unset,
        'name': ?name,
        'status': ?status,
        'campaign_id': ?campaignId,
        'gm_can_edit': ?gmCanEdit,
        'portrait_crop': ?portraitCrop,
      },
    ),
  );

  Future<void> deleteCharacter(String characterId) =>
      _send('DELETE', '/api/characters/${_seg(characterId)}');

  /// A self-contained export: the sheet, the values, the entries and the art.
  Future<Map<String, Object?>> exportCharacter(String characterId) =>
      _json('GET', '/api/characters/${_seg(characterId)}/export');

  /// Hands a character to [userId], a player at a campaign table its owner runs.
  /// The answer is the character as the giver now sees it.
  Future<CharacterDetail> transferCharacter(String characterId, String userId) async =>
      CharacterDetail.fromJson(
        await _json(
          'POST',
          '/api/characters/${_seg(characterId)}/transfer',
          body: {'user_id': userId},
        ),
      );

  /// Imports a Grimoire character export. With [importEntries], content the
  /// server lacks is recreated as the importer's own ruleset.
  Future<CharacterDetail> importCharacter(
    Map<String, Object?> payload, {
    bool importEntries = true,
  }) async => CharacterDetail.fromJson(
    await _json(
      'POST',
      '/api/characters/import',
      body: {'payload': payload, 'import_entries': importEntries},
    ),
  );

  /// The character importers this user can run, and those they could install.
  Future<ImporterListResponse> characterImporters() async =>
      ImporterListResponse.fromJson(await _json('GET', '/api/characters/importers'));

  /// Builds a character from another tool's file ([text] and [filename]) or
  /// [url]. [importerId] settles which importer reads it when several could;
  /// [inputs] answers the importer's declared inputs, for this import only.
  Future<ImportedCharacter> importExternalCharacter({
    String text = '',
    String filename = '',
    String url = '',
    String? importerId,
    String? campaignId,
    Map<String, String> inputs = const {},
  }) async => ImportedCharacter.fromJson(
    await _json(
      'POST',
      '/api/characters/import/external',
      body: {
        if (text.isNotEmpty) 'text': text,
        if (filename.isNotEmpty) 'filename': filename,
        if (url.isNotEmpty) 'url': url,
        'importer_id': ?importerId,
        'campaign_id': ?campaignId,
        if (inputs.isNotEmpty) 'inputs': inputs,
      },
    ),
  );

  /// Installs a file-only importer into the user's own account, or updates it.
  Future<UserImporterInstalled> installCharacterImporter(String importerId) async =>
      UserImporterInstalled.fromJson(
        await _json('POST', '/api/characters/importers/${_seg(importerId)}/install'),
      );

  Future<void> removeCharacterImporter(String importerId) =>
      _send('DELETE', '/api/characters/importers/${_seg(importerId)}');

  /// The sheets the user can make characters with.
  Future<SchemaListResponse> characterSchemas() async =>
      SchemaListResponse.fromJson(await _json('GET', '/api/characters/schemas'));

  /// Installs a sheet for this user from its JSON [document], with its HTML
  /// [layout] and CSS [styles] when it has them (the community repo keeps
  /// those in sibling files).
  Future<SchemaDetail> installCharacterSchema(
    Map<String, Object?> document, {
    String? layout,
    String? styles,
    String? mobileLayout,
    String? mobileStyles,
  }) async => SchemaDetail.fromJson(
    await _json(
      'POST',
      '/api/characters/schemas',
      body: {
        'document': document,
        'layout': ?layout,
        'styles': ?styles,
        'mobile_layout': ?mobileLayout,
        'mobile_styles': ?mobileStyles,
      },
    ),
  );

  /// One sheet, with its document: fields, formulas, layout and the parsed `layout_ast`.
  Future<SchemaDetail> characterSchema(String schemaId) async =>
      SchemaDetail.fromJson(await _json('GET', '/api/characters/schemas/${_seg(schemaId)}'));

  Future<Uint8List> characterPortrait(String characterId, {int? version}) =>
      _bytes('/api/characters/${_seg(characterId)}/portrait', query: {'v': version?.toString()});

  Future<PortraitResponse> uploadCharacterPortrait(String characterId, Upload image) async =>
      PortraitResponse.fromJson(
        await _json('POST', '/api/characters/${_seg(characterId)}/portrait', body: image),
      );

  Future<void> deleteCharacterPortrait(String characterId) =>
      _send('DELETE', '/api/characters/${_seg(characterId)}/portrait');

  /// The picture an `image` field holds; [value] is the field's stored value.
  Future<Uint8List> characterImage(String characterId, String field, {String? value}) =>
      _bytes('/api/characters/${_seg(characterId)}/images/${_seg(field)}', query: {'v': value});

  Future<ImageFieldResponse> uploadCharacterImage(
    String characterId,
    String field,
    Upload image,
  ) async => ImageFieldResponse.fromJson(
    await _json('POST', '/api/characters/${_seg(characterId)}/images/${_seg(field)}', body: image),
  );

  Future<void> deleteCharacterImage(String characterId, String field) =>
      _send('DELETE', '/api/characters/${_seg(characterId)}/images/${_seg(field)}');

  // ------------------------------------------------------------ campaigns

  /// Campaigns the user owns or belongs to, with invitations still open.
  /// Archived ones only with [includeArchived].
  Future<List<CampaignOut>> campaigns({bool includeArchived = false}) async {
    final body = await _jsonAny(
      'GET',
      '/api/campaigns',
      query: {if (includeArchived) 'include_archived': 'true'},
    );
    return [
      for (final c in body is List ? body : const <Object?>[])
        if (c is Map<String, Object?>) CampaignOut.fromJson(c),
    ];
  }

  Future<CampaignOut> campaign(String campaignId) async =>
      CampaignOut.fromJson(await _json('GET', '/api/campaigns/${_seg(campaignId)}'));

  Future<CampaignOut> createCampaign(CampaignCreate campaign) async => CampaignOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns',
      body: {
        ..._withoutNulls(campaign.toJson()),
        if (campaign.resources != null)
          'resources': [for (final r in campaign.resources!) _withoutNulls(r.toJson())],
      },
    ),
  );

  /// Changes the fields [update] sets; null leaves a field as it was and an
  /// empty string clears it.
  Future<CampaignOut> updateCampaign(String campaignId, CampaignUpdate update) async =>
      CampaignOut.fromJson(
        await _json(
          'PATCH',
          '/api/campaigns/${_seg(campaignId)}',
          body: _withoutNulls(update.toJson()),
        ),
      );

  Future<void> deleteCampaign(String campaignId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}');

  /// Makes a personal campaign one a GM runs for players. One-way.
  Future<CampaignOut> convertCampaignToGroup(String campaignId) async => CampaignOut.fromJson(
    await _json('POST', '/api/campaigns/${_seg(campaignId)}/convert-to-group', body: const {}),
  );

  Future<CampaignOut> archiveCampaign(String campaignId, {required bool archived}) async =>
      CampaignOut.fromJson(
        await _json(
          'PUT',
          '/api/campaigns/${_seg(campaignId)}/archive',
          body: {'archived': archived},
        ),
      );

  /// The users the campaign's GM can invite, with those already invited marked.
  Future<List<EligibleMemberOut>> eligibleCampaignMembers(String campaignId) async => _list(
    await _jsonAny('GET', '/api/campaigns/${_seg(campaignId)}/eligible-members'),
    EligibleMemberOut.fromJson,
  );

  Future<MemberInviteOut> inviteToCampaign(String campaignId, String userId) async =>
      MemberInviteOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/invite', body: {'user_id': userId}),
      );

  /// Answers an invitation ([status] `accepted` or `declined`, the invitee's
  /// own call; declining after joining is leaving), or sets a member's
  /// character name or sheet link. A link replaces an uploaded sheet; an
  /// empty one clears the link.
  Future<MemberStatusOut> updateCampaignMember(
    String campaignId,
    String userId, {
    String? status,
    String? characterName,
    String? characterSheetUrl,
  }) async => MemberStatusOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(userId)}',
      body: {
        'status': ?status,
        'character_name': ?characterName,
        'character_sheet_url': ?characterSheetUrl,
      },
    ),
  );

  /// Removes a player, or, for the user themselves, leaves the campaign.
  Future<void> removeCampaignMember(String campaignId, String userId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/members/${_seg(userId)}');

  // Guests: code-only accounts a GM makes for one campaign. The server serves
  // these to a signed-in session only, never to an API key.

  /// A group campaign's guests, with their invite codes.
  Future<List<GuestOut>> campaignGuests(String campaignId) async =>
      _list(await _jsonAny('GET', '/api/campaigns/${_seg(campaignId)}/guests'), GuestOut.fromJson);

  /// Makes a guest called [nickname] (the server says "Guest" for a blank one).
  Future<GuestOut> createGuest(String campaignId, String nickname) async => GuestOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/guests',
      body: GuestCreate(nickname: nickname).toJson(),
    ),
  );

  /// Gives a guest a new code. The old one stops working, and so does every
  /// sign-in made with it.
  Future<GuestOut> regenerateGuestCode(String campaignId, String memberId) async =>
      GuestOut.fromJson(
        await _json(
          'POST',
          '/api/campaigns/${_seg(campaignId)}/guests/${_seg(memberId)}/regenerate',
        ),
      );

  /// Removes a guest, and with them their guest account and what they added,
  /// unless an admin merged them into other campaigns.
  Future<void> removeGuest(String campaignId, String memberId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/guests/${_seg(memberId)}');

  /// The invite message for a guest: their link and code, ready to send.
  Future<GuestShareTemplateOut> guestShareTemplate(String campaignId, String memberId) async =>
      GuestShareTemplateOut.fromJson(
        await _json(
          'GET',
          '/api/campaigns/${_seg(campaignId)}/guests/${_seg(memberId)}/share-template',
        ),
      );

  /// The banner; [version] (the campaign's `updated_at`) keeps a replaced one fresh.
  Future<Uint8List> campaignBanner(String campaignId, {String? version}) =>
      _bytes('/api/campaigns/${_seg(campaignId)}/banner', query: {'v': version});

  Future<BannerUploadOut> uploadCampaignBanner(String campaignId, Upload image) async =>
      BannerUploadOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/banner', body: image),
      );

  Future<void> deleteCampaignBanner(String campaignId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/banner');

  /// Which slice of a banner stays in frame: 0 shows its top, 100 its bottom.
  Future<BannerFocusOut> setCampaignBannerFocus(String campaignId, int focusY) async =>
      BannerFocusOut.fromJson(
        await _json(
          'PUT',
          '/api/campaigns/${_seg(campaignId)}/banner/focus',
          body: {'focus_y': focusY},
        ),
      );

  /// A member's character art; [memberId] is the membership's id, not the user's.
  Future<Uint8List> campaignMemberArt(String campaignId, String memberId, {String? version}) =>
      _bytes(
        '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/art',
        query: {'v': version},
      );

  Future<MemberArtUploadOut> uploadCampaignMemberArt(
    String campaignId,
    String memberId,
    Upload image,
  ) async => MemberArtUploadOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/art',
      body: image,
    ),
  );

  Future<void> deleteCampaignMemberArt(String campaignId, String memberId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/art');

  // Tokens: a character's VTT picture, apart from their art. A player's is on
  // their membership; a personal campaign's owner keeps theirs on the campaign.
  // A plain upload replaces a token made in the token editor, which can then
  // no longer be reopened there.

  Future<Uint8List> campaignMemberToken(String campaignId, String memberId, {String? version}) =>
      _bytes(
        '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/token',
        query: {'v': version},
      );

  Future<MemberTokenUploadOut> uploadCampaignMemberToken(
    String campaignId,
    String memberId,
    Upload image,
  ) async => MemberTokenUploadOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/token',
      body: image,
    ),
  );

  Future<void> deleteCampaignMemberToken(String campaignId, String memberId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/token');

  Future<Uint8List> campaignOwnerToken(String campaignId, {String? version}) =>
      _bytes('/api/campaigns/${_seg(campaignId)}/owner/token', query: {'v': version});

  Future<OwnerTokenUploadOut> uploadCampaignOwnerToken(String campaignId, Upload image) async =>
      OwnerTokenUploadOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/owner/token', body: image),
      );

  Future<void> deleteCampaignOwnerToken(String campaignId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/owner/token');

  // Character sheets: a member's PDF or picture, kept with their membership.

  /// A member's uploaded sheet, named as it was uploaded.
  Future<Download> campaignMemberSheet(String campaignId, String memberId) async => Download._of(
    await _send(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/sheet',
      accept: '*/*',
    ),
  );

  /// Uploads a sheet ([sheet] a PDF or a picture), replacing the one there,
  /// or the link.
  Future<MemberSheetOut> uploadCampaignMemberSheet(
    String campaignId,
    String memberId,
    Upload sheet,
  ) async => MemberSheetOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/sheet',
      body: sheet,
    ),
  );

  Future<void> deleteCampaignMemberSheet(String campaignId, String memberId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/sheet');

  /// The blank sheets a member can start from: the library's character
  /// sheets for the campaign's system, and the campaign's own PDFs.
  Future<SheetSourcesOut> sheetSources(String campaignId) async => SheetSourcesOut.fromJson(
    await _json('GET', '/api/campaigns/${_seg(campaignId)}/sheet-sources'),
  );

  /// Copies a blank sheet ([sourceType] `book` or `file`) into a member's slot.
  Future<MemberSheetOut> copyBlankSheet(
    String campaignId,
    String memberId, {
    required String sourceType,
    required String sourceId,
  }) async => MemberSheetOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/members/${_seg(memberId)}/sheet/duplicate',
      body: {'source_type': sourceType, 'source_id': sourceId},
    ),
  );

  /// Sets the banner from an image the server already holds: a library map,
  /// token, book cover or audio artwork, or one of the campaign's own uploads
  /// ([sourceType] `map`, `token`, `book`, `audio` or `campaign_file`).
  Future<BannerUploadOut> setCampaignBannerFromSource(
    String campaignId, {
    required String sourceType,
    required String sourceId,
  }) async => BannerUploadOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/banner/from-source',
      body: BannerSourceIn(sourceType: sourceType, sourceId: sourceId).toJson(),
    ),
  );

  // ------------------------------------------------------------ resources

  /// The library items and files linked to a campaign that the user may see.
  /// The GM's copy carries each private resource's share list.
  Future<List<LinkedResourceOut>> campaignResources(String campaignId) async => _list(
    await _jsonAny('GET', '/api/campaigns/${_seg(campaignId)}/resources'),
    LinkedResourceOut.fromJson,
  );

  /// Links [resources] at once. Ones already linked, or that the user may not
  /// link, are skipped; the answer holds the links that were made.
  Future<List<LinkedResourceOut>> linkCampaignResources(
    String campaignId,
    List<ResourceAdd> resources,
  ) async => _list(
    _decode(
      await _send(
        'POST',
        '/api/campaigns/${_seg(campaignId)}/resources/bulk',
        body: {
          'resources': [for (final r in resources) _withoutNulls(r.toJson())],
        },
      ),
    ),
    LinkedResourceOut.fromJson,
  );

  /// Changes a link's visibility, share list or category. A [ResourceUpdate]
  /// with `categoryId: ''` puts it back in its type's group.
  Future<LinkedResourceOut> updateCampaignResource(
    String campaignId,
    String resourceId,
    ResourceUpdate update,
  ) async => LinkedResourceOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/resources/${_seg(resourceId)}',
      body: _withoutNulls(update.toJson()),
    ),
  );

  /// Puts the campaign's links in the order of [orderedIds].
  Future<void> reorderCampaignResources(String campaignId, List<String> orderedIds) => _send(
    'PUT',
    '/api/campaigns/${_seg(campaignId)}/resources/reorder',
    body: {'ordered_ids': orderedIds},
  );

  /// Unlinks a resource. An uploaded file is deleted with it.
  Future<void> removeCampaignResource(String campaignId, String resourceId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/resources/${_seg(resourceId)}');

  /// Uploads a file for the campaign, linked GM-only.
  Future<LinkedResourceOut> uploadCampaignFile(String campaignId, Upload file) async =>
      LinkedResourceOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/files', body: file),
      );

  /// One of the campaign's uploaded files.
  Future<Download> campaignFile(String campaignId, String fileId) async => Download._of(
    await _send('GET', '/api/campaigns/${_seg(campaignId)}/files/${_seg(fileId)}', accept: '*/*'),
  );

  /// The library search behind the resource picker: one [resourceType]
  /// (`book`, `map`, `token` or `audio`) at a time, matched on name and folder.
  /// [systemId] narrows books to a system and the systems under it.
  Future<List<ResourceSearchHit>> searchResources({
    String query = '',
    String? resourceType,
    String? systemId,
  }) async => _list(
    await _jsonAny(
      'GET',
      '/api/campaigns/resources/search',
      query: {
        'q': query,
        'resource_type': resourceType,
        'system_id': (systemId ?? '').isEmpty ? null : systemId,
      },
    ),
    ResourceSearchHit.fromJson,
  );

  /// A system's books for a new campaign, its core books flagged `suggested`.
  Future<List<SuggestedResourceOut>> suggestedResources(String systemId) async => _list(
    await _jsonAny('GET', '/api/campaigns/resources/suggested/${_seg(systemId)}'),
    SuggestedResourceOut.fromJson,
  );

  /// The campaign's resource categories, in the GM's order.
  Future<List<CampaignCategoryOut>> campaignCategories(String campaignId) async => _list(
    await _jsonAny(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/categories',
      query: {'kind': 'resource'},
    ),
    CampaignCategoryOut.fromJson,
  );

  Future<CampaignCategoryOut> createCampaignCategory(String campaignId, String name) async =>
      CampaignCategoryOut.fromJson(
        await _json(
          'POST',
          '/api/campaigns/${_seg(campaignId)}/categories',
          body: _withoutNulls(CategoryCreate(name: name, kind: 'resource').toJson()),
        ),
      );

  Future<CampaignCategoryOut> renameCampaignCategory(
    String campaignId,
    String categoryId,
    String name,
  ) async => CampaignCategoryOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/categories/${_seg(categoryId)}',
      body: {'name': name},
    ),
  );

  Future<void> reorderCampaignCategories(String campaignId, List<String> orderedIds) => _send(
    'PUT',
    '/api/campaigns/${_seg(campaignId)}/categories/reorder',
    body: {'ordered_ids': orderedIds},
  );

  /// The order of the resource groups: `cat:<id>` and `type:<type>` keys.
  /// The answer is the order as stored, unknown keys dropped.
  Future<List<String>> setResourceGroupOrder(String campaignId, List<String> orderedKeys) async =>
      ResourceGroupOrderOut.fromJson(
        await _json(
          'PUT',
          '/api/campaigns/${_seg(campaignId)}/resource-group-order',
          body: {'ordered_keys': orderedKeys},
        ),
      ).resourceGroupOrder;

  /// Deletes a category. Its resources go back to their type's group, or,
  /// with [unlinkItems], are unlinked too.
  Future<void> deleteCampaignCategory(
    String campaignId,
    String categoryId, {
    bool unlinkItems = false,
  }) => _send(
    'DELETE',
    '/api/campaigns/${_seg(campaignId)}/categories/${_seg(categoryId)}',
    query: {'mode': unlinkItems ? 'delete_items' : 'uncategorize'},
  );

  // ----------------------------------------------------------------- wiki

  /// The campaign's notes this user may read, in the tree's order. [mine]
  /// keeps only the ones they wrote; [includeHidden] adds the ones they hid.
  Future<List<WikiPageListItem>> wikiPages(
    String campaignId, {
    bool mine = false,
    bool includeHidden = false,
  }) async => _list(
    await _jsonAny(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/wiki',
      query: {if (mine) 'mine': 'true', if (includeHidden) 'include_hidden': 'true'},
    ),
    WikiPageListItem.fromJson,
  );

  /// One note in full. A player's copy has the GM's ||secrets|| taken out.
  Future<WikiPageDetailOut> wikiPage(String campaignId, String pageId) async =>
      WikiPageDetailOut.fromJson(
        await _json('GET', '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}'),
      );

  Future<WikiPageSummaryOut> createWikiPage(String campaignId, WikiPageCreate page) async =>
      WikiPageSummaryOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/wiki', body: page.toJson()),
      );

  /// Saves the fields [changes] sets; the rest stay as they are. Refused with
  /// 412 when [WikiPageUpdate.baseBody] no longer matches the page, and with
  /// 409 when an autosave reaches a page other people can see.
  Future<WikiPageSummaryOut> updateWikiPage(
    String campaignId,
    String pageId,
    WikiPageUpdate changes,
  ) async => WikiPageSummaryOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}',
      body: {
        for (final e in changes.toJson().entries)
          if (e.value != null) e.key: e.value,
      },
    ),
  );

  /// Adds a pin to map page [pageId]. A [WikiMapPinCreate.targetTitle] that
  /// names no note makes an empty one, the way a `[[link]]` does.
  Future<WikiMapPinOut> createWikiPin(
    String campaignId,
    String pageId,
    WikiMapPinCreate pin,
  ) async => WikiMapPinOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/pins',
      body: _withoutNulls(pin.toJson()),
    ),
  );

  /// Moves or edits a pin. Null fields stay as they are; `''` clears an icon,
  /// and a `''` target page unlinks the pin.
  Future<WikiMapPinOut> updateWikiPin(
    String campaignId,
    String pageId,
    String pinId,
    WikiMapPinUpdate changes,
  ) async => WikiMapPinOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/pins/${_seg(pinId)}',
      body: _withoutNulls(changes.toJson()),
    ),
  );

  Future<void> deleteWikiPin(String campaignId, String pageId, String pinId) => _send(
    'DELETE',
    '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/pins/${_seg(pinId)}',
  );

  /// Moves a note to the trash; its subpages move up to its parent.
  Future<void> deleteWikiPage(String campaignId, String pageId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}');

  /// Hides a note, and its subpages, from this user's own view.
  Future<void> hideWikiPage(String campaignId, String pageId) =>
      _send('POST', '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/hide');

  Future<void> unhideWikiPage(String campaignId, String pageId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/hide');

  /// Puts the notes this user may move in [orderedIds]' order, in the slots
  /// they already hold. Notes they can't see or edit keep their places.
  Future<void> reorderWikiPages(String campaignId, List<String> orderedIds) => _send(
    'PUT',
    '/api/campaigns/${_seg(campaignId)}/wiki/reorder',
    body: WikiReorder(orderedIds: orderedIds).toJson(),
  );

  /// Notes whose title or text holds [query].
  Future<WikiSearchOut> searchWiki(String campaignId, String query) async => WikiSearchOut.fromJson(
    await _json('GET', '/api/campaigns/${_seg(campaignId)}/wiki/search', query: {'q': query}),
  );

  /// Every note's title and headings, for suggesting `[[links]]`.
  Future<List<WikiPageTitleOut>> wikiTitles(String campaignId) async => _list(
    await _jsonAny('GET', '/api/campaigns/${_seg(campaignId)}/wiki/titles'),
    WikiPageTitleOut.fromJson,
  );

  /// A note's earlier versions, newest first.
  Future<WikiHistoryOut> wikiHistory(String campaignId, String pageId) async =>
      WikiHistoryOut.fromJson(
        await _json('GET', '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/history'),
      );

  Future<WikiRevisionOut> wikiRevision(String campaignId, String pageId, String revisionId) async =>
      WikiRevisionOut.fromJson(
        await _json(
          'GET',
          '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/history/${_seg(revisionId)}',
        ),
      );

  /// Saves the note as it read in that version; the current text stays in its history.
  Future<WikiPageSummaryOut> restoreWikiRevision(
    String campaignId,
    String pageId,
    String revisionId,
  ) async => WikiPageSummaryOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/wiki/${_seg(pageId)}/history/${_seg(revisionId)}/restore',
    ),
  );

  /// The wiki's deleted notes, kept for 30 days.
  Future<List<WikiTrashItemOut>> wikiTrash(String campaignId) async => _list(
    await _jsonAny('GET', '/api/campaigns/${_seg(campaignId)}/wiki/trash'),
    WikiTrashItemOut.fromJson,
  );

  Future<WikiPageSummaryOut> restoreWikiTrash(String campaignId, String pageId) async =>
      WikiPageSummaryOut.fromJson(
        await _json(
          'POST',
          '/api/campaigns/${_seg(campaignId)}/wiki/trash/${_seg(pageId)}/restore',
        ),
      );

  Future<void> purgeWikiTrash(String campaignId, String pageId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/wiki/trash/${_seg(pageId)}');

  /// The wiki as a file: [format] `md` (a zip of one Markdown file per note),
  /// `mdfile` (every note in one Markdown file) or `json` (a Grimoire bundle).
  /// Holds only what this user may read, without the GM's secrets for a player.
  Future<Download> exportWiki(String campaignId, String format) async => Download._of(
    await _send(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/wiki/export',
      query: {'format': format},
      accept: '*/*',
    ),
  );

  /// Adds notes from one file: Markdown, a zip of it, a Grimoire JSON bundle or
  /// a LegendKeeper export. Existing notes are never overwritten.
  Future<WikiImportOut> importWiki(String campaignId, Upload file) async => WikiImportOut.fromJson(
    await _json('POST', '/api/campaigns/${_seg(campaignId)}/wiki/import', body: file),
  );

  /// Adds notes from a folder's Markdown files, each named by its path inside
  /// the folder, so folders become parent notes. Sent in one request so links
  /// between them resolve together.
  Future<WikiImportOut> importWikiFolder(
    String campaignId,
    List<({String path, List<int> bytes})> files,
  ) async => WikiImportOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/wiki/import',
      body: _Parts(
        [
          for (final f in files)
            (
              field: 'files',
              upload: Upload(
                f.bytes,
                filename: f.path.split('/').last,
                contentType: 'text/markdown',
              ),
            ),
        ],
        [for (final f in files) (name: 'paths', value: f.path)],
      ),
    ),
  );

  /// The campaign's note templates, with what the server allows.
  Future<WikiTemplateListOut> wikiTemplates(String campaignId) async =>
      WikiTemplateListOut.fromJson(
        await _json('GET', '/api/campaigns/${_seg(campaignId)}/wiki/templates'),
      );

  /// One template, its page defaults apart from its text.
  Future<WikiTemplateDetailOut> wikiTemplate(String campaignId, String templateId) async =>
      WikiTemplateDetailOut.fromJson(
        await _json('GET', '/api/campaigns/${_seg(campaignId)}/wiki/templates/${_seg(templateId)}'),
      );

  Future<WikiTemplateDetailOut> createWikiTemplate(
    String campaignId,
    WikiTemplateInput template,
  ) async => WikiTemplateDetailOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/wiki/templates',
      body: _withoutNulls(template.toJson()),
    ),
  );

  /// Null fields stay as they are.
  Future<WikiTemplateDetailOut> updateWikiTemplate(
    String campaignId,
    String templateId,
    WikiTemplateUpdate changes,
  ) async => WikiTemplateDetailOut.fromJson(
    await _json(
      'PATCH',
      '/api/campaigns/${_seg(campaignId)}/wiki/templates/${_seg(templateId)}',
      body: _withoutNulls(changes.toJson()),
    ),
  );

  Future<void> deleteWikiTemplate(String campaignId, String templateId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/wiki/templates/${_seg(templateId)}');

  /// Adds a template from a Markdown file or an exported template zip.
  Future<WikiTemplateDetailOut> uploadWikiTemplate(String campaignId, Upload file) async =>
      WikiTemplateDetailOut.fromJson(
        await _json('POST', '/api/campaigns/${_seg(campaignId)}/wiki/templates/upload', body: file),
      );

  /// A template as the community repository's folder, zipped.
  Future<Download> exportWikiTemplate(String campaignId, String templateId) async => Download._of(
    await _send(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/wiki/templates/${_seg(templateId)}/export',
      accept: '*/*',
    ),
  );

  /// The community catalogue of templates, in folders. [refresh] skips the
  /// server's cached copy.
  Future<WikiTemplateBrowseOut> browseWikiTemplates(
    String campaignId, {
    bool refresh = false,
  }) async => WikiTemplateBrowseOut.fromJson(
    await _json(
      'GET',
      '/api/campaigns/${_seg(campaignId)}/wiki/templates/browse',
      query: {if (refresh) 'refresh': 'true'},
    ),
  );

  /// Copies a catalogue template into the campaign, from [indexUrl] when it is
  /// in more than one catalogue.
  Future<WikiTemplateDetailOut> downloadWikiTemplate(
    String campaignId,
    String templateId, {
    String? indexUrl,
  }) async => WikiTemplateDetailOut.fromJson(
    await _json(
      'POST',
      '/api/campaigns/${_seg(campaignId)}/wiki/templates/download/${_seg(templateId)}',
      query: {'index_url': indexUrl},
    ),
  );

  // ------------------------------------------------------------ compendium

  /// What a system's compendium holds: its content types and counts, and the
  /// packs and sheets linked to it.
  Future<CompendiumSummary> compendium(String systemId) async =>
      CompendiumSummary.fromJson(await _json('GET', '/api/systems/${_seg(systemId)}/compendium'));

  /// One page of a content type, searched and narrowed by [filters] (field to value).
  Future<CompendiumBrowseResponse> compendiumBrowse(
    String systemId,
    String contentType, {
    String search = '',
    int page = 1,
    int pageSize = 50,
    Map<String, String> filters = const {},
  }) async => CompendiumBrowseResponse.fromJson(
    await _json(
      'GET',
      '/api/systems/${_seg(systemId)}/compendium/${_seg(contentType)}',
      query: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        'page': '$page',
        'page_size': '$pageSize',
        for (final e in filters.entries)
          if (e.value.isNotEmpty) 'filter[${e.key}]': e.value,
      },
    ),
  );

  /// One entry, with the definition of its type.
  Future<CompendiumEntryDetail> compendiumEntry(
    String systemId,
    String contentType,
    String entryId, {
    String? origin,
  }) async => CompendiumEntryDetail.fromJson(
    await _json(
      'GET',
      '/api/systems/${_seg(systemId)}/compendium/${_seg(contentType)}/${_seg(entryId)}',
      query: {'origin': origin},
    ),
  );

  /// Entries of every type in a system's compendium matching [q].
  Future<List<CompendiumSearchResult>> compendiumSearch(
    String systemId,
    String q, {
    int limit = 50,
  }) async =>
      CompendiumSearchResponse.fromJson(
        await _json(
          'GET',
          '/api/systems/${_seg(systemId)}/compendium/search',
          query: {'q': q, 'limit': '$limit'},
        ),
      ).results ??
      const [];

  /// Links content packs and character sheets to a system's compendium (GMs
  /// and admins). A list left out stays as it is.
  Future<CompendiumSummary> setCompendiumLinks(
    String systemId, {
    List<String>? packIds,
    List<String>? sheetIds,
  }) async => CompendiumSummary.fromJson(
    await _json(
      'PUT',
      '/api/systems/${_seg(systemId)}/compendium/links',
      body: {'pack_ids': ?packIds, 'sheet_ids': ?sheetIds},
    ),
  );

  // ------------------------------------------------------------ browsing

  /// Your saved filters for one list (`systems`, `books`, `maps`...).
  Future<List<SavedFilterOut>> savedFilters(String scope) async => SavedFiltersResponse.fromJson(
    await _json('GET', '/api/saved-filters', query: {'scope': scope}),
  ).filters;

  /// Saves [state] as filter [name] for [scope]; the same name replaces it.
  Future<SavedFilterOut> saveFilter(
    String scope,
    String name,
    Map<String, Object?> state, {
    bool asDefault = false,
  }) async => SavedFilterOut.fromJson(
    await _json(
      'POST',
      '/api/saved-filters',
      body: {'scope': scope, 'name': name, 'state': state, 'is_default': asDefault},
    ),
  );

  /// Makes filter [id] its list's default, or no longer.
  Future<SavedFilterOut> setDefaultFilter(String id, bool isDefault) async =>
      SavedFilterOut.fromJson(
        await _json('PATCH', '/api/saved-filters/${_seg(id)}', body: {'is_default': isDefault}),
      );

  Future<void> deleteFilter(String id) => _send('DELETE', '/api/saved-filters/${_seg(id)}');

  /// Your pins in one view (`systems`, `maps`...), oldest first.
  Future<List<PinOut>> pins(String collection) async =>
      PinsResponse.fromJson(await _json('GET', '/api/pins', query: {'collection': collection}))
          .pins;

  Future<PinOut> addPin(String collection, String target) async => PinOut.fromJson(
    await _json('POST', '/api/pins', body: {'collection': collection, 'target': target}),
  );

  Future<void> removePin(String id) => _send('DELETE', '/api/pins/${_seg(id)}');

  /// What you have favorited, by type and id.
  Future<List<FavoriteRef>> favorites() async =>
      FavoritesResponse.fromJson(await _json('GET', '/api/favorites')).favorites;

  Future<void> addFavorite(String itemType, String itemId) =>
      _send('POST', '/api/favorites', body: {'item_type': itemType, 'item_id': itemId});

  Future<void> removeFavorite(String itemType, String itemId) =>
      _send('DELETE', '/api/favorites/${_seg(itemType)}/${_seg(itemId)}');

  // ----------------------------------------------------------------- tags

  /// Everything a person has favorited, each as the server describes it:
  /// `item_type`, `item_id`, and a title, name or filename.
  Future<List<Map<String, Object?>>> favoriteItems() async => [
    for (final i in FavoritesResponse.fromJson(await _json('GET', '/api/favorites')).items)
      if (i is Map) i.cast<String, Object?>(),
  ];

  /// What carries tag [internal]: a page of one [resourceType]'s items (or
  /// every type's counts and folders, with [limit] 0), each a map as
  /// [favoriteItems] gives them.
  Future<TagItemsResponse> tagItems(
    String internal, {
    String? resourceType,
    int limit = 60,
    int offset = 0,
  }) async => TagItemsResponse.fromJson(
    await _json(
      'GET',
      '/api/tags/${_seg(internal)}/items',
      query: {'resource_type': resourceType, 'limit': '$limit', 'offset': '$offset'},
    ),
  );

  /// A page of what sits in [folder], a folder carrying tag [internal].
  Future<TagFolderItemsResponse> tagFolderItems(
    String internal,
    String resourceType,
    String folder, {
    int limit = 60,
    int offset = 0,
  }) async => TagFolderItemsResponse.fromJson(
    await _json(
      'GET',
      '/api/tags/${_seg(internal)}/folder-items',
      query: {
        'resource_type': resourceType,
        'folder': folder,
        'limit': '$limit',
        'offset': '$offset',
      },
    ),
  );

  /// Renames a tag (GMs and admins); its key may change, or it may join a
  /// tag of that name already.
  Future<TagRenamedResponse> renameTag(String internal, String display) async =>
      TagRenamedResponse.fromJson(
        await _json('PATCH', '/api/tags/${_seg(internal)}', body: {'display': display}),
      );

  /// Takes a tag off everything that carries it (GMs and admins).
  Future<void> deleteTag(String internal) => _send('DELETE', '/api/tags/${_seg(internal)}');

  /// An archive of what carries tag [tag]: all of it (`tag`), one type
  /// (`tag_type`), or one tagged folder (`tag_folder`).
  Future<StreamedDownload> streamTagArchive(
    String type,
    String tag, {
    String? resourceType,
    String? folder,
    String format = 'zip',
  }) => _stream(
    '/api/downloads/archive',
    query: {
      'type': type,
      'tag': tag,
      'resource_type': resourceType,
      'folder': folder,
      'fmt': format,
    },
  );

  // ------------------------------------------------------------ share links

  /// This user's share links, newest first; with [resourceType] and
  /// [resourceId], only those for that one item. Revoked links stay listed.
  Future<List<ShareLinkOut>> shareLinks({String? resourceType, String? resourceId}) async => _list(
    await _jsonAny(
      'GET',
      '/api/share-links',
      query: {'resource_type': resourceType, 'resource_id': resourceId},
    ),
    ShareLinkOut.fromJson,
  );

  /// Every share link user [userId] made (admins only).
  Future<List<ShareLinkOut>> userShareLinks(String userId) async =>
      _list(await _jsonAny('GET', '/api/share-links/users/${_seg(userId)}'), ShareLinkOut.fromJson);

  /// A new link to item [resourceId] of [resourceType] (book, map, token,
  /// audio or model). A null [expiresInDays] never expires; an empty
  /// [password] means none.
  Future<ShareLinkOut> createShareLink({
    required String resourceType,
    required String resourceId,
    String label = '',
    int? expiresInDays,
    String password = '',
  }) async => ShareLinkOut.fromJson(
    await _json(
      'POST',
      '/api/share-links',
      body: {
        'resource_type': resourceType,
        'resource_id': resourceId,
        'label': label,
        'expires_in_days': expiresInDays,
        if (password.isNotEmpty) 'password': password,
      },
    ),
  );

  /// Stops link [id] working; it stays listed, as revoked.
  Future<ShareLinkOut> revokeShareLink(String id) async =>
      ShareLinkOut.fromJson(await _json('POST', '/api/share-links/${_seg(id)}/revoke'));

  /// Deletes link [id] for good.
  Future<void> deleteShareLink(String id) => _send('DELETE', '/api/share-links/${_seg(id)}');

  Future<List<TagListItem>> tags() async =>
      TagsResponse.fromJson(await _json('GET', '/api/tags')).tags;

  /// Everything carrying tag [internal], every page of it. Items differ by
  /// type, so each is the server's map: `item_type`, `item_id`, and a
  /// `title` or `filename`.
  Future<List<Map<String, Object?>>> taggedItems(String internal) async {
    final out = <Map<String, Object?>>[];
    for (var offset = 0; ; offset += 500) {
      final page = TagItemsResponse.fromJson(
        await _json(
          'GET',
          '/api/tags/${_seg(internal)}/items',
          query: {'limit': '500', 'offset': '$offset'},
        ),
      );
      out.addAll(page.items.whereType<Map<String, Object?>>());
      if (page.items.isEmpty || out.length >= page.total) return out;
    }
  }

  // ------------------------------------------------------------- settings

  /// Settings every signed-in user reads: hidden sections, upload limits.
  Future<UISettingsResponse> uiSettings() async =>
      UISettingsResponse.fromJson(await _json('GET', '/api/settings/ui'));

  // ------------------------------------------------- schedule and calendar

  /// The campaign's schedule and its next ten sessions; no definition when it
  /// has none.
  Future<ScheduleOut> campaignSchedule(String campaignId) async =>
      ScheduleOut.fromJson(await _json('GET', '/api/campaigns/${_seg(campaignId)}/schedule'));

  /// Saves the schedule of a group campaign, replacing any it had.
  Future<ScheduleOut> saveCampaignSchedule(String campaignId, ScheduleUpsert schedule) async =>
      ScheduleOut.fromJson(
        await _json(
          'PUT',
          '/api/campaigns/${_seg(campaignId)}/schedule',
          body: _withoutNulls(schedule.toJson()),
        ),
      );

  Future<void> deleteCampaignSchedule(String campaignId) =>
      _send('DELETE', '/api/campaigns/${_seg(campaignId)}/schedule');

  /// Everyone's answers for the next sessions, the GM's row first.
  Future<AvailabilityOut> campaignAvailability(String campaignId) async => AvailabilityOut.fromJson(
    await _json('GET', '/api/campaigns/${_seg(campaignId)}/availability'),
  );

  /// Answers for session [date] (`YYYY-MM-DD`): for the user, or, from the GM,
  /// for player [userId].
  Future<AvailabilitySetOut> setCampaignAvailability(
    String campaignId,
    String date, {
    required String status,
    String? userId,
  }) async => AvailabilitySetOut.fromJson(
    await _json(
      'PUT',
      '/api/campaigns/${_seg(campaignId)}/availability/${_seg(date)}',
      body: {'status': status, 'user_id': ?userId},
    ),
  );

  /// Calls session [date] off, or back on when it was off. The GM's alone.
  Future<SessionDateCancelOut> toggleCampaignSessionCancelled(
    String campaignId,
    String date,
  ) async => SessionDateCancelOut.fromJson(
    await _json(
      'PUT',
      '/api/campaigns/${_seg(campaignId)}/availability/${_seg(date)}/cancel',
      body: const {},
    ),
  );

  /// The campaign's upcoming sessions as an .ics file.
  Future<Uint8List> campaignCalendarFile(String campaignId) async => (await _send(
    'GET',
    '/api/campaigns/${_seg(campaignId)}/calendar.ics',
    accept: 'text/calendar,*/*',
  )).bodyBytes;

  /// The user's calendar feed links, with campaign [campaignId]'s own when named.
  Future<CalendarSubscriptionOut> calendarSubscription({String? campaignId}) async =>
      CalendarSubscriptionOut.fromJson(
        await _json(
          'GET',
          '/api/campaigns/calendar/subscription',
          query: {'campaign_id': campaignId},
        ),
      );

  /// Makes the user's calendar feed links, replacing (and so breaking) any old ones.
  Future<CalendarSubscriptionOut> createCalendarLinks({String? campaignId}) async =>
      CalendarSubscriptionOut.fromJson(
        await _json(
          'POST',
          '/api/campaigns/calendar/subscription',
          query: {'campaign_id': campaignId},
          body: const {},
        ),
      );

  /// Stops every feed link the user has handed to a calendar app.
  Future<CalendarSubscriptionOut> revokeCalendarLinks() async => CalendarSubscriptionOut.fromJson(
    await _json('DELETE', '/api/campaigns/calendar/subscription'),
  );

  // ------------------------------------------------------ content catalog

  /// The content types the user's copy of sheet [schemaId] declares.
  Future<ContentTypeListResponse> contentTypes(String schemaId) async =>
      ContentTypeListResponse.fromJson(await _json('GET', '/api/content/${_seg(schemaId)}/types'));

  /// One page of a content type: searched, filtered by `filter_fields` facet
  /// values in [filters], and sorted by the type's default when [search] is empty.
  Future<CatalogResponse> browseContent(
    String schemaId,
    String contentType, {
    String search = '',
    int page = 1,
    int? pageSize,
    Map<String, String> filters = const {},
  }) async => CatalogResponse.fromJson(
    await _json(
      'GET',
      '/api/content/${_seg(schemaId)}/${_seg(contentType)}',
      query: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        'page': '$page',
        'page_size': pageSize?.toString(),
        for (final f in filters.entries)
          if (f.value.isNotEmpty) 'filter[${f.key}]': f.value,
      },
    ),
  );

  /// One catalog entry in full.
  Future<CatalogEntry> contentEntry(
    String schemaId,
    String contentType,
    String entryId, {
    String? source,
  }) async => CatalogEntry.fromJson(
    await _json(
      'GET',
      '/api/content/${_seg(schemaId)}/${_seg(contentType)}/${_seg(entryId)}',
      query: {'source': source},
    ),
  );

  /// Many references at once. Ids nothing provides come back marked `missing`.
  Future<ResolveResponse> resolveContent(String schemaId, List<String> ids) async =>
      ResolveResponse.fromJson(
        await _json('GET', '/api/content/${_seg(schemaId)}/resolve', query: {'ids': ids.join(',')}),
      );

  // ----------------------------------------------------------- transport

  /// [path] resolved against [baseUrl], keeping any sub-path the server sits under.
  /// A query value is a string, or a list of strings sent as the name repeated.
  Uri resolve(String path, [Map<String, Object?>? query]) {
    final params = <String, Object>{
      for (final e in (query ?? const <String, Object?>{}).entries)
        if (e.value case final String v)
          e.key: v
        else if (e.value case final Iterable<Object?> list)
          e.key: [for (final v in list) '$v'],
    };
    return baseUrl.replace(
      path: '${baseUrl.path}$path',
      queryParameters: params.isEmpty ? null : params,
    );
  }

  Future<LoginResponse> _signIn(String path, Map<String, Object?> body) async {
    final response = await _send('POST', path, body: body, auth: false);
    final login = LoginResponse.fromJson(_decodeObject(response));
    _setCredentials(Credentials(accessToken: login.token, refreshToken: _refreshCookie(response)));
    return login;
  }

  Future<Map<String, Object?>> _json(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    bool auth = true,
  }) async => _decodeObject(await _send(method, path, query: query, body: body, auth: auth));

  Future<Object?> _jsonAny(String method, String path, {Map<String, Object?>? query}) async {
    final response = await _send(method, path, query: query);
    return _decode(response);
  }

  Future<Uint8List> _bytes(String path, {Map<String, Object?>? query}) async =>
      (await _send('GET', path, query: query, accept: 'image/*,*/*')).bodyBytes;

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    bool auth = true,
    String accept = 'application/json',
    Map<String, String>? headers,
  }) async {
    final url = resolve(path, query);
    var sentWith = _credentials;
    var response = await _once(method, url, body, auth, accept, headers);
    if (response.statusCode == 401 && auth && _credentials.canRefresh) {
      if (await _refresh(sentWith)) {
        sentWith = _credentials;
        response = await _once(method, url, body, auth, accept, headers);
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    // Only when nothing has replaced the credentials since this request went out.
    if (response.statusCode == 401 && auth && sentWith == _credentials && sentWith.isSignedIn) {
      // Rejected and past refreshing (an API key, no refresh token, or a refresh
      // that failed): these credentials are dead, so stop presenting as signed in.
      _setCredentials(Credentials.none);
    }
    throw GrimoireException(
      _errorMessage(response),
      statusCode: response.statusCode,
      gone: _serverGone(response),
      detail: _errorDetail(response),
      retryAfter: response.headers['retry-after'],
    );
  }

  /// A GET whose body is handed over as it arrives: for files too big to
  /// hold in memory. Retried once after a token refresh, like [_send].
  Future<StreamedDownload> _stream(String path, {Map<String, Object?>? query}) async {
    final response = await _openStream(path, query: query);
    return StreamedDownload(
      response.stream,
      filename: dispositionFilename(response.headers['content-disposition']),
      length: response.contentLength,
    );
  }

  /// The answer to a GET, its body still to be read; refused answers throw.
  Future<http.StreamedResponse> _openStream(
    String path, {
    Map<String, Object?>? query,
    Map<String, String> headers = const {},
  }) async {
    final url = resolve(path, query);
    var sentWith = _credentials;
    var response = await _streamOnce(url, headers);
    if (response.statusCode == 401 && _credentials.canRefresh) {
      await response.stream.drain<void>();
      if (await _refresh(sentWith)) {
        sentWith = _credentials;
        response = await _streamOnce(url, headers);
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    final full = await http.Response.fromStream(response);
    if (full.statusCode == 401 && sentWith == _credentials && sentWith.isSignedIn) {
      _setCredentials(Credentials.none);
    }
    throw GrimoireException(
      _errorMessage(full),
      statusCode: full.statusCode,
      gone: _serverGone(full),
      detail: _errorDetail(full),
    );
  }

  Future<http.StreamedResponse> _streamOnce(Uri url, Map<String, String> headers) async {
    final request = http.Request('GET', url)
      ..followRedirects = true
      ..headers['Accept'] = '*/*'
      ..headers.addAll(headers);
    if (userAgent != null) request.headers['User-Agent'] = userAgent!;
    final c = _credentials;
    if (c.usesApiKey) {
      request.headers['X-API-Key'] = c.apiKey!;
    } else if (c.accessToken != null) {
      request.headers['Authorization'] = 'Bearer ${c.accessToken}';
    }
    try {
      // Only the answer's start is timed: a big file takes as long as it takes.
      final response = await _http.send(request).timeout(timeout);
      onReached?.call(!_serverGone(response));
      return response;
    } on TimeoutException {
      onReached?.call(false);
      throw GrimoireException('${url.host} did not answer in time');
    } on http.ClientException catch (e) {
      onReached?.call(false);
      throw GrimoireException('Could not reach ${url.host}: ${e.message}');
    } on IOException catch (e) {
      onReached?.call(false);
      throw _ioFailure(url, e);
    }
  }

  Future<http.Response> _once(
    String method,
    Uri url,
    Object? body,
    bool auth,
    String accept,
    Map<String, String>? extraHeaders,
  ) async {
    final http.BaseRequest request;
    if (body is Upload || body is _Parts) {
      // Rebuilt on every attempt: a multipart request can only be sent once.
      final parts = body is Upload ? _Parts([(field: 'file', upload: body)]) : body as _Parts;
      request = http.MultipartRequest(method, url)
        ..files.addAll([
          for (final f in parts.files)
            http.MultipartFile.fromBytes(
              f.field,
              f.upload.bytes,
              filename: f.upload.filename,
              contentType: MediaType.parse(f.upload.contentType),
            ),
          // A part without a file name is a form field. Sent as parts rather
          // than `fields`, which can't repeat a name.
          for (final f in parts.fields) http.MultipartFile.fromString(f.name, f.value),
        ]);
    } else {
      request = http.Request(method, url);
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        (request as http.Request).body = jsonEncode(body);
      }
    }
    request
      ..followRedirects = true
      ..headers['Accept'] = accept;
    if (userAgent != null) request.headers['User-Agent'] = userAgent!;
    if (auth) {
      final c = _credentials;
      if (c.usesApiKey) {
        request.headers['X-API-Key'] = c.apiKey!;
      } else if (c.accessToken != null) {
        request.headers['Authorization'] = 'Bearer ${c.accessToken}';
      }
    }
    if (extraHeaders != null) request.headers.addAll(extraHeaders);
    try {
      final streamed = await _http.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);
      onReached?.call(!_serverGone(response));
      return response;
    } on TimeoutException {
      onReached?.call(false);
      throw GrimoireException('${url.host} did not answer in time');
    } on http.ClientException catch (e) {
      onReached?.call(false);
      throw GrimoireException('Could not reach ${url.host}: ${e.message}');
    } on IOException catch (e) {
      onReached?.call(false);
      throw _ioFailure(url, e);
    }
  }

  /// Exchanges the refresh token for a new pair; true when it worked.
  ///
  /// [sentWith] is what the failed request was sent with: when another call
  /// has refreshed since, its new token is used without a second refresh
  /// (which would replay the rotated-away refresh token).
  Future<bool> _refresh(Credentials sentWith) {
    if (sentWith != _credentials && _credentials.isSignedIn) return Future.value(true);
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final refresh = _credentials.refreshToken;
    if (refresh == null) return false;
    try {
      final response = await _send(
        'POST',
        '/api/auth/refresh',
        auth: false,
        headers: {'Cookie': '$refreshCookieName=$refresh'},
      );
      final login = LoginResponse.fromJson(_decodeObject(response));
      _setCredentials(
        Credentials(accessToken: login.token, refreshToken: _refreshCookie(response) ?? refresh),
      );
      return true;
    } on GrimoireException catch (e) {
      // Only the server's own refusal signs out: not being offline, nor a
      // server that is restarting or a proxy in front of it.
      if (!e.isUnauthorized && !e.isForbidden) rethrow;
      _setCredentials(Credentials.none);
      return false;
    }
  }

  void _setCredentials(Credentials next) {
    if (next == _credentials) return;
    _credentials = next;
    onCredentialsChanged?.call(next);
  }

  /// Failures package:http passes on as they are, a refused TLS handshake above all.
  static GrimoireException _ioFailure(Uri url, IOException e) {
    if (e is TlsException && '${e.message} ${e.osError?.message}'.contains('CERTIFICATE')) {
      return GrimoireException(
        "${url.host}'s security certificate isn't trusted on this device.",
        untrusted: true,
      );
    }
    return GrimoireException('Could not reach ${url.host}: a secure connection failed');
  }

  /// Whether a reverse proxy answered that the server behind it is down.
  /// Grimoire answers 502 too, when a site it asked (an add-on catalogue, say)
  /// didn't, but always as JSON; a proxy sends a web page.
  static bool _serverGone(http.BaseResponse response) =>
      (response.statusCode == 502 || response.statusCode == 504) &&
      !(response.headers['content-type'] ?? '').contains('json');

  /// The refresh token from a response's `Set-Cookie`, if it set one.
  ///
  /// package:http folds several `Set-Cookie` headers into one, comma-joined,
  /// and cookie dates contain commas too, so this matches the name directly.
  static String? _refreshCookie(http.Response response) {
    final header = response.headers['set-cookie'];
    if (header == null) return null;
    final match = RegExp('(?:^|[,;\\s])$refreshCookieName=([^;,\\s]*)').firstMatch(header);
    final value = match?.group(1);
    return value == null || value.isEmpty || value == '""' ? null : value;
  }

  static String _seg(String id) => Uri.encodeComponent(id);

  static Object? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw GrimoireException(
        'The server sent something other than JSON - is this a Grimoire server?',
        statusCode: response.statusCode,
        gone: _serverGone(response),
      );
    }
  }

  static Map<String, Object?> _decodeObject(http.Response response) {
    final body = _decode(response);
    if (body is Map<String, Object?>) return body;
    throw GrimoireException(
      'Unexpected response from ${response.request?.url.path}',
      statusCode: response.statusCode,
      gone: _serverGone(response),
    );
  }

  /// [json] without its null fields, so a body only says what it sets.
  static Map<String, Object?> _withoutNulls(Map<String, Object?> json) => {
    for (final e in json.entries)
      if (e.value != null) e.key: e.value,
  };

  static List<T> _list<T>(Object? body, T Function(Map<String, Object?>) parse) => [
    if (body is List)
      for (final item in body)
        if (item is Map<String, Object?>) parse(item),
  ];

  /// FastAPI's `detail`, a string or a list of validation errors.
  /// The server's `detail` when it is more than a message: an object a
  /// caller reads fields from, such as the inputs an importer still needs.
  static Map<String, Object?>? _errorDetail(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      final detail = body is Map ? body['detail'] : null;
      return detail is Map<String, Object?> ? detail : null;
    } on FormatException {
      return null;
    }
  }

  static String _errorMessage(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      final detail = body is Map ? body['detail'] : null;
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is Map && detail['message'] is String) return detail['message'] as String;
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        // Pydantic starts a validator's own words with "Value error, ".
        if (first is Map && first['msg'] is String) {
          return (first['msg'] as String).replaceFirst(RegExp(r'^Value error, '), '');
        }
      }
    } on FormatException {
      // Not JSON (a proxy's error page): fall through to the status line.
    }
    return response.reasonPhrase ?? 'HTTP ${response.statusCode}';
  }
}

/// A file fetched from the server, with the name it was sent under when the
/// server gave one (`Content-Disposition`).
class Download {
  const Download(this.bytes, {this.filename});

  factory Download._of(http.Response response) => Download(
    response.bodyBytes,
    filename: dispositionFilename(response.headers['content-disposition']),
  );

  final Uint8List bytes;
  final String? filename;
}

/// Part of a track's sound as it arrives: [length] bytes (when known) from
/// byte [offset] (null when the whole file came) of [total].
class AudioBytes {
  const AudioBytes(this.bytes, {this.length, this.total, this.offset, required this.contentType});

  final Stream<List<int>> bytes;
  final int? length;
  final int? total;
  final int? offset;
  final String contentType;
}

/// A file fetched from the server as it arrives, with the name it was sent
/// under and its size, when the server gave them.
class StreamedDownload {
  const StreamedDownload(this.bytes, {this.filename, this.length});

  final Stream<List<int>> bytes;
  final String? filename;
  final int? length;
}

/// The file name in a `Content-Disposition` header: the RFC 5987
/// `filename*=UTF-8''…` form when there is one, else the plain `filename=`.
String? dispositionFilename(String? header) {
  if (header == null) return null;
  final extended = RegExp(
    r"filename\*\s*=\s*([^']*)'[^']*'([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (extended != null) {
    try {
      final name = Uri.decodeComponent(extended.group(2)!.trim());
      if (name.isNotEmpty) return name;
    } on ArgumentError {
      // A malformed escape: fall back to the plain form.
    } on FormatException {
      // Likewise.
    }
  }
  final plain = RegExp(
    r'filename\s*=\s*("([^"]*)"|[^;]+)',
    caseSensitive: false,
  ).firstMatch(header);
  final name = (plain?.group(2) ?? plain?.group(1))?.trim();
  return name == null || name.isEmpty ? null : name;
}

/// Several files and form fields in one multipart request.
class _Parts {
  const _Parts(this.files, [this.fields = const []]);

  final List<({String field, Upload upload})> files;
  final List<({String name, String value})> fields;
}

/// A file to upload, sent as the multipart part `file`.
class Upload {
  const Upload(this.bytes, {required this.filename, required this.contentType});

  final List<int> bytes;
  final String filename;

  /// `image/png`, `image/jpeg`, `image/webp` or `image/gif` for pictures.
  final String contentType;
}

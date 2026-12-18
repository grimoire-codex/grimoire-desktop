import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'credentials.dart';
import 'errors.dart';
import 'generated/models.g.dart';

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
  }) : _http = httpClient ?? http.Client();

  /// The server's base URL, without `/api` (see `normalizeServerUrl`).
  final Uri baseUrl;

  /// Sent as `User-Agent`; Grimoire shows it in the user's list of sign-ins.
  final String? userAgent;

  /// Called whenever sign-in, refresh or sign-out changes the credentials, so
  /// the app can persist them. A failed refresh reports [Credentials.none].
  final void Function(Credentials credentials)? onCredentialsChanged;

  final Duration timeout;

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

  /// Creates the first admin on a new server and signs in as them.
  Future<LoginResponse> setup(String username, String password) =>
      _signIn('/api/auth/setup', SetupRequest(username: username, password: password).toJson());

  /// Uses an API key from now on, in place of any token pair.
  void useApiKey(String apiKey) => _setCredentials(Credentials(apiKey: apiKey.trim()));

  /// The signed-in user. Also the way to check that an API key works.
  Future<AuthMeResponse> me() async => AuthMeResponse.fromJson(await _json('GET', '/api/auth/me'));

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
  Future<List<SystemSummary>> systems({
    String? parentId,
    String sort = 'name',
    String order = 'asc',
    String? gameType,
  }) async {
    final body = await _jsonAny(
      'GET',
      '/api/systems',
      query: {'parent_id': parentId, 'sort': sort, 'order': order, 'game_type': gameType},
    );
    return _list(body, SystemSummary.fromJson);
  }

  Future<SystemDetail> system(String systemId) async =>
      SystemDetail.fromJson(await _json('GET', '/api/systems/${_seg(systemId)}'));

  /// One page of a system's books, optionally filtered.
  Future<SystemBooksPage> systemBooks(
    String systemId, {
    int limit = 100,
    int offset = 0,
    String? query,
    String? category,
    String? sort,
    String? order,
  }) async => SystemBooksPage.fromJson(
    await _json(
      'GET',
      '/api/systems/${_seg(systemId)}/books',
      query: {
        'limit': '$limit',
        'offset': '$offset',
        'q': query,
        'category': category,
        'sort': sort,
        'order': order,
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
  Future<Uint8List> pageImage(String bookId, int page, {int width = 1200}) =>
      _bytes('/api/books/${_seg(bookId)}/page/$page', query: {'width': '$width'});

  /// A book's cover thumbnail. [version] busts caches after a cover change.
  Future<Uint8List> bookThumbnail(String bookId, {String? version}) =>
      _bytes('/api/books/${_seg(bookId)}/thumbnail', query: {'v': version});

  /// A system's own cover art; 404 when it has none (fall back to `coverBookId`).
  Future<Uint8List> systemCover(String systemId, {String? version}) =>
      _bytes('/api/systems/${_seg(systemId)}/cover', query: {'v': version});

  // ----------------------------------------------------------- transport

  /// [path] resolved against [baseUrl], keeping any sub-path the server sits under.
  Uri resolve(String path, [Map<String, String?>? query]) {
    final params = <String, String>{
      for (final e in (query ?? const <String, String?>{}).entries)
        if (e.value != null) e.key: e.value!,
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
    Map<String, String?>? query,
    Object? body,
    bool auth = true,
  }) async => _decodeObject(await _send(method, path, query: query, body: body, auth: auth));

  Future<Object?> _jsonAny(String method, String path, {Map<String, String?>? query}) async {
    final response = await _send(method, path, query: query);
    return _decode(response);
  }

  Future<Uint8List> _bytes(String path, {Map<String, String?>? query}) async =>
      (await _send('GET', path, query: query, accept: 'image/*,*/*')).bodyBytes;

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, String?>? query,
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
    throw GrimoireException(_errorMessage(response), statusCode: response.statusCode);
  }

  Future<http.Response> _once(
    String method,
    Uri url,
    Object? body,
    bool auth,
    String accept,
    Map<String, String>? extraHeaders,
  ) async {
    final request = http.Request(method, url)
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
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final streamed = await _http.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw GrimoireException('${url.host} did not answer in time');
    } on http.ClientException catch (e) {
      throw GrimoireException('Could not reach ${url.host}: ${e.message}');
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
      if (e.isNetwork) rethrow; // offline is not signed out
      _setCredentials(Credentials.none);
      return false;
    }
  }

  void _setCredentials(Credentials next) {
    if (next == _credentials) return;
    _credentials = next;
    onCredentialsChanged?.call(next);
  }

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
      );
    }
  }

  static Map<String, Object?> _decodeObject(http.Response response) {
    final body = _decode(response);
    if (body is Map<String, Object?>) return body;
    throw GrimoireException(
      'Unexpected response from ${response.request?.url.path}',
      statusCode: response.statusCode,
    );
  }

  static List<T> _list<T>(Object? body, T Function(Map<String, Object?>) parse) => [
    if (body is List)
      for (final item in body)
        if (item is Map<String, Object?>) parse(item),
  ];

  /// FastAPI's `detail`, a string or a list of validation errors.
  static String _errorMessage(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      final detail = body is Map ? body['detail'] : null;
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] is String) return first['msg'] as String;
      }
    } on FormatException {
      // Not JSON (a proxy's error page): fall through to the status line.
    }
    return response.reasonPhrase ?? 'HTTP ${response.statusCode}';
  }
}

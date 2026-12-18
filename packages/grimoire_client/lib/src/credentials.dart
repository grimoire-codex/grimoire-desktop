/// How a client authenticates to one Grimoire server as one user.
///
/// Either a JWT pair or an API key. The JWT pair is the access token plus the
/// value of the `grimoire_refresh` cookie the server sets on sign-in: the
/// server never puts the refresh token in a response body, so the client reads
/// it from `Set-Cookie` and sends it back by hand when it refreshes.
class Credentials {
  const Credentials({this.accessToken, this.refreshToken, this.apiKey});

  /// No credentials: only the endpoints that need no sign-in will work.
  static const none = Credentials();

  final String? accessToken;
  final String? refreshToken;
  final String? apiKey;

  bool get usesApiKey => apiKey != null && apiKey!.isNotEmpty;

  bool get isSignedIn => usesApiKey || (accessToken != null && accessToken!.isNotEmpty);

  bool get canRefresh => !usesApiKey && refreshToken != null && refreshToken!.isNotEmpty;

  factory Credentials.fromJson(Map<String, Object?> json) => Credentials(
    accessToken: json['access_token'] as String?,
    refreshToken: json['refresh_token'] as String?,
    apiKey: json['api_key'] as String?,
  );

  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'api_key': apiKey,
  };

  @override
  bool operator ==(Object other) =>
      other is Credentials &&
      other.accessToken == accessToken &&
      other.refreshToken == refreshToken &&
      other.apiKey == apiKey;

  @override
  int get hashCode => Object.hash(accessToken, refreshToken, apiKey);
}

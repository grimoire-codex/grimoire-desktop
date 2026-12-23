import 'package:grimoire_client/grimoire_client.dart';

/// Where a library comes from.
enum SourceKind {
  /// A Grimoire server someone runs: the user's own, a friend's, their GM's.
  remote,

  /// The Grimoire server this app runs itself, over a folder on this machine.
  local,
}

/// One library in the library switcher: a Grimoire server and how we sign in to it.
///
/// Sources are kept apart, Audiobookshelf-style: each has its own session and
/// its own books, and nothing is merged across them.
class Source {
  const Source({
    required this.id,
    required this.name,
    required this.kind,
    required this.baseUrl,
    this.credentials = Credentials.none,
    this.username,
    this.guest = false,
    this.guestCampaign,
  });

  final String id;
  final String name;
  final SourceKind kind;

  /// A server's base URL, already normalised (no trailing slash, no `/api`),
  /// or a local library's folder as a `file:` URI.
  final Uri baseUrl;

  /// Kept in the Keychain, never in preferences.
  final Credentials credentials;

  /// Who we last signed in as, to prefill the sign-in form. For a guest, the
  /// nickname their GM gave them.
  final String? username;

  /// Signed in with a campaign guest's invite code: the app shows only
  /// campaigns and characters, and signing in again asks for a code.
  final bool guest;

  /// The campaign a guest's code was for.
  final String? guestCampaign;

  /// A local library needs no sign-in.
  bool get isSignedIn => kind == SourceKind.local || credentials.isSignedIn;

  /// A change of [guest] says whose campaign too: [guestCampaign] goes with it.
  Source copyWith({
    String? name,
    Credentials? credentials,
    String? username,
    bool? guest,
    String? guestCampaign,
  }) => Source(
    id: id,
    name: name ?? this.name,
    kind: kind,
    baseUrl: baseUrl,
    credentials: credentials ?? this.credentials,
    username: username ?? this.username,
    guest: guest ?? this.guest,
    guestCampaign: guest == null ? this.guestCampaign : guestCampaign,
  );

  /// The non-secret part, for preferences. Credentials are stored separately.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'base_url': baseUrl.toString(),
    'username': username,
    if (guest) 'guest': true,
    'guest_campaign': ?guestCampaign,
  };

  static Source? fromJson(Object? json, {Credentials credentials = Credentials.none}) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final url = json['base_url'];
    if (id is! String || name is! String || url is! String) return null;
    final base = Uri.tryParse(url);
    if (base == null) return null;
    return Source(
      id: id,
      name: name,
      kind: SourceKind.values.asNameMap()[json['kind']] ?? SourceKind.remote,
      baseUrl: base,
      credentials: credentials,
      username: json['username'] is String ? json['username'] as String : null,
      guest: json['guest'] == true,
      guestCampaign: json['guest_campaign'] is String ? json['guest_campaign'] as String : null,
    );
  }
}

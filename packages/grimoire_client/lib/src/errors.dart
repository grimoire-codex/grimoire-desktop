/// A request to a Grimoire server that did not succeed.
class GrimoireException implements Exception {
  const GrimoireException(this.message, {this.statusCode, this.detail});

  /// What went wrong, from the server's `detail` when it sent one.
  final String message;

  /// The HTTP status, or null when the server could not be reached at all.
  final int? statusCode;

  /// The server's `detail` when it sent an object rather than a message.
  final Map<String, Object?>? detail;

  /// The server could not be reached (no connection, DNS, timeout, TLS).
  bool get isNetwork => statusCode == null;

  /// The credentials are missing, expired or revoked: sign in again.
  bool get isUnauthorized => statusCode == 401;

  bool get isForbidden => statusCode == 403;

  bool get isNotFound => statusCode == 404;

  @override
  String toString() => statusCode == null
      ? 'GrimoireException: $message'
      : 'GrimoireException($statusCode): $message';
}

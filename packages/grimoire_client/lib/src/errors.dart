/// A request to a Grimoire server that did not succeed.
class GrimoireException implements Exception {
  const GrimoireException(
    this.message, {
    this.statusCode,
    this.detail,
    this.retryAfter,
    this.untrusted = false,
    this.gone = false,
  });

  /// What went wrong, from the server's `detail` when it sent one.
  final String message;

  /// The HTTP status, or null when the server could not be reached at all.
  final int? statusCode;

  /// The server's `detail` when it sent an object rather than a message.
  final Map<String, Object?>? detail;

  /// The server's `Retry-After`, as sent.
  final String? retryAfter;

  /// Something answered on `https`, with a certificate this device doesn't
  /// trust. Never a reason to try plain `http`: it may not be the server.
  final bool untrusted;

  /// A reverse proxy answered that the server behind it is down.
  final bool gone;

  /// Nothing came from the server itself: it, or the way to it, is down.
  bool get isUnreachable => isNetwork || gone;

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

/// The wait before asking a busy server again: the longer of its `Retry-After`
/// (seconds, capped so a bad header can't stall the reader) and [backoff].
Duration busyRetryDelay(String? retryAfter, Duration backoff) {
  final seconds = int.tryParse(retryAfter?.trim() ?? '');
  if (seconds == null) return backoff;
  final asked = Duration(seconds: seconds.clamp(0, 30));
  return asked > backoff ? asked : backoff;
}

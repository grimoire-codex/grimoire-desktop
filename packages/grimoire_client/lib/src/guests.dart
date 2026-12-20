/// Campaign guests: code-only accounts a GM makes so someone without an
/// account can join one campaign. Mirrors the web's `GuestPanel.tsx` and the
/// invite-code half of `LoginView.tsx`.
library;

import 'generated/models.g.dart';
import 'server_url.dart';

/// The role the server gives a guest account.
const guestRole = 'guest';

/// A league's guest: the wargaming side, which the desktop app doesn't have yet.
const wargameGuestScope = 'wargame';

/// What someone pasted to join as a guest: the code, and the server when they
/// pasted the whole invite link.
typedef GuestInvite = ({Uri? server, String code});

/// Reads an invite code, or an invite link (`https://host/guest?code=…`, the
/// one the GM's message carries), from what was typed or pasted. Null when
/// there is no code in it.
///
/// Codes are case-blind and the server upper-cases them; spaces and dashes a
/// person adds to read one out are dropped.
GuestInvite? parseGuestInvite(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final query = text.indexOf('?');
  Uri? uri;
  if (text.contains('://')) {
    uri = Uri.tryParse(text);
  } else if (query > 0) {
    // A link pasted without its scheme: the address part gets one the way a
    // typed server address does.
    try {
      final base = normalizeServerUrl(text.substring(0, query));
      uri = Uri.tryParse('$base?${text.substring(query + 1)}');
    } on FormatException {
      uri = null;
    }
  }
  if (uri != null) {
    final code = cleanGuestCode(uri.queryParameters['code'] ?? '');
    if (code.isEmpty) return null;
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.endsWith('/guest')) path = path.substring(0, path.length - '/guest'.length);
    Uri? server;
    try {
      server = normalizeServerUrl(uri.replace(path: path, query: '').toString());
    } on FormatException {
      server = null;
    }
    return (server: server, code: code);
  }
  final code = cleanGuestCode(text);
  return code.isEmpty ? null : (server: null, code: code);
}

/// [code] as the server compares it: upper case, without spaces or dashes.
String cleanGuestCode(String code) => code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// Whether [input] holds an invite link (not just a code or a server address).
bool isGuestInviteLink(String input) {
  final invite = parseGuestInvite(input);
  return invite != null && invite.server != null;
}

/// The name a guest goes by: the nickname their GM gave them.
String guestName(GuestOut guest) {
  final name = (guest.nickname ?? '').trim();
  return name.isEmpty ? 'Guest' : name;
}

/// [guests] in the order the list shows them: by name, then code.
List<GuestOut> sortedGuests(List<GuestOut> guests) => [...guests]
  ..sort((a, b) {
    final byName = guestName(a).toLowerCase().compareTo(guestName(b).toLowerCase());
    return byName != 0 ? byName : (a.guestCode ?? '').compareTo(b.guestCode ?? '');
  });

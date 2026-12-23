import 'dart:io';

/// Whether [url] is somewhere on the home network, going by its address: a
/// private IP address, a bare name, or a name only a home router gives out.
bool onHomeNetwork(Uri url) {
  final ip = InternetAddress.tryParse(url.host);
  if (ip == null) {
    final host = url.host.toLowerCase();
    return !host.contains('.') ||
        const [
          '.local',
          '.lan',
          '.home',
          '.internal',
          '.localdomain',
          '.home.arpa',
        ].any(host.endsWith);
  }
  if (ip.isLoopback || ip.isLinkLocal) return true;
  final b = ip.rawAddress;
  if (ip.type == InternetAddressType.IPv6) return b[0] & 0xfe == 0xfc;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] & 0xf0 == 16) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 100 && b[1] & 0xc0 == 64); // Tailscale and the like
}

/// Turns what a person types into a server field into a base URL.
///
/// Adds `https://` when no scheme is given (`http://` for localhost and
/// loopback addresses, which rarely have certificates), and drops trailing
/// slashes and a pasted `/api` suffix. Throws [FormatException] for input that
/// isn't a usable http(s) URL.
Uri normalizeServerUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) throw const FormatException('Enter a server address');
  if (!text.contains('://')) {
    final host = text.split(RegExp(r'[:/]')).first.toLowerCase();
    final local = host == 'localhost' || host == '127.0.0.1' || text.startsWith('[::1]');
    text = '${local ? 'http' : 'https'}://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
    throw FormatException('Not a server address: $input');
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw FormatException('Use an http:// or https:// address: $input');
  }
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path.endsWith('/api')) path = path.substring(0, path.length - 4);
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: path);
}

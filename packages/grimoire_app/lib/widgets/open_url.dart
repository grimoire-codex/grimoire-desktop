import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hands [url] to the app the system picks for it: a browser, or Calendar for
/// a `webcal:` link. False when nothing would take it.
typedef OpenUrl = Future<bool> Function(Uri url);

/// Whether [url] is a kind of link the app opens: a web page, a calendar or a
/// letter to write. Links come from servers and add-ons, and the system would
/// as happily open a file or start a program.
bool canOpenUrl(Uri url) => switch (url.scheme) {
  'http' || 'https' || 'webcal' => url.host.isNotEmpty,
  'mailto' => true,
  _ => false,
};

Future<bool> openUrl(Uri url) async =>
    canOpenUrl(url) && await launchUrl(url, mode: LaunchMode.externalApplication);

/// How screens open a link outside the app. Tests swap in one that records it.
final openUrlProvider = Provider<OpenUrl>((ref) => openUrl);

/// Opens a link as it is written, with [open]. False when it isn't one the app
/// opens, or nothing took it.
Future<bool> openLink(OpenUrl open, String? link) async {
  final url = Uri.tryParse(link?.trim() ?? '');
  return url != null && canOpenUrl(url) && await open(url);
}

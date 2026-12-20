import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hands [url] to the app the system picks for it: a browser, or Calendar for
/// a `webcal:` link. False when nothing would take it.
typedef OpenUrl = Future<bool> Function(Uri url);

Future<bool> openUrl(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// How screens open a link outside the app. Tests swap in one that records it.
final openUrlProvider = Provider<OpenUrl>((ref) => openUrl);

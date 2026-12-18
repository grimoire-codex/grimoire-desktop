/// A Dart client for the Grimoire REST API.
///
/// Shared by the Grimoire desktop app and, once it moves over, the mobile app.
/// Models are generated from Grimoire's OpenAPI schema (`tool/generate_models.py`).
library;

export 'src/client.dart' show GrimoireClient, refreshCookieName;
export 'src/credentials.dart';
export 'src/errors.dart';
export 'src/generated/models.g.dart';
export 'src/server_url.dart';

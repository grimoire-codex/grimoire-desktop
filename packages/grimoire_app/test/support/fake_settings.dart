import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart' show pinKey;
import 'package:http/http.dart' as http;

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(String detail, [int status = 400]) => _json({'detail': detail}, status);

/// A 1x1 transparent PNG, the button icon the fake serves.
final iconPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

const _signingAlgs = {'RS256', 'RS384', 'RS512', 'ES256', 'ES384', 'ES512', 'PS256', 'PS384'};
const _hex = r'^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$';

/// The server's settings as an admin changes them (`/api/settings`), its
/// folder restrictions, the library's folders, and the single sign-on
/// helpers, with the server's own refusals.
class FakeSettings {
  /// Every setting by its JSON name, as `GET /api/settings` gives them.
  final values = <String, Object?>{
    'password_auth_enabled': true,
    'guest_access_enabled': false,
    'custom_login_message_enabled': false,
    'custom_login_message': '',
    'restricted_categories': <String, Object?>{},
    'oidc_enabled': false,
    'oidc_configured': false,
    'oidc_issuer_url': '',
    'oidc_token_issuer': '',
    'oidc_authorization_endpoint': '',
    'oidc_token_endpoint': '',
    'oidc_userinfo_endpoint': '',
    'oidc_jwks_uri': '',
    'oidc_end_session_endpoint': '',
    'oidc_client_id': '',
    'oidc_signing_alg': 'RS256',
    'oidc_button_text': 'Sign in with SSO',
    'oidc_button_bg_color': '',
    'oidc_button_text_color': '',
    'oidc_button_border_color': '',
    'oidc_button_radius': '',
    'oidc_button_icon_url': '',
    'oidc_groups_claim': '',
    'oidc_admin_group': '',
    'oidc_gm_group': '',
    'oidc_player_group': '',
    'oidc_permissions_claim': '',
    'oidc_match_by': 'none',
    'oidc_auto_launch': false,
    'oidc_auto_register': false,
    'oidc_redirect_uri': 'https://grimoire.example/api/auth/openid/callback',
    'rescan_schedule_enabled': false,
    'rescan_schedule_interval': 'daily',
    'rescan_schedule_hour': 2,
    'rescan_schedule_minute': 0,
    'rescan_schedule_weekday': 0,
    'cleanup_on_rescan': false,
    'library_watch_enabled': true,
    'library_watch_mode': 'auto',
    'library_watch_state': {'state': 'watching', 'detail': ''},
    'library_watch_poll_interval': 120,
    'disable_folder_category_inference': false,
    'book_folder_media_in_galleries': false,
    'hide_library': false,
    'hide_armory': false,
    'hide_maps': false,
    'hide_tokens': false,
    'hide_audio': false,
    'hide_models': false,
    'hide_campaigns': false,
    'hide_armies': false,
    'hide_leagues': false,
    'sidebar_stats': ['game_systems', 'books', 'maps'],
    'oidc_client_secret_set': false,
    'oidc_client_secret_length': 0,
  };

  /// `/api/settings/ui`'s overrides, where the upload limits live.
  Map<String, Object?> ui = {};

  /// Folder restrictions by path: their level, and how many books each covers.
  final rules = <String, ({String level, int books})>{};

  /// The library's folders, each with its subfolders' names.
  final folders = <String, List<String>>{
    '': ['armory', 'books', 'maps'],
    'books': ['Alien RPG', 'Mothership'],
    'books/Mothership': ['Core', 'GM Only'],
    'books/Alien RPG': [],
    'books/Mothership/Core': [],
    'books/Mothership/GM Only': [],
    'armory': [],
    'maps': ['Dungeons'],
    'maps/Dungeons': [],
  };

  /// Folders whose listing the server cut short.
  final truncated = <String>{};

  /// The settings an environment variable pins.
  final pinned = <String>{};

  /// What the discovery document at each issuer says.
  final discovery = <String, Map<String, Object?>>{
    'https://idp.example/realms/main': {
      'issuer': 'https://idp.example/realms/main',
      'authorization_endpoint': 'https://idp.example/auth',
      'token_endpoint': 'https://idp.example/token',
      'userinfo_endpoint': 'https://idp.example/userinfo',
      'jwks_uri': 'https://idp.example/certs',
      'end_session_endpoint': 'https://idp.example/logout',
      'id_token_signing_alg_values_supported': ['RS256'],
    },
  };

  /// Changes whose answer is slow to come back (by their body), as over a
  /// network: the server has made the change, but the answer arrives late.
  bool Function(Map<String, Object?> body)? slowAnswer;

  /// What the watcher will be found doing when the settings are next read.
  String? watchStateAfter;

  /// Sign-in links the link actions report.
  int links = 3;
  var _iconVersion = 0;

  Map<String, Object?> _out() => {
    ...values,
    'oidc_configured':
        values['oidc_enabled'] == true &&
        '${values['oidc_issuer_url']}'.isNotEmpty &&
        '${values['oidc_client_id']}'.isNotEmpty &&
        values['oidc_client_secret_set'] == true,
    for (final k in [...values.keys, 'oidc_button_icon', 'oidc_client_secret'])
      pinKey(k): pinned.contains(k),
  };

  bool _configured() => _out()['oidc_configured'] == true;

  bool _signInPossible() => values['password_auth_enabled'] == true || _configured();

  /// Answers [r] when it is one of these routes; [byKey] says the request
  /// came with an API key, which sign-in settings refuse.
  http.Response? handle(http.Request r, {required bool byKey}) {
    final path = r.url.path;
    if (path == '/api/settings' && r.method == 'GET') {
      if (watchStateAfter case final state?) {
        values['library_watch_state'] = {'state': state, 'detail': ''};
        watchStateAfter = null;
      }
      return _json(_out());
    }
    if (path == '/api/settings' && r.method == 'PATCH') {
      return _patch(jsonDecode(r.body) as Map<String, Object?>, byKey: byKey);
    }
    if (path == '/api/settings/folder-access') return _folderAccess(r);
    if (path == '/api/files/browse') return _browse(r.url.queryParameters['path'] ?? '');
    if (path == '/api/settings/oidc-button-icon') {
      if (byKey) return _refused('Not available with an API key', 403);
      if (pinned.contains('oidc_button_icon')) return _refused('The icon is pinned');
      if (r.method == 'POST') {
        _iconVersion++;
        values['oidc_button_icon_url'] = '/api/auth/openid/button-icon?v=$_iconVersion';
      } else {
        values['oidc_button_icon_url'] = '';
      }
      return _json(_out());
    }
    if (path == '/api/auth/openid/button-icon') {
      return http.Response.bytes(iconPng, 200, headers: {'content-type': 'image/png'});
    }
    if (path == '/api/auth/openid/discover') {
      if (byKey) return _refused('Not available with an API key', 403);
      final issuer = '${(jsonDecode(r.body) as Map)['issuer_url'] ?? ''}'.trim();
      final doc = discovery[issuer.replaceFirst(RegExp(r'/$'), '')];
      if (doc == null) {
        return _refused('That issuer URL did not return a valid discovery document.', 502);
      }
      return _json(doc);
    }
    if (path == '/api/auth/openid/keep-links' || path == '/api/auth/openid/forget-links') {
      if (byKey) return _refused('Not available with an API key', 403);
      return _json({'links': links});
    }
    return null;
  }

  http.Response _patch(Map<String, Object?> body, {required bool byKey}) {
    final signIn = body.keys.any(
      (k) =>
          k.startsWith('oidc_') ||
          const {
            'password_auth_enabled',
            'guest_access_enabled',
            'custom_login_message_enabled',
            'custom_login_message',
          }.contains(k),
    );
    if (signIn && byKey) return _refused('Sign-in settings need a signed-in session', 403);
    final couldSignIn = _signInPossible();
    final before = {...values};
    final uiBefore = {...ui};
    http.Response? refuse(String detail) {
      values
        ..clear()
        ..addAll(before);
      ui
        ..clear()
        ..addAll(uiBefore);
      return _refused(detail);
    }

    for (final MapEntry(:key, :value) in body.entries) {
      if (value == null) continue;
      if (pinned.contains(key)) return refuse('$key is locked by an environment variable')!;
      switch (key) {
        case 'restricted_categories':
          final map = (value as Map).cast<String, Object?>();
          for (final MapEntry(key: c, value: level) in map.entries) {
            if (c == 'core' || c == 'character-sheet') {
              return refuse("the '$c' category cannot be restricted")!;
            }
            if (level != 'gm' && level != 'admin' && level != 'open') {
              return refuse("invalid access level for '$c': '$level'")!;
            }
          }
          values[key] = {
            for (final e in map.entries)
              if (e.value != 'open') e.key: e.value,
          };
        case 'campaign_uploads_disabled':
          ui[key] = value;
        case 'campaign_upload_max_file_mb' || 'campaign_upload_max_total_mb':
          ui[key] = (value as int) < 0 ? 0 : value;
        case 'oidc_client_secret':
          final secret = value as String;
          if (secret == '__CLEAR__') {
            values['oidc_client_secret_set'] = false;
            values['oidc_client_secret_length'] = 0;
          } else if (secret.isNotEmpty) {
            values['oidc_client_secret_set'] = true;
            values['oidc_client_secret_length'] = secret.length;
          }
        case 'oidc_signing_alg' when !_signingAlgs.contains(value):
          return refuse('Unsupported signing algorithm')!;
        case 'oidc_button_bg_color' || 'oidc_button_text_color' || 'oidc_button_border_color'
            when '$value'.isNotEmpty && !RegExp(_hex).hasMatch('$value'):
          return refuse('$key must be a hex color')!;
        case 'rescan_schedule_interval' when !const {'hourly', 'daily', 'weekly'}.contains(value):
          return refuse('interval must be one of: hourly, daily, weekly')!;
        case 'rescan_schedule_hour':
          values[key] = (value as int).clamp(0, 23);
        case 'rescan_schedule_minute':
          values[key] = (value as int).clamp(0, 59);
        case 'rescan_schedule_weekday':
          values[key] = (value as int).clamp(0, 6);
        case 'library_watch_enabled' || 'library_watch_mode':
          values[key] = value;
          // What the watcher reports a moment after the change.
          watchStateAfter = values['library_watch_enabled'] != true
              ? 'off'
              : values['library_watch_mode'] == 'poll'
              ? 'polling'
              : 'watching';
        case final String hide when hide.startsWith('hide_'):
          // The sidebar reads these from the UI settings.
          values[key] = value;
          ui[key] = value;
        case 'sidebar_stats':
          final layout = (value as List).cast<String>();
          if (layout.length > 10) return refuse('At most 10 stats.')!;
          values[key] = layout;
        case 'custom_login_message':
          // The server keeps only its allowed tags; a script goes whole.
          values[key] = '$value'.replaceAll(RegExp(r'<script>.*?</script>'), '');
        default:
          if (!values.containsKey(key)) return refuse('Unknown setting $key')!;
          values[key] = value is String ? value.trim() : value;
      }
    }
    if (signIn && couldSignIn && !_signInPossible()) {
      return refuse(
        body['password_auth_enabled'] == false
            ? 'Set up single sign-on (OIDC) before turning off password sign-in - otherwise no '
                  'one could sign in.'
            : 'Turn password sign-in back on before turning off single sign-on - otherwise no '
                  'one could sign in.',
      )!;
    }
    return _json(_out());
  }

  http.Response _folderAccess(http.Request r) {
    List<Map<String, Object?>> out() => [
      for (final p in rules.keys.toList()..sort())
        {
          'path': p,
          'level': rules[p]!.level,
          'exists': folders.containsKey(p),
          'books': rules[p]!.books,
        },
    ];
    switch (r.method) {
      case 'GET':
        return _json({'rules': out()});
      case 'PUT':
        final body = jsonDecode(r.body) as Map<String, Object?>;
        final path = '${body['path']}'.trim();
        final parts = path.split('/');
        if (parts.length < 2 || !{'books', 'armory', 'armoury'}.contains(parts.first)) {
          return _refused('Folder restrictions apply to folders inside books/ or armory/.');
        }
        if (!folders.containsKey(path)) return _refused('That folder does not exist.', 404);
        rules[path] = (level: '${body['level']}', books: rules[path]?.books ?? 2);
        return _json(out().firstWhere((x) => x['path'] == path));
      default:
        final path = r.url.queryParameters['path'] ?? '';
        if (rules.remove(path) == null) {
          return _refused('That folder has no access restriction.', 404);
        }
        return _json({'status': 'ok'});
    }
  }

  http.Response _browse(String path) {
    final kids = folders[path];
    if (kids == null) return _refused('Not found', 404);
    return _json({
      'path': path,
      'writable': true,
      'entries': [
        for (final k in kids) {'name': k, 'path': path.isEmpty ? k : '$path/$k', 'is_dir': true},
        {
          'name': 'loose.pdf',
          'path': path.isEmpty ? 'loose.pdf' : '$path/loose.pdf',
          'is_dir': false,
        },
      ],
      'total': kids.length + 1,
      'truncated': truncated.contains(path),
    });
  }
}

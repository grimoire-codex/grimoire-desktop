import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/app/app.dart';
import 'package:grimoire_desktop/campaigns/time_zone.dart';
import 'package:grimoire_desktop/characters/import/import_dialog.dart';
import 'package:grimoire_desktop/local/local_providers.dart';
import 'package:grimoire_desktop/local/pdf_reader.dart';
import 'package:grimoire_desktop/sources/client_providers.dart';
import 'package:grimoire_desktop/sources/source.dart';
import 'package:grimoire_desktop/sources/source_store.dart';
import 'package:grimoire_desktop/sources/sources_controller.dart';
import 'package:grimoire_desktop/widgets/open_url.dart';
import 'package:grimoire_desktop/widgets/pick_image.dart';
import 'package:grimoire_desktop/widgets/save_file.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Sources kept in memory instead of preferences and the Keychain.
class MemorySourceStore implements SourceStore {
  MemorySourceStore([List<Source> sources = const [], this.activeId])
    : sources = [...sources],
      credentials = {for (final s in sources) s.id: s.credentials};

  List<Source> sources;
  String? activeId;
  final Map<String, Credentials> credentials;

  @override
  Future<SavedSources> load() async => SavedSources([
    for (final s in sources) s.copyWith(credentials: credentials[s.id] ?? Credentials.none),
  ], activeId);

  @override
  Future<void> saveList(List<Source> list, String? active) async {
    sources = [...list];
    activeId = active;
  }

  @override
  Future<void> saveCredentials(String sourceId, Credentials c) async => credentials[sourceId] = c;

  @override
  Future<void> deleteCredentials(String sourceId) async => credentials.remove(sourceId);
}

/// A Grimoire server answering from fixed data, one per host.
class FakeGrimoire {
  FakeGrimoire({
    this.initialized = true,
    this.passwordAuth = true,
    this.systems = const [],
    this.books = const [],
    this.pageCount = 3,
  });

  bool initialized;
  bool passwordAuth;

  /// Character details by id, and installed sheets (SchemaDetail JSON) by id.
  final characters = <String, Map<String, Object?>>{};
  final sheets = <String, Map<String, Object?>>{};
  final characterPuts = <Map<String, Object?>>[];

  /// Campaigns (CampaignOut JSON). A `has_gm` key decides what a character
  /// placed there reports as `campaign_has_gm`.
  final campaigns = <Map<String, Object?>>[];

  /// Who `/api/auth/me` says is signed in.
  Map<String, Object?> me = {
    'id': 'u1',
    'username': 'gm',
    'role': 'admin',
    'campaign_access': true,
  };

  /// The users a GM can invite (EligibleMemberOut JSON, `already_invited` kept up to date).
  final eligible = <Map<String, Object?>>[];

  /// Every campaign write, as `METHOD path`, with its JSON body when it has one.
  final campaignWrites = <(String, Object?)>[];

  /// Schedules by campaign id (ScheduleOut JSON). A saved one lists its next
  /// four dates counted from [scheduleToday].
  final schedules = <String, Map<String, Object?>>{};
  DateTime scheduleToday = DateTime(2027, 1, 1);

  /// Availability answers: campaign id -> date -> user id -> status.
  final answers = <String, Map<String, Map<String, String>>>{};

  /// Called-off session dates by campaign id.
  final cancelled = <String, Set<String>>{};

  /// Calendar subscriptions: whether BASE_URL is set, and the user's feed token.
  bool calendarBaseUrl = true;
  String? calendarToken;

  /// The importer listing (ImporterListResponse JSON).
  Map<String, Object?> importers = {'importers': <Object?>[], 'available': <Object?>[]};

  /// Answers `POST /api/characters/import/external`; by default it makes a
  /// character named after the file or link.
  http.Response Function(Map<String, Object?> body)? onExternalImport;

  /// Every import body sent, Grimoire's own and external.
  final imports = <Map<String, Object?>>[];

  /// Catalog entries (CatalogEntry JSON) by content type, for every sheet.
  final catalog = <String, List<Map<String, Object?>>>{};
  List<Map<String, Object?>> systems;
  List<Map<String, Object?>> books;
  int pageCount;
  final requests = <http.Request>[];

  /// Access tokens this server accepts.
  final validTokens = <String>{'token-1'};

  static http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  /// The catalog as the server serves it: search on the name, `filter[x]`
  /// matching data values case-insensitively, pages of `page_size`, and a
  /// `level` facet when entries carry one.
  http.Response? _content(http.Request r) {
    final path = r.url.path;
    final browse = RegExp(r'^/api/content/([^/]+)/([^/]+)$').firstMatch(path);
    if (browse == null || browse.group(2) == 'types') return null;
    final q = r.url.queryParameters;
    if (browse.group(2) == 'resolve') {
      final all = catalog.values.expand((e) => e);
      return json({
        'entries': {
          for (final id in (q['ids'] ?? '').split(',').where((s) => s.isNotEmpty))
            id:
                all.where((e) => e['entry_id'] == id).firstOrNull ??
                {'entry_id': id, 'name': id, 'missing': true},
        },
      });
    }
    var entries = [...?catalog[browse.group(2)]];
    final search = (q['search'] ?? '').toLowerCase();
    if (search.isNotEmpty) {
      entries = [
        for (final e in entries)
          if ('${e['name']}'.toLowerCase().contains(search)) e,
      ];
    }
    final facetLevels = <String, int>{};
    for (final e in entries) {
      final level = (e['data'] as Map?)?['level'];
      if (level != null) facetLevels['$level'] = (facetLevels['$level'] ?? 0) + 1;
    }
    for (final MapEntry(:key, :value) in q.entries) {
      if (!key.startsWith('filter[')) continue;
      final field = key.substring(7, key.length - 1);
      entries = [
        for (final e in entries)
          if ('${(e['data'] as Map?)?[field]}'.toLowerCase() == value.toLowerCase()) e,
      ];
    }
    final size = int.tryParse(q['page_size'] ?? '') ?? 50;
    final page = int.tryParse(q['page'] ?? '') ?? 1;
    return json({
      'entries': entries.skip((page - 1) * size).take(size).toList(),
      'total': entries.length,
      'page': page,
      'page_size': size,
      'filters_available': {
        if (facetLevels.isNotEmpty)
          'level': [
            for (final MapEntry(:key, :value) in facetLevels.entries)
              {'value': int.parse(key), 'count': value},
          ],
      },
    });
  }

  http.Response? _characters(http.Request r) {
    final path = r.url.path;
    if (path == '/api/characters/schemas') {
      return json({
        'schemas': [
          for (final s in sheets.values)
            {
              'id': s['schema_id'],
              'schema_id': s['schema_id'],
              'name': s['name'],
              'system': s['system'],
            },
        ],
      });
    }
    final sheet = RegExp(r'^/api/characters/schemas/([^/]+)$').firstMatch(path);
    if (sheet != null) {
      final found = sheets[sheet.group(1)];
      return found == null ? json({'detail': 'Not found'}, 404) : json(found);
    }
    if (path == '/api/characters/importers') return json(importers);
    final importer = RegExp(r'^/api/(?:characters/importers|addons)/([^/]+)(/install)?$')
        .firstMatch(path);
    if (importer != null) {
      final id = importer.group(1)!;
      final available = (importers['available'] as List).cast<Map<String, Object?>>();
      final installed = (importers['importers'] as List).cast<Map<String, Object?>>();
      if (r.method == 'DELETE') {
        installed.removeWhere((i) => i['id'] == id);
        return json({'deleted': true, 'id': id});
      }
      final offer = available.where((a) => a['id'] == id).firstOrNull;
      available.remove(offer);
      final existing = installed.where((i) => i['id'] == id).firstOrNull;
      if (existing != null) {
        existing['version'] = existing['available_version'];
        existing['available_version'] = '';
      } else {
        installed.add({
          'id': id,
          'name': offer?['name'] ?? id,
          'sheet': offer?['sheet'] ?? '',
          'version': offer?['version'] ?? '',
          'scope': path.startsWith('/api/addons') ? 'server' : 'user',
          'accepts_files': true,
        });
      }
      return json({'id': id, 'name': offer?['name'] ?? id, 'version': '1'});
    }
    if (path == '/api/characters/import' || path == '/api/characters/import/external') {
      final body = jsonDecode(r.body) as Map<String, Object?>;
      imports.add(body);
      if (path.endsWith('external') && onExternalImport != null) return onExternalImport!(body);
      final payload = body['payload'] as Map<String, Object?>?;
      final id = 'imp${characters.length + 1}';
      characters[id] = {
        'id': id,
        'name': payload?['name'] ?? body['filename'] ?? body['url'] ?? 'Imported',
        'schema_ref': payload?['schema_id'] ?? 'sheet',
        'data': <String, Object?>{},
        'editable': true,
        'owned': true,
        'status': 'active',
      };
      return json(characters[id]!);
    }
    final transfer = RegExp(r'^/api/characters/([^/]+)/transfer$').firstMatch(path);
    if (transfer != null) {
      final c = characters[transfer.group(1)]!;
      final to = (jsonDecode(r.body) as Map)['user_id'];
      final candidates = (c['transfer_candidates'] as List?) ?? const [];
      final player = candidates.cast<Map<String, Object?>>().where((p) => p['user_id'] == to);
      if (player.isEmpty) {
        return json({
          'detail': 'You can only give a character to a player in a campaign you run',
        }, 400);
      }
      c
        ..['user_id'] = to
        ..['owner_name'] = player.first['name']
        ..['owned'] = false
        ..['gm_can_edit'] = true
        ..['transfer_candidates'] = <Object?>[];
      return json(c);
    }
    if (path == '/api/characters' && r.method == 'GET') {
      final campaign = r.url.queryParameters['campaign_id'];
      return json({
        'characters': [
          for (final c in characters.values)
            if (campaign == null || c['campaign_id'] == campaign) c,
        ],
      });
    }
    if (path == '/api/characters' && r.method == 'POST') {
      final body = jsonDecode(r.body) as Map<String, Object?>;
      final id = 'new${characters.length + 1}';
      final schema = sheets[body['schema_ref']];
      characters[id] = {
        'id': id,
        'name': body['name'] ?? 'New character',
        'schema_ref': body['schema_ref'],
        'campaign_id': body['campaign_id'],
        'schema_name': schema?['name'] ?? '',
        'data': <String, Object?>{},
        'editable': true,
        'owned': true,
        'status': 'active',
      };
      return json(characters[id]!);
    }
    final one = RegExp(r'^/api/characters/([^/]+)$').firstMatch(path);
    if (one != null) {
      final c = characters[one.group(1)];
      if (c == null) return json({'detail': 'Not found'}, 404);
      if (r.method == 'PUT') {
        final body = jsonDecode(r.body) as Map<String, Object?>;
        characterPuts.add(body);
        final data = {
          ...(c['data'] as Map<String, Object?>? ?? {}),
          ...?(body['data'] as Map<String, Object?>?),
        };
        for (final k in (body['unset'] as List?) ?? const []) {
          data.remove(k);
        }
        c['data'] = data;
        if (body['name'] is String) c['name'] = body['name'];
        if (body['status'] is String) c['status'] = body['status'];
        if (body['gm_can_edit'] is bool) c['gm_can_edit'] = body['gm_can_edit'];
        if (body['campaign_id'] is String) {
          final id = body['campaign_id']! as String;
          final campaign = campaigns.where((k) => k['id'] == id).firstOrNull;
          if (id != (c['campaign_id'] ?? '')) c['gm_can_edit'] = false;
          c
            ..['campaign_id'] = id.isEmpty ? null : id
            ..['campaign_name'] = campaign?['name']
            ..['campaign_has_gm'] = campaign?['has_gm'] ?? false;
        }
      }
      if (r.method == 'DELETE') {
        characters.remove(one.group(1));
        return json({'ok': true});
      }
      return json(c);
    }
    return null;
  }

  /// A campaign as the server sends it (CampaignOut JSON).
  static Map<String, Object?> campaign(
    String id, {
    String? name,
    String owner = 'u1',
    String ownerName = 'gm',
    bool group = true,
    bool archived = false,
    bool locked = false,
    String? invitation,
    String? description,
    List<Map<String, Object?>> players = const [],
  }) => {
    'id': id,
    'name': name ?? id,
    'description': description,
    'owner_id': owner,
    'owner_display_name': ownerName,
    'is_gm_campaign': group,
    'gm_title': 'Game Master',
    'system_display_name': '',
    'has_schedule': false,
    'has_banner': false,
    'banner_focus_y': 50,
    'resource_group_order': <String>[],
    'is_archived': archived,
    'locked': locked || archived,
    'owner_has_campaign_access': true,
    'has_gm': group,
    'members': [
      {'user_id': owner, 'username': ownerName, 'is_owner': true, 'status': 'accepted'},
      // The signed-in test user (u1) is the one invited.
      if (invitation != null) player('u1', status: invitation),
      ...players,
    ],
    'created_at': '2026-01-01T00:00:00',
    'updated_at': '2026-01-01T00:00:00',
    'invitation_status': ?invitation,
  };

  /// A player row in a campaign's members.
  static Map<String, Object?> player(
    String userId, {
    String status = 'accepted',
    String? character,
    bool guest = false,
  }) => {
    'user_id': userId,
    'username': userId,
    'id': 'm-$userId',
    'status': status,
    'character_name': ?character,
    'is_owner': false,
    'is_guest': guest,
    'has_art': false,
  };

  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );

  http.Response? _campaigns(http.Request r) {
    final path = r.url.path;
    if (!path.startsWith('/api/campaigns')) return null;
    Object? body() => r.body.isEmpty ? null : jsonDecode(r.body);
    if (r.method != 'GET') {
      campaignWrites.add((
        '${r.method} $path',
        r.headers['content-type']?.contains('json') == true ? body() : null,
      ));
    }
    if (path == '/api/campaigns') {
      if (r.method == 'POST') {
        final b = body()! as Map<String, Object?>;
        final made = campaign(
          'new${campaigns.length + 1}',
          name: b['name'] as String?,
          owner: '${me['id']}',
          ownerName: '${me['username']}',
          group: b['is_gm_campaign'] == true,
          description: b['description'] as String?,
        )..['system_id'] = b['system_id'];
        campaigns.add(made);
        return json(made);
      }
      final archived = r.url.queryParameters['include_archived'] == 'true';
      return json([
        for (final c in campaigns)
          if (archived || c['is_archived'] != true) c,
      ]);
    }
    if (path == '/api/campaigns/calendar/subscription') {
      if (r.method == 'POST') calendarToken = 'tok${campaignWrites.length}';
      if (r.method == 'DELETE') calendarToken = null;
      final campaignId = r.method == 'DELETE' ? null : r.url.queryParameters['campaign_id'];
      final feed = calendarToken == null || !calendarBaseUrl
          ? null
          : 'https://grimoire.example/api/campaigns/calendar/$calendarToken';
      return json({
        'has_token': calendarToken != null,
        'base_url_configured': calendarBaseUrl,
        'feed_url': feed == null ? null : '$feed/all.ics',
        'webcal_url': feed == null ? null : '$feed/all.ics'.replaceFirst('https:', 'webcal:'),
        'campaign_feed_url': feed == null || campaignId == null ? null : '$feed/$campaignId.ics',
      });
    }
    final m = RegExp(r'^/api/campaigns/([^/]+)(?:/(.*))?$').firstMatch(path)!;
    final c = campaigns.where((k) => k['id'] == m.group(1)).firstOrNull;
    if (c == null) return json({'detail': 'Campaign not found'}, 404);
    final rest = m.group(2) ?? '';
    final members = (c['members'] as List).cast<Map<String, Object?>>();
    void touch() => c['updated_at'] = '2026-02-0${campaignWrites.length % 9 + 1}T00:00:00';
    switch ((r.method, rest)) {
      case ('GET', ''):
        return json(c);
      case ('PATCH', ''):
        final b = body()! as Map<String, Object?>;
        for (final k in ['name', 'description', 'gm_title']) {
          if (b[k] != null) c[k] = b[k];
        }
        if (b['system_id'] != null) {
          c['system_id'] = (b['system_id'] as String).isEmpty ? null : b['system_id'];
        }
        if (b['system_name'] != null) {
          c['system_name'] = (b['system_name'] as String).isEmpty ? null : b['system_name'];
        }
        touch();
        return json(c);
      case ('DELETE', ''):
        campaigns.remove(c);
        return json({'ok': true});
      case ('POST', 'convert-to-group'):
        c['is_gm_campaign'] = true;
        return json(c);
      case ('PUT', 'archive'):
        final archived = (body()! as Map)['archived'] == true;
        c
          ..['is_archived'] = archived
          ..['locked'] = archived;
        return json(c);
      case ('GET', 'eligible-members'):
        return json(eligible);
      case ('POST', 'invite'):
        final uid = (body()! as Map)['user_id'] as String;
        members.add(player(uid, status: 'invited'));
        for (final e in eligible) {
          if (e['id'] == uid) e['already_invited'] = true;
        }
        return json({'user_id': uid, 'status': 'invited'});
      case ('GET', 'banner'):
        return http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});
      case ('POST', 'banner'):
        c['has_banner'] = true;
        touch();
        return json({'banner_path': 'banner.png'});
      case ('DELETE', 'banner'):
        c['has_banner'] = false;
        touch();
        return json({'ok': true});
      case ('GET', 'schedule'):
        return json(
          schedules[c['id']] ?? {'definition': null, 'enabled': false, 'next_sessions': <String>[]},
        );
      case ('PUT', 'schedule'):
        final b = Map<String, Object?>.of(body()! as Map<String, Object?>);
        final enabled = b.remove('enabled') != false;
        final saved = {
          'definition': {...b, 'time_model': 'local'},
          'enabled': enabled,
          'next_sessions': enabled
              ? ScheduleDraft.fromDefinition(b).nextDates(today: scheduleToday, count: 4)
              : <String>[],
        };
        schedules['${c['id']}'] = saved;
        final next = saved['next_sessions']! as List;
        c['next_session'] = next.isEmpty ? null : next.first;
        return json(saved);
      case ('DELETE', 'schedule'):
        schedules.remove(c['id']);
        c['next_session'] = null;
        return http.Response('', 204);
      case ('GET', 'availability'):
        final schedule = schedules[c['id']];
        final dates = schedule?['enabled'] == true
            ? (schedule!['next_sessions']! as List).cast<String>()
            : <String>[];
        final given = answers[c['id']] ?? const {};
        final off = cancelled[c['id']] ?? const {};
        return json({
          'next_sessions': dates,
          'cancelled_dates': [...off.where(dates.contains)],
          'rows': [
            for (final row in members)
              if (row['status'] == 'accepted')
                {
                  'user_id': row['user_id'],
                  'username': row['username'],
                  'is_owner': row['is_owner'] == true,
                  'dates': {
                    for (final d in dates)
                      d: {'status': given[d]?[row['user_id']], 'is_cancelled': off.contains(d)},
                  },
                },
          ],
        });
      case ('GET', 'calendar.ics'):
        return http.Response(
          'BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n',
          200,
          headers: {'content-type': 'text/calendar; charset=utf-8'},
        );
      case ('PUT', 'banner/focus'):
        c['banner_focus_y'] = (body()! as Map)['focus_y'];
        return json({'banner_focus_y': c['banner_focus_y']});
    }
    final avail = RegExp(r'^availability/([^/]+)(/cancel)?$').firstMatch(rest);
    if (avail != null && r.method == 'PUT') {
      final date = avail.group(1)!;
      if (avail.group(2) != null) {
        final off = cancelled.putIfAbsent('${c['id']}', () => {});
        if (!off.remove(date)) off.add(date);
        return json({'session_date': date, 'is_cancelled': off.contains(date)});
      }
      final b = body()! as Map<String, Object?>;
      final who = (b['user_id'] ?? me['id'])! as String;
      answers.putIfAbsent('${c['id']}', () => {}).putIfAbsent(date, () => {})[who] =
          b['status']! as String;
      return json({'session_date': date, 'status': b['status'], 'is_cancelled': false});
    }
    final member = RegExp(r'^members/([^/]+)(/art)?$').firstMatch(rest);
    if (member != null) {
      final key = member.group(1);
      if (member.group(2) != null) {
        final row = members.where((x) => x['id'] == key).first;
        if (r.method == 'GET') {
          return http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});
        }
        row['has_art'] = r.method == 'POST';
        return json(r.method == 'POST' ? {'character_art_path': 'art.png'} : {'ok': true});
      }
      final row = members.where((x) => x['user_id'] == key).firstOrNull;
      if (row == null) return json({'detail': 'Member not found'}, 404);
      if (r.method == 'DELETE') {
        members.remove(row);
        // Leaving takes the campaign off the user's list.
        if (key == me['id']) campaigns.remove(c);
        return json({'ok': true});
      }
      final b = body()! as Map<String, Object?>;
      if (b['status'] == 'declined') {
        members.remove(row);
        campaigns.remove(c);
        return json({'user_id': key, 'status': 'declined'});
      }
      if (b['status'] == 'accepted') {
        row['status'] = 'accepted';
        c.remove('invitation_status');
      }
      if (b['character_name'] != null) row['character_name'] = b['character_name'];
      return json({
        'user_id': key,
        'status': row['status'],
        'character_name': row['character_name'],
      });
    }
    return json({'detail': 'Not found'}, 404);
  }

  bool _authorized(http.Request r) {
    final auth = r.headers['Authorization'];
    return r.headers['X-API-Key'] == 'good-key' ||
        (auth != null && validTokens.contains(auth.replaceFirst('Bearer ', '')));
  }

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    final user = me;
    switch (path) {
      case '/api/health':
        return json({
          'status': 'ok',
          'checks': {'database': 'ok'},
        });
      case '/api/auth/status':
        return json({
          'initialized': initialized,
          'password_min_length': 8,
          'share_link_password_min_length': 4,
        });
      case '/api/auth/config':
        return json({
          'password_auth_enabled': passwordAuth,
          'guest_access_enabled': false,
          'custom_login_message_enabled': false,
          'custom_login_message': '',
          'oidc_enabled': !passwordAuth,
          'oidc_button_text': 'SSO',
          'oidc_auto_launch': false,
        });
      case '/api/auth/login':
        final body = jsonDecode(r.body) as Map<String, Object?>;
        if (body['password'] != 'secret') return json({'detail': 'Invalid credentials'}, 401);
        return http.Response(
          jsonEncode({'token': 'token-1', 'user': user}),
          200,
          headers: {
            'content-type': 'application/json',
            'set-cookie': 'grimoire_refresh=refresh-1; Path=/api/auth; HttpOnly',
          },
        );
      case '/api/auth/setup':
        initialized = true;
        final body = jsonDecode(r.body) as Map<String, Object?>;
        return json({
          'token': 'token-1',
          'user': {'id': 'u1', 'username': body['username'], 'role': 'admin'},
        });
    }
    if (!_authorized(r)) return json({'detail': 'Not authenticated'}, 401);
    if (path == '/api/auth/me') return json(user);
    final contentReply = _content(r);
    if (contentReply != null) return contentReply;
    final campaignReply = _campaigns(r);
    if (campaignReply != null) return campaignReply;
    final characterReply = _characters(r);
    if (characterReply != null) return characterReply;
    if (path == '/api/systems') return json(systems);
    if (path == '/api/search') {
      return json({
        'query': r.url.queryParameters['q'],
        'total': 1,
        'results': [
          {
            'id': 'b1',
            'title': 'Core Rules',
            'game_system': 'Mothership',
            'game_system_id': 's1',
            'page_number': 2,
            'snippet': 'roll a <mark>panic</mark> check &amp; hope',
            'content_token': 'c1',
          },
        ],
        'maps': [],
        'tokens': [],
        'audio': [],
      });
    }
    final system = RegExp(r'^/api/systems/([^/]+)(/books)?$').firstMatch(path);
    if (system != null) {
      final id = Uri.decodeComponent(system.group(1)!);
      final match = systems.where((s) => s['id'] == id);
      if (match.isEmpty) return json({'detail': 'Not found'}, 404);
      if (system.group(2) != null) return json({'books': books, 'total': books.length});
      return json({...match.first, 'children': [], 'books': []});
    }
    final book = RegExp(r'^/api/books/([^/]+)(/toc)?$').firstMatch(path);
    if (book != null) {
      if (book.group(2) != null) {
        return json({
          'toc': [
            {'title': 'Introduction', 'page': 1, 'level': 1, 'children': []},
          ],
        });
      }
      final match = books.where((b) => b['id'] == book.group(1));
      if (match.isEmpty) return json({'detail': 'Not found'}, 404);
      return json({...match.first, 'page_count': pageCount, 'content_token': 'c1'});
    }
    // Images: none in tests, so covers and pages show their placeholders.
    return http.Response('', 404);
  }
}

/// Builds the app against [servers] (keyed by host, or `scheme://host` to
/// answer on one scheme only) and [store]. Local libraries keep their data in
/// [appDataDir], read PDFs with [pdfReader], and [pickFolder] answers "Add a folder".
Widget testApp({
  required MemorySourceStore store,
  Map<String, FakeGrimoire> servers = const {},
  String appDataDir = '/nonexistent',
  PdfReader? pdfReader,
  String? pickFolder,
  PickImportFile? pickImportFile,
  PickImage? pickImage,
  SaveBytes? saveBytes,
  OpenUrl? openUrl,
  String? timeZone = 'America/Vancouver',
}) {
  GrimoireClient factory(Uri url, Credentials credentials, CredentialsListener? onChanged) {
    return GrimoireClient(
      baseUrl: url,
      credentials: credentials,
      onCredentialsChanged: onChanged,
      httpClient: MockClient((request) async {
        final server =
            servers['${request.url.scheme}://${request.url.host}'] ?? servers[request.url.host];
        if (server == null) throw http.ClientException('Connection refused', request.url);
        return server.handle(request);
      }),
    );
  }

  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      sourceStoreProvider.overrideWithValue(store),
      clientFactoryProvider.overrideWithValue(factory),
      appDataDirProvider.overrideWithValue(appDataDir),
      if (pdfReader != null) pdfReaderProvider.overrideWithValue(pdfReader),
      folderPickerProvider.overrideWithValue(() async => pickFolder),
      if (pickImportFile != null) importFilePickerProvider.overrideWithValue(pickImportFile),
      if (pickImage != null) imagePickerProvider.overrideWithValue(pickImage),
      if (saveBytes != null) saveBytesProvider.overrideWithValue(saveBytes),
      if (openUrl != null) openUrlProvider.overrideWithValue(openUrl),
      localTimeZoneProvider.overrideWithValue(timeZone),
    ],
    child: const GrimoireDesktopApp(),
  );
}

Source remoteSource(String id, String host, {Credentials? credentials, String? name}) => Source(
  id: id,
  name: name ?? host,
  kind: SourceKind.remote,
  baseUrl: Uri.parse('https://$host'),
  credentials: credentials ?? const Credentials(accessToken: 'token-1', refreshToken: 'r'),
  username: 'gm',
);

/// A desktop-sized window for the test.
void useDesktopWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Lets real file I/O (scanning, indexing) run, pumping frames between, until
/// [done] holds or the attempts run out.
Future<void> settleIo(WidgetTester tester, bool Function() done, {int attempts = 100}) async {
  for (var i = 0; i < attempts && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pump();
}

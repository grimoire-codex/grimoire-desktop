import 'dart:convert';
import 'dart:io' show HandshakeException, OSError;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_app/library/library_prefs.dart';
import 'package:grimoire_app/settings/library_sections.dart';
import 'package:grimoire_app/app/app.dart';
import 'package:grimoire_app/campaigns/campaign_resources.dart';
import 'package:grimoire_app/campaigns/member_sheet.dart';
import 'package:grimoire_app/campaigns/sheet_form.dart';
import 'package:grimoire_app/campaigns/time_zone.dart';
import 'package:grimoire_app/audio/soundboard_controller.dart';
import 'package:grimoire_app/audio/track_player.dart';
import 'package:grimoire_app/campaigns/wiki/wiki_io.dart';
import 'package:grimoire_app/campaigns/wiki/wiki_providers.dart';
import 'package:grimoire_app/campaigns/wiki/wiki_templates.dart';
import 'package:grimoire_app/characters/import/import_dialog.dart';
import 'package:grimoire_app/app/app_host.dart';
import 'package:grimoire_app/reader/pdf_reader.dart';
import 'package:grimoire_app/sources/client_providers.dart';
import 'package:grimoire_app/sources/source.dart';
import 'package:grimoire_app/sources/source_store.dart';
import 'package:grimoire_app/sources/sources_controller.dart';
import 'package:grimoire_app/widgets/open_file.dart';
import 'package:grimoire_app/widgets/open_url.dart';
import 'package:grimoire_app/widgets/pick_image.dart';
import 'package:grimoire_app/widgets/save_file.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_account.dart';
import 'fake_backups_logs.dart';
import 'fake_browse.dart';
import 'fake_catalogue.dart';
import 'fake_compendium.dart';
import 'fake_duplicates.dart';
import 'fake_metadata.dart';
import 'fake_share.dart';
import 'fake_shelf.dart';
import 'fake_library_tools.dart';
import 'fake_people.dart';
import 'fake_settings.dart';
import 'fake_maps.dart';
import 'fake_player.dart';
import 'fake_wiki.dart';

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
  Future<void> saveCredentials(Source s) async => credentials[s.id] = s.credentials;

  @override
  Future<void> deleteCredentials(String sourceId) async => credentials.remove(sourceId);
}

/// A Grimoire server answering from fixed data, one per host.
class FakeGrimoire {
  FakeGrimoire({
    this.initialized = true,
    this.passwordAuth = true,
    this.appSignIn = false,
    this.systems = const [],
    this.books = const [],
    this.pageCount = 3,
  });

  bool initialized;
  bool passwordAuth;

  /// Whether apps can use the server's single sign-on.
  bool appSignIn;

  /// Character details by id, and installed sheets (SchemaDetail JSON) by id.
  final characters = <String, Map<String, Object?>>{};
  final sheets = <String, Map<String, Object?>>{};
  final characterPuts = <Map<String, Object?>>[];

  /// Campaigns (CampaignOut JSON). A `has_gm` key decides what a character
  /// placed there reports as `campaign_has_gm`.
  final campaigns = <Map<String, Object?>>[];

  /// The campaigns' notes wikis.
  final wiki = FakeWiki();

  /// Library maps whose picture and thumbnail are served, as a tiny PNG.
  final mapImages = <String>{};

  /// The library's maps, for the Maps gallery and a map's page.
  late final mapLibrary = FakeMaps(_png);

  /// The library's tokens, for the Tokens gallery and a token's page.
  late final tokenLibrary = FakeMaps(_png, collection: 'tokens', type: 'token');

  /// The library's audio, for the Audio gallery and a track's page.
  late final audioLibrary = FakeMaps(_png, collection: 'audio', type: 'audio');

  /// Saved playlists and soundboards, by id.
  final audioSets = <String, Map<String, Object?>>{};

  /// The signed-in user's own settings: devices, OPDS feed, API keys.
  final account = FakeAccount();

  /// The accounts an admin manages: users, guests, access grants.
  final people = FakePeople();

  /// The admin's server settings, folder restrictions and single sign-on.
  final settings = FakeSettings();

  /// Scans, cleanup, naming patterns and variant rules.
  final tools = FakeLibraryTools();

  /// Backups and the server log.
  final ops = FakeBackupsLogs();

  /// Lookup lists, sidecars, Grimoire Codex DB, add-ons and content packs.
  final catalogue = FakeCatalogue();
  final browse = FakeBrowse();
  final shelf = FakeShelf();
  final compendium = FakeCompendium();
  final metadata = FakeMetadata();
  final share = FakeShare();
  final duplicates = FakeDuplicates();

  /// A tiny PNG, for files that must draw.
  static List<int> get png => _png;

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

  /// Linked resources by campaign id (LinkedResourceOut JSON, with
  /// `shared_user_ids`), in the order the server stores them.
  final resources = <String, List<Map<String, Object?>>>{};

  /// Resource categories by campaign id (CampaignCategoryOut JSON).
  final categories = <String, List<Map<String, Object?>>>{};

  /// What the resource picker can find (ResourceSearchHit JSON). A book's
  /// `system_id` key scopes it to a system, and `core: true` makes it one a
  /// new campaign suggests; neither is sent.
  final library = <Map<String, Object?>>[];

  /// Library tags (TagListItem JSON) and, by tag, the items carrying them.
  final tags = <Map<String, Object?>>[];
  final tagged = <String, List<Map<String, Object?>>>{};

  /// Folders carrying each tag (TaggedFolder JSON), and what is in each, by path.
  final taggedFolders = <String, List<Map<String, Object?>>>{};
  final folderItems = <String, List<Map<String, Object?>>>{};

  /// Tag renames and deletes asked for.
  final tagChanges = <String>[];

  /// `/api/settings/ui` overrides: hidden sections, uploads turned off.
  final uiSettings = <String, Object?>{};

  /// What every request with an API key is refused with (403), if any.
  String? keysRefused;

  /// Whether guests may sign in and be made (`guest_access_enabled`).
  bool guestAccess = false;

  /// A league guest's invite code, which signs in to the wargaming side.
  String? leagueGuestCode;

  /// Files uploaded to campaigns by file id: name and bytes.
  final files = <String, (String, List<int>)>{};

  /// Members' sheets and tokens by membership id (the owner's token under
  /// `owner-<campaign id>`), with the content type each was uploaded as.
  final memberSheets = <String, (String name, String type, List<int> bytes)>{};
  final tokens = <String, List<int>>{};

  /// What `/sheet-sources` offers (SheetSourcesOut JSON).
  Map<String, Object?> sheetSources = {'books': <Object?>[], 'files': <Object?>[]};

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

  /// Bookmarks (BookmarkOut JSON) in every book.
  final bookmarks = <Map<String, Object?>>[];
  List<Map<String, Object?>> systems;
  List<Map<String, Object?>> books;
  int pageCount;
  final requests = <http.Request>[];

  /// Paths that answer with a server error, to show what a failed request looks like.
  final failing = <String>{};

  /// Whether nothing answers at its address.
  bool down = false;

  /// Answers with a certificate no one vouches for.
  bool untrusted = false;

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
    final export = RegExp(r'^/api/characters/([^/]+)/export$').firstMatch(path);
    if (export != null) return json({'name': characters[export.group(1)]?['name']});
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
        for (final item in (b['resources'] as List?) ?? const []) {
          link('${made['id']}', item as Map<String, Object?>);
        }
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
    final suggested = RegExp(r'^/api/campaigns/resources/suggested/([^/]+)$').firstMatch(path);
    if (suggested != null) {
      return json([
        for (final h in library)
          if (h['resource_type'] == 'book' && h['system_id'] == suggested.group(1))
            {...h, 'suggested': h['core'] == true}
              ..remove('system_id')
              ..remove('core'),
      ]);
    }
    if (path == '/api/campaigns/resources/search') {
      final q = (r.url.queryParameters['q'] ?? '').toLowerCase();
      final type = r.url.queryParameters['resource_type'];
      final system = r.url.queryParameters['system_id'];
      return json([
        for (final h in library)
          if ((type == null || h['resource_type'] == type) &&
              (system == null || h['resource_type'] != 'book' || h['system_id'] == system) &&
              ('${h['name']} ${h['subtitle']}'.toLowerCase().contains(q)))
            {...h}
              ..remove('system_id')
              ..remove('core'),
      ]);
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
      case ('POST', 'banner/from-source'):
        c['has_banner'] = true;
        touch();
        return json({'banner_path': 'banner.webp'});
      case ('GET', 'resources'):
        final mine = c['owner_id'] == me['id'];
        // As the server lists them: by visibility, then their own order.
        const rank = {'public': 0, 'private': 1, 'gm': 2};
        final sorted = [...?resources[c['id']]]
          ..sort((a, b) {
            final byVis = rank[a['visibility']]!.compareTo(rank[b['visibility']]!);
            return byVis != 0
                ? byVis
                : (a['sort_order']! as int).compareTo(b['sort_order']! as int);
          });
        return json([
          for (final res in sorted)
            if (mine ||
                res['visibility'] == 'public' ||
                (res['visibility'] == 'private' &&
                    (res['shared_user_ids'] as List? ?? const []).contains(me['id'])))
              mine ? res : ({...res}..remove('shared_user_ids')),
        ]);
      case ('POST', 'resources/bulk'):
        final made = [
          for (final item in ((body()! as Map)['resources'] as List).cast<Map<String, Object?>>())
            ?link('${c['id']}', item),
        ];
        return json(made, 201);
      case ('PUT', 'resources/reorder'):
        final ids = ((body()! as Map)['ordered_ids'] as List).cast<String>();
        for (final res in resources['${c['id']}'] ?? const <Map<String, Object?>>[]) {
          res['sort_order'] = ids.indexOf(res['id']! as String);
        }
        return json({'ok': true});
      case ('POST', 'files'):
        final name = RegExp(r'filename="([^"]+)"').firstMatch(r.body)?.group(1) ?? 'file';
        final fileId = 'f${files.length + 1}';
        // An uploaded picture draws; anything else is just bytes.
        files[fileId] = (name, name.endsWith('.png') ? _png : utf8.encode('contents of $name'));
        campaignWrites.last = ('POST ${r.url.path}', {'filename': name});
        final made = link('${c['id']}', {
          'resource_type': 'file',
          'resource_id': fileId,
          'visibility': 'gm',
          'name': name,
          'is_image': name.endsWith('.png'),
        })!;
        return json(made, 201);
      case ('GET', 'categories'):
        return json(categories[c['id']] ?? const <Object?>[]);
      case ('POST', 'categories'):
        final list = categories.putIfAbsent('${c['id']}', () => []);
        final made = {
          'id': 'cat${list.length + 1}',
          'name': (body()! as Map)['name'],
          'kind': 'resource',
          'sort_order': list.length,
        };
        list.add(made);
        return json(made, 201);
      case ('PUT', 'categories/reorder'):
        final ids = ((body()! as Map)['ordered_ids'] as List).cast<String>();
        for (final cat in categories[c['id']] ?? const <Map<String, Object?>>[]) {
          cat['sort_order'] = ids.indexOf(cat['id']! as String);
        }
        return json({'ok': true});
      case ('PUT', 'resource-group-order'):
        c['resource_group_order'] = (body()! as Map)['ordered_keys'];
        return json({'ok': true, 'resource_group_order': c['resource_group_order']});
      case ('PUT', 'banner/focus'):
        c['banner_focus_y'] = (body()! as Map)['focus_y'];
        return json({'banner_focus_y': c['banner_focus_y']});
    }
    final resource = RegExp(r'^resources/([^/]+)$').firstMatch(rest);
    if (resource != null) {
      final list = resources['${c['id']}'] ?? [];
      final row = list.where((x) => x['id'] == resource.group(1)).firstOrNull;
      if (row == null) return json({'detail': 'Resource not found'}, 404);
      if (r.method == 'DELETE') {
        list.remove(row);
        if (row['resource_type'] == 'file') files.remove(row['resource_id']);
        return http.Response('', 204);
      }
      final b = body()! as Map<String, Object?>;
      if (b['visibility'] != null) row['visibility'] = b['visibility'];
      if (b['shared_user_ids'] != null) row['shared_user_ids'] = b['shared_user_ids'];
      if (row['visibility'] != 'private') row['shared_user_ids'] = <String>[];
      if (b['category_id'] != null) {
        row['category_id'] = (b['category_id']! as String).isEmpty ? null : b['category_id'];
      }
      return json(row);
    }
    final file = RegExp(r'^files/([^/]+)$').firstMatch(rest);
    if (file != null) {
      final f = files[file.group(1)];
      if (f == null) return json({'detail': 'File not found'}, 404);
      return http.Response.bytes(
        f.$2,
        200,
        headers: {'content-disposition': 'attachment; filename="${f.$1}"'},
      );
    }
    final category = RegExp(r'^categories/([^/]+)$').firstMatch(rest);
    if (category != null) {
      final list = categories['${c['id']}'] ?? [];
      final cat = list.where((x) => x['id'] == category.group(1)).firstOrNull;
      if (cat == null) return json({'detail': 'Category not found'}, 404);
      if (r.method == 'DELETE') {
        list.remove(cat);
        final unlink = r.url.queryParameters['mode'] == 'delete_items';
        final linked = resources['${c['id']}'] ?? [];
        for (final res in [...linked]) {
          if (res['category_id'] != cat['id']) continue;
          unlink ? linked.remove(res) : res['category_id'] = null;
        }
        return http.Response('', 204);
      }
      cat['name'] = (body()! as Map)['name'];
      return json(cat);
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
    final wikiReply = wiki.handle(r, c, rest, me['id']! as String);
    if (wikiReply != null) return wikiReply;
    final guestReply = _guests(r, c, rest);
    if (guestReply != null) return guestReply;
    final mediaReply = _memberMedia(r, c, rest);
    if (mediaReply != null) return mediaReply;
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
      if (b['character_sheet_url'] != null) {
        final url = '${b['character_sheet_url']}'.trim();
        row['character_sheet_url'] = url.isEmpty ? null : url;
        if (url.isNotEmpty) {
          memberSheets.remove(row['id']);
          row
            ..['has_sheet'] = false
            ..['character_sheet_filename'] = null;
        }
      }
      return json({
        'user_id': key,
        'status': row['status'],
        'character_name': row['character_name'],
      });
    }
    return json({'detail': 'Not found'}, 404);
  }

  /// Members' tokens and sheets, the owner's token, and blank sheets.
  http.Response? _memberMedia(http.Request r, Map<String, Object?> c, String rest) {
    if (rest == 'sheet-sources') return json(sheetSources);
    final members = (c['members'] as List).cast<Map<String, Object?>>();
    final owner = members.firstWhere((m) => m['is_owner'] == true);
    if (rest == 'owner/token') {
      final key = 'owner-${c['id']}';
      return _token(r, key, owner, {'owner_token_path': '$key.png'});
    }
    final match = RegExp(r'^members/([^/]+)/(token|sheet|sheet/duplicate)$').firstMatch(rest);
    if (match == null) return null;
    final id = match.group(1)!;
    final row = members.where((m) => m['id'] == id).firstOrNull;
    if (row == null) return json({'detail': 'Member not found'}, 404);
    switch (match.group(2)) {
      case 'token':
        return _token(r, id, row, {'character_token_path': '$id.png'});
      case 'sheet/duplicate':
        final b = jsonDecode(r.body) as Map<String, Object?>;
        final all = [...(sheetSources['books']! as List), ...(sheetSources['files']! as List)];
        final source = all.cast<Map<String, Object?>>().where((x) => x['id'] == b['source_id']);
        if (source.isEmpty) return json({'detail': 'Book not found'}, 404);
        final name = '${source.first['name']}.pdf';
        memberSheets[id] = (name, 'application/pdf', '%PDF-blank'.codeUnits);
        row
          ..['has_sheet'] = true
          ..['character_sheet_filename'] = name
          ..['character_sheet_url'] = null;
        return json({'character_sheet_path': '$id.pdf', 'character_sheet_filename': name});
    }
    if (r.method == 'GET') {
      final sheet = memberSheets[id];
      if (sheet == null) return json({'detail': 'No sheet'}, 404);
      return http.Response.bytes(
        sheet.$3,
        200,
        headers: {
          'content-type': sheet.$2,
          'content-disposition': "attachment; filename*=utf-8''${Uri.encodeComponent(sheet.$1)}",
        },
      );
    }
    if (r.method == 'DELETE') {
      memberSheets.remove(id);
      row
        ..['has_sheet'] = false
        ..['character_sheet_filename'] = null;
      return http.Response('', 204);
    }
    final upload = _upload(r);
    const allowed = {'application/pdf', 'image/png', 'image/jpeg', 'image/webp', 'image/gif'};
    if (!allowed.contains(upload.$2)) {
      return json({'detail': 'Unsupported file type: ${upload.$2}'}, 400);
    }
    memberSheets[id] = upload;
    row
      ..['has_sheet'] = true
      ..['character_sheet_filename'] = upload.$1
      ..['character_sheet_url'] = null;
    return json({'character_sheet_path': '$id.pdf', 'character_sheet_filename': upload.$1});
  }

  http.Response _token(
    http.Request r,
    String key,
    Map<String, Object?> row,
    Map<String, Object?> made,
  ) {
    if (r.method == 'GET') {
      final token = tokens[key];
      if (token == null) return json({'detail': 'No token'}, 404);
      return http.Response.bytes(token, 200, headers: {'content-type': 'image/png'});
    }
    if (r.method == 'DELETE') {
      tokens.remove(key);
      row
        ..['has_token'] = false
        ..['token_editable'] = false;
      return http.Response('', 204);
    }
    tokens[key] = _upload(r).$3;
    row
      ..['has_token'] = true
      ..['token_editable'] = false;
    return json(made);
  }

  /// The one file in a multipart upload: its name, content type and bytes.
  static (String, String, List<int>) _upload(http.Request r) {
    final body = latin1.decode(r.bodyBytes);
    final name = RegExp(r'filename="([^"]*)"').firstMatch(body)?.group(1) ?? '';
    final type =
        RegExp(
          r'content-type: ([^\r\n]+)',
          caseSensitive: false,
        ).allMatches(body).lastOrNull?.group(1)?.trim() ??
        '';
    final start = body.indexOf('\r\n\r\n') + 4;
    final end = body.lastIndexOf('\r\n--');
    return (name, type, latin1.encode(body.substring(start, end)));
  }

  /// A campaign's guests, as the server keeps them: members with a code.
  http.Response? _guests(http.Request r, Map<String, Object?> c, String rest) {
    final match = RegExp(r'^guests(?:/([^/]+)(?:/(regenerate|share-template))?)?$')
        .firstMatch(rest);
    if (match == null) return null;
    // Invite codes are logins: the server keeps them from API keys.
    if (r.headers.containsKey('X-API-Key')) {
      return json({'detail': 'API keys cannot be used here'}, 403);
    }
    final members = (c['members'] as List).cast<Map<String, Object?>>();
    Map<String, Object?> out(Map<String, Object?> m) => {
      'id': m['id'],
      'user_id': m['user_id'],
      'nickname': m['display_name'],
      'guest_code': m['guest_code'],
      'status': 'accepted',
      'character_name': m['character_name'],
      'has_art': false,
      'has_sheet': false,
      'has_token': false,
    };
    final id = match.group(1);
    if (id == null) {
      if (r.method == 'POST') {
        if (!guestAccess) return json({'detail': 'Guest access is disabled on this server'}, 403);
        final nickname = '${(jsonDecode(r.body) as Map)['nickname'] ?? ''}'.trim();
        final n = members.length + 1;
        final row = {
          ...player('guest$n', guest: true),
          'display_name': nickname.isEmpty ? 'Guest' : nickname,
          'guest_code': 'CODE${n.toString().padLeft(6, '0')}',
        };
        members.add(row);
        return json(out(row), 201);
      }
      return json([
        for (final m in members)
          if (m['is_guest'] == true) out(m),
      ]);
    }
    final row = members.where((m) => m['id'] == id && m['is_guest'] == true).firstOrNull;
    if (row == null) return json({'detail': 'Guest not found'}, 404);
    switch (match.group(2)) {
      case 'regenerate':
        row['guest_code'] = 'NEW${row['guest_code']}'.substring(0, 10);
        return json(out(row));
      case 'share-template':
        final link = 'https://grimoire.example/guest?code=${row['guest_code']}';
        final message = 'Hi ${row['display_name']}, open $link';
        return json({
          'code': row['guest_code'],
          'link': link,
          'message': message,
          'mailto_url': 'mailto:?subject=Invite&body=${Uri.encodeComponent(message)}',
          'discord_message': message,
        });
    }
    members.remove(row);
    return http.Response('', 204);
  }

  /// Links [item] (ResourceAdd JSON) to campaign [campaignId], as the server
  /// does: skipped when linked already, named from the library.
  Map<String, Object?>? link(String campaignId, Map<String, Object?> item) {
    final list = resources.putIfAbsent(campaignId, () => []);
    final type = item['resource_type'];
    final id = item['resource_id'];
    if (list.any((x) => x['resource_type'] == type && x['resource_id'] == id)) return null;
    final hit = library
        .where((h) => h['resource_type'] == type && h['resource_id'] == id)
        .firstOrNull;
    final visibility = item['visibility'] ?? 'gm';
    final made = <String, Object?>{
      'id': 'res${list.length + 1}-$campaignId',
      'resource_type': type,
      'resource_id': id,
      'name': item['name'] ?? hit?['name'] ?? id,
      'has_thumbnail': false,
      'is_image': item['is_image'] ?? false,
      'token_editable': false,
      'visibility': visibility,
      'category_id': item['category_id'],
      'sort_order': list.length,
      'shared_user_ids': visibility == 'private'
          ? (item['shared_user_ids'] ?? <String>[])
          : <String>[],
    };
    list.add(made);
    return made;
  }

  bool _authorized(http.Request r) {
    final auth = r.headers['Authorization'];
    return r.headers['X-API-Key'] == 'good-key' ||
        (auth != null && validTokens.contains(auth.replaceFirst('Bearer ', '')));
  }

  http.Response? _audioSets(http.Request r) {
    final path = r.url.path;
    if (path != '/api/audio-sets' && !path.startsWith('/api/audio-sets/')) return null;
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    Map<String, Object?> out(Map<String, Object?> set) {
      final entries = [
        for (final e in (set['entries']! as List).cast<Map<String, Object?>>())
          if (audioLibrary.maps[e['audio_id']] case final a?)
            {
              'audio_id': e['audio_id'],
              'loop': e['loop'] ?? false,
              'title': a['title'] ?? '',
              'artist': a['artist'] ?? '',
              'has_artwork': a['has_artwork'] ?? false,
            },
      ];
      return {
        ...set,
        'entries': entries,
        'missing': (set['entries']! as List).length - entries.length,
      };
    }

    if (path == '/api/audio-sets') {
      if (r.method == 'POST') {
        final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
        final same = audioSets.values
            .where((x) => x['kind'] == b['kind'] && x['name'] == b['name'])
            .firstOrNull;
        final id = same?['id'] as String? ?? 'set${audioSets.length + 1}';
        audioSets[id] = {
          'id': id,
          'kind': b['kind'],
          'name': b['name'],
          'entries': b['entries'] ?? const [],
          'layout': b['layout'],
        };
        return json(out(audioSets[id]!));
      }
      final kind = r.url.queryParameters['kind'];
      return json({
        'sets': [
          for (final x in audioSets.values)
            if (kind == null || x['kind'] == kind)
              {
                'id': x['id'],
                'kind': x['kind'],
                'name': x['name'],
                'count': (x['entries']! as List).length,
                'layout': x['layout'],
              },
        ],
      });
    }
    final id = path.substring('/api/audio-sets/'.length);
    final set = audioSets[id];
    if (set == null) return json({'detail': 'Set not found'}, 404);
    switch (r.method) {
      case 'DELETE':
        audioSets.remove(id);
        return json({'status': 'ok'});
      case 'PATCH':
        final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
        if (b['name'] != null) set['name'] = b['name'];
        return json(out(set));
    }
    return json(out(set));
  }

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    if (down) throw http.ClientException('No route to host', r.url);
    if (untrusted) {
      throw const HandshakeException('', OSError('CERTIFICATE_VERIFY_FAILED: self signed', 1));
    }
    final path = r.url.path;
    final user = me;
    if (failing.contains(path)) {
      return http.Response(jsonEncode({'detail': 'Something broke'}), 500);
    }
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
          'guest_access_enabled': guestAccess,
          'custom_login_message_enabled': settings.values['custom_login_message_enabled'],
          'custom_login_message': settings.values['custom_login_message'],
          'oidc_enabled': !passwordAuth || appSignIn,
          'oidc_app_sign_in': appSignIn,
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
      case '/api/auth/openid/app-token':
        final body = jsonDecode(r.body) as Map<String, Object?>;
        if (body['code'] != 'code-1') return json({'detail': 'This sign-in has expired'}, 400);
        return http.Response(
          jsonEncode({'token': 'token-1', 'user': user}),
          200,
          headers: {
            'content-type': 'application/json',
            'set-cookie': 'grimoire_refresh=refresh-1; Path=/api/auth; HttpOnly',
          },
        );
      case '/api/auth/guest-login':
        if (!guestAccess) return json({'detail': 'Guest access is disabled'}, 403);
        final code = (jsonDecode(r.body) as Map)['code'];
        if (code == 'TOOMANY000') return json({'detail': 'Too Many Requests'}, 429);
        if (code == leagueGuestCode && code != null) {
          validTokens.add('league-token');
          return http.Response(
            jsonEncode({
              'token': 'league-token',
              'user': {
                'id': 'lg1',
                'username': 'guest_lg',
                'role': 'guest',
                'guest_scope': 'wargame',
              },
              'league_id': 'l1',
            }),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'grimoire_refresh=league-refresh; Path=/api/auth; HttpOnly',
            },
          );
        }
        for (final c in campaigns) {
          for (final m in (c['members'] as List).cast<Map<String, Object?>>()) {
            if (m['is_guest'] != true || m['guest_code'] != code) continue;
            me = {
              'id': m['user_id'],
              'username': m['username'],
              'display_name': m['display_name'],
              'role': 'guest',
              'campaign_access': true,
              'guest_scope': 'ttrpg',
            };
            validTokens.add('guest-token');
            return http.Response(
              jsonEncode({'token': 'guest-token', 'user': me, 'campaign_id': c['id']}),
              200,
              headers: {
                'content-type': 'application/json',
                'set-cookie': 'grimoire_refresh=guest-refresh; Path=/api/auth; HttpOnly',
              },
            );
          }
        }
        return json({'detail': 'Invalid invite code'}, 401);
      case '/api/auth/setup':
        initialized = true;
        final body = jsonDecode(r.body) as Map<String, Object?>;
        return json({
          'token': 'token-1',
          'user': {'id': 'u1', 'username': body['username'], 'role': 'admin'},
        });
    }
    if (!_authorized(r)) return json({'detail': 'Not authenticated'}, 401);
    if (keysRefused case final why? when r.headers.containsKey('X-API-Key')) {
      return json({'detail': why}, 403);
    }
    if (path == '/api/auth/me') return json(user);
    final accountReply = account.handle(r, me);
    if (accountReply != null) return accountReply;
    people
      ..systems = systems
      ..passwords = passwordAuth;
    final peopleReply = people.handle(r, me);
    if (peopleReply != null) return peopleReply;
    settings
      ..ui = uiSettings
      ..values['password_auth_enabled'] = passwordAuth
      ..values['guest_access_enabled'] = guestAccess;
    final browseReply = browse.handle(r, systems: systems, books: books);
    if (browseReply != null) return browseReply;
    final catalogueReply = catalogue.handle(r);
    if (catalogueReply != null) return catalogueReply;
    final opsReply = ops.handle(r);
    if (opsReply != null) return opsReply;
    final libraryReply = tools.handle(r);
    if (libraryReply != null) return libraryReply;
    final settingsReply = settings.handle(r, byKey: r.headers['X-API-Key'] != null);
    passwordAuth = settings.values['password_auth_enabled'] == true;
    guestAccess = settings.values['guest_access_enabled'] == true;
    if (settingsReply != null) {
      if (r.method == 'PATCH' &&
          (settings.slowAnswer?.call((jsonDecode(r.body) as Map).cast()) ?? false)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      return settingsReply;
    }
    final duplicatesReply = duplicates.handle(r);
    if (duplicatesReply != null) return duplicatesReply;
    final shareReply = share.handle(r, me);
    if (shareReply != null) return shareReply;
    final contentReply = _content(r);
    if (contentReply != null) return contentReply;
    final campaignReply = _campaigns(r);
    if (campaignReply != null) return campaignReply;
    final characterReply = _characters(r);
    if (characterReply != null) return characterReply;
    if (path == '/api/systems') return json(systems);
    if (path == '/api/settings/ui') {
      return json({
        'campaign_uploads_disabled': false,
        'hide_maps': false,
        'hide_tokens': false,
        'hide_audio': false,
        'guest_access_enabled': guestAccess,
        ...uiSettings,
      });
    }
    final mapsReply = mapLibrary.handle(r, '${me['role'] ?? 'admin'}');
    if (mapsReply != null) return mapsReply;
    final tokensReply = tokenLibrary.handle(r, '${me['role'] ?? 'admin'}');
    if (tokensReply != null) return tokensReply;
    final audioReply = audioLibrary.handle(r, '${me['role'] ?? 'admin'}');
    if (audioReply != null) return audioReply;
    final setsReply = _audioSets(r);
    if (setsReply != null) return setsReply;
    if (path == '/api/tags') return json({'tags': tags});
    final oneTag = RegExp(r'^/api/tags/([^/]+)$').firstMatch(path);
    if (oneTag != null && r.method != 'GET') {
      final internal = Uri.decodeComponent(oneTag.group(1)!);
      final tag = tags.where((t) => t['internal'] == internal).firstOrNull;
      if (tag == null) return json({'detail': 'Not found'}, 404);
      if (r.method == 'DELETE') {
        tagChanges.add('delete $internal');
        tags.remove(tag);
        tagged.remove(internal);
        return json({'status': 'ok'});
      }
      final display = '${(jsonDecode(r.body) as Map)['display']}';
      final next = display.toLowerCase().replaceAll(' ', '-');
      tagChanges.add('rename $internal $display');
      tag
        ..['display'] = display
        ..['internal'] = next;
      tagged[next] = tagged.remove(internal) ?? [];
      return json({'display': display, 'internal': next});
    }
    final tagFolder = RegExp(r'^/api/tags/([^/]+)/folder-items$').firstMatch(path);
    if (tagFolder != null) {
      final items = folderItems[r.url.queryParameters['folder']] ?? const [];
      return json({'items': items, 'total': items.length});
    }
    final tagItems = RegExp(r'^/api/tags/([^/]+)/items$').firstMatch(path);
    if (tagItems != null) {
      final internal = Uri.decodeComponent(tagItems.group(1)!);
      final all = tagged[internal] ?? const [];
      final type = r.url.queryParameters['resource_type'];
      final items = [
        for (final i in all)
          if (type == null || i['item_type'] == type) i,
      ];
      final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
      final limit = int.parse(r.url.queryParameters['limit'] ?? '500');
      final counts = <String, int>{};
      for (final i in all) {
        counts['${i['item_type']}'] = (counts['${i['item_type']}'] ?? 0) + 1;
      }
      final tag = tags.where((t) => t['internal'] == internal).firstOrNull;
      return json({
        'internal': internal,
        'display': tag?['display'] ?? internal,
        'category': tag?['category'] ?? '',
        'counts': counts,
        'folders': taggedFolders[internal] ?? const <Object?>[],
        'items': items.skip(offset).take(limit).toList(),
        'total': items.length,
      });
    }
    final mapImage = RegExp(r'^/api/maps/([^/]+)/(?:page/1|thumbnail)$').firstMatch(path);
    if (mapImage != null && mapImages.contains(mapImage.group(1))) {
      return http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});
    }
    final media = RegExp(r'^/api/(maps|tokens|audio)/([^/]+)/file$').firstMatch(path);
    if (media != null) {
      if (mapImages.contains(media.group(2))) {
        return http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});
      }
      return http.Response.bytes(
        utf8.encode('${media.group(1)} ${media.group(2)}'),
        200,
        headers: {'content-disposition': 'attachment; filename="${media.group(2)}"'},
      );
    }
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
    final metadataReply = metadata.handle(r, systems, books);
    if (metadataReply != null) return metadataReply;
    final compendiumReply = (compendium..installedPacks = catalogue.packs).handle(r);
    if (compendiumReply != null) return compendiumReply;
    final shelfReply =
        (shelf
              ..favorites = browse.favorites
              ..me = me)
            .handle(r, systems, books);
    if (shelfReply != null) return shelfReply;
    final system = RegExp(r'^/api/systems/([^/]+)$').firstMatch(path);
    if (system != null) {
      final id = Uri.decodeComponent(system.group(1)!);
      final match = systems.where((s) => s['id'] == id);
      if (match.isEmpty) return json({'detail': 'Not found'}, 404);
      return json({'children': [], ...match.first, 'books': []});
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
    final mark = RegExp(r'^/api/bookmarks(?:/([^/]+))?$').firstMatch(path);
    if (mark != null) {
      final body = r.body.isEmpty ? null : (jsonDecode(r.body) as Map).cast<String, Object?>();
      switch (r.method) {
        case 'POST':
          bookmarks.add({'id': 'k${bookmarks.length + 1}', 'label': null, ...body!});
          return json(bookmarks.last);
        case 'PATCH':
          final one = bookmarks.firstWhere((b) => b['id'] == mark.group(1));
          one['label'] = body!['label'];
          return json(one);
        case 'DELETE':
          bookmarks.removeWhere((b) => b['id'] == mark.group(1));
          return json({'status': 'ok'});
      }
      return json([
        for (final b in bookmarks)
          if (b['book_id'] == r.url.queryParameters['book_id']) b,
      ]);
    }
    // Images: none in tests, so covers and pages show their placeholders.
    return http.Response('', 404);
  }
}

/// A windowed app that opens only servers. The desktop app's own tests cover
/// folders on the computer.
const testHost = AppHost(userAgent: 'GrimoireTest/1', device: 'computer');

/// A phone app, as the tests' tall narrow screen shows it.
const phoneHost = AppHost(userAgent: 'GrimoireTest/1', device: 'phone', phone: true);

/// Builds the app against [servers] (keyed by host, or `scheme://host` to
/// answer on one scheme only) and [store], as [host]'s app, keeping its data in
/// [appDataDir] and reading PDFs with [pdfReader].
Widget testApp({
  required MemorySourceStore store,
  Map<String, FakeGrimoire> servers = const {},
  String appDataDir = '/nonexistent',
  PdfReader? pdfReader,
  AppHost host = testHost,
  List<Override> extra = const [],
  PickImportFile? pickImportFile,
  PickImage? pickImage,
  SaveBytes? saveBytes,
  SaveStream? saveStream,
  OpenUrl? openUrl,
  OpenFile? openFile,
  PickUploadFile? pickUploadFile,
  PickSheet? pickSheet,
  SheetFormEngine? sheetEngine,
  NoteDraftStore? noteDrafts,
  PickNoteFile? pickNoteFile,
  PickNoteFolder? pickNoteFolder,
  PickTemplateFile? pickTemplateFile,
  FakePlayers? players,
  MemorySoundboardStore? soundboards,
  MemoryLibraryPrefsStore? libraryPrefs,
  String? timeZone = 'America/Vancouver',
  // East of UTC, so a Monday morning is still Sunday there.
  Duration utcOffset = const Duration(hours: 9),
}) {
  final playerFactory = players ?? FakePlayers();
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
      appHostProvider.overrideWithValue(host),
      appDataDirProvider.overrideWithValue(appDataDir),
      if (pdfReader != null) pdfReaderProvider.overrideWithValue(pdfReader),
      if (pickImportFile != null) importFilePickerProvider.overrideWithValue(pickImportFile),
      if (pickImage != null) imagePickerProvider.overrideWithValue(pickImage),
      if (pickImage != null) iconPickerProvider.overrideWithValue(pickImage),
      if (saveBytes != null) saveBytesProvider.overrideWithValue(saveBytes),
      if (saveStream != null) saveStreamProvider.overrideWithValue(saveStream),
      if (openUrl != null) openUrlProvider.overrideWithValue(openUrl),
      if (openFile != null) openFileProvider.overrideWithValue(openFile),
      if (pickUploadFile != null) uploadFilePickerProvider.overrideWithValue(pickUploadFile),
      if (pickSheet != null) sheetPickerProvider.overrideWithValue(pickSheet),
      if (sheetEngine != null) sheetFormEngineProvider.overrideWithValue(sheetEngine),
      if (pickNoteFile != null) noteFilePickerProvider.overrideWithValue(pickNoteFile),
      if (pickNoteFolder != null) noteFolderPickerProvider.overrideWithValue(pickNoteFolder),
      if (pickTemplateFile != null) templateFilePickerProvider.overrideWithValue(pickTemplateFile),
      // Nothing plays sound in a test.
      trackPlayerFactoryProvider.overrideWithValue(playerFactory.make),
      soundboardStoreProvider.overrideWithValue(soundboards ?? MemorySoundboardStore()),
      localTimeZoneProvider.overrideWithValue(timeZone),
      utcOffsetProvider.overrideWithValue(utcOffset),
      noteDraftStoreProvider.overrideWithValue(noteDrafts ?? MemoryNoteDraftStore()),
      libraryPrefsStoreProvider.overrideWithValue(libraryPrefs ?? MemoryLibraryPrefsStore()),
      ...extra,
    ],
    child: const GrimoireApp(),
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

/// A phone-sized screen for the test.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(720, 1480);
  tester.view.devicePixelRatio = 2;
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

/// Note drafts kept in memory, as the app keeps them in its preferences.
class MemoryNoteDraftStore implements NoteDraftStore {
  final drafts = <String, NoteDraft>{};

  @override
  Future<NoteDraft?> read(String key) async => drafts[key];

  @override
  Future<void> write(String key, NoteDraft draft) async => drafts[key] = draft;

  @override
  Future<void> remove(String key) async => drafts.remove(key);
}

extension SavedList on MemoryLibraryPrefsStore {
  /// The one list's preferences saved, apart from who was signed in.
  Map<String, Object?> get savedList =>
      saved.entries.singleWhere((e) => !e.key.startsWith('user:')).value;
}

import 'dart:convert';

import 'package:http/http.dart' as http;

/// A system's compendium: content types with entries, linked packs and
/// sheets, browsed and searched as the server does.
class FakeCompendium {
  /// Content types by system id (CompendiumType JSON, less `entry_count`).
  final types = <String, List<Map<String, Object?>>>{};

  /// Entries by system id, then content type (CompendiumEntry JSON).
  final entries = <String, Map<String, List<Map<String, Object?>>>>{};

  /// Linked pack and sheet ids, by system id.
  final packs = <String, List<String>>{};
  final sheets = <String, List<String>>{};

  /// Packs installed on the server (the catalogue fake's), to name linked ones.
  List<Map<String, Object?>> installedPacks = const [];

  bool canEdit = true;

  /// Browse queries asked, as their query parameters.
  final browsed = <Map<String, String>>[];

  http.Response? handle(http.Request r) {
    final path = r.url.path;
    final q = r.url.queryParameters;
    final m = RegExp(r'^/api/systems/([^/]+)/compendium(?:/([^/]+))?(?:/([^/]+))?$')
        .firstMatch(path);
    if (m == null) return null;
    final id = Uri.decodeComponent(m.group(1)!);
    final second = m.group(2) == null ? null : Uri.decodeComponent(m.group(2)!);
    final third = m.group(3) == null ? null : Uri.decodeComponent(m.group(3)!);
    final byType = entries[id] ?? const {};
    if (second == null) return _json(_summary(id));
    if (second == 'links' && r.method == 'PUT') {
      final b = (jsonDecode(r.body) as Map).cast<String, Object?>();
      if (b['pack_ids'] != null) packs[id] = [for (final p in b['pack_ids']! as List) '$p'];
      if (b['sheet_ids'] != null) sheets[id] = [for (final p in b['sheet_ids']! as List) '$p'];
      return _json(_summary(id));
    }
    if (second == 'search') {
      final needle = (q['q'] ?? '').toLowerCase();
      return _json({
        'results': [
          for (final MapEntry(key: type, value: list) in byType.entries)
            for (final e in list)
              if ('${e['name']}'.toLowerCase().contains(needle))
                {
                  ...e,
                  'type_label': _type(id, type)?['label'] ?? type,
                  'systems': [
                    {'id': id, 'name': 'System'},
                  ],
                },
        ],
      });
    }
    final type = _type(id, second);
    if (type == null) return _json({'detail': 'Not found'}, 404);
    if (third != null) {
      final e = (byType[second] ?? const []).where((e) => e['entry_id'] == third).firstOrNull;
      if (e == null) return _json({'detail': 'Not found'}, 404);
      return _json({...e, 'type_definition': _typeOut(id, second)});
    }
    browsed.add(q);
    final search = (q['search'] ?? '').toLowerCase();
    final filters = {
      for (final e in q.entries)
        if (e.key.startsWith('filter[')) e.key.substring(7, e.key.length - 1): e.value,
    };
    final all = byType[second] ?? const [];
    final matched = [
      for (final e in all)
        if ('${e['name']}'.toLowerCase().contains(search) &&
            filters.entries.every((f) => '${(e['data'] as Map?)?[f.key]}' == f.value))
          e,
    ];
    final page = int.parse(q['page'] ?? '1');
    final size = int.parse(q['page_size'] ?? '50');
    final facets = <String, List<Map<String, Object?>>>{};
    for (final field in (type['filter_fields'] as List? ?? const [])) {
      final counts = <String, int>{};
      for (final e in matched) {
        final v = (e['data'] as Map?)?[field];
        if (v != null) counts['$v'] = (counts['$v'] ?? 0) + 1;
      }
      facets['$field'] = [
        for (final c in counts.entries) {'value': c.key, 'count': c.value},
      ];
    }
    return _json({
      'content_type': _typeOut(id, second),
      'entries': matched.skip((page - 1) * size).take(size).toList(),
      'filters_available': facets,
      'filters_without_parent': const {},
      'page': page,
      'page_size': size,
      'total': matched.length,
    });
  }

  Map<String, Object?>? _type(String system, String name) =>
      (types[system] ?? const []).where((t) => t['name'] == name).firstOrNull;

  Map<String, Object?> _typeOut(String system, String name) => {
    ..._type(system, name)!,
    'entry_count': (entries[system]?[name] ?? const []).length,
  };

  Map<String, Object?> _summary(String id) => {
    'system_id': id,
    'can_edit': canEdit,
    'content_types': [for (final t in types[id] ?? const []) _typeOut(id, '${t['name']}')],
    'packs': [
      for (final p in packs[id] ?? const <String>[])
        {
          'pack_id': p,
          'name': installedPacks.where((x) => x['pack_id'] == p).firstOrNull?['name'] ?? p,
          'attribution': 'Made by someone',
          'license': 'CC BY 4.0',
          'installed': installedPacks.any((x) => x['pack_id'] == p),
          'entry_count': 0,
        },
    ],
    'sheets': [
      for (final s in sheets[id] ?? const <String>[])
        {'schema_id': s, 'name': s, 'available': true},
    ],
  };

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

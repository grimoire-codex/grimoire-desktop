// Checks this package's formula engine against a running Grimoire server on
// real sheets: installs each sheet in a community-add-ons checkout, makes a
// character two ways (defaults, and every field filled), and compares the
// server's computed values and validators with SheetEvaluator's.
//
//   dart run tool/sheet_parity_check.dart <server> <user> <password> <character-sheets dir>
//
// Writes to the server: one installed sheet and two characters per sheet
// (the characters are deleted afterwards). Use a throwaway server.
import 'dart:convert';
import 'dart:io';

import 'package:grimoire_client/grimoire_client.dart';

Future<void> main(List<String> args) async {
  if (args.length != 4) {
    stderr.writeln('usage: dart run tool/sheet_parity_check.dart <server> <user> <password> <dir>');
    exit(64);
  }
  final client = GrimoireClient(baseUrl: normalizeServerUrl(args[0]));
  await client.login(args[1], args[2]);
  var failures = 0;
  final dirs = Directory(args[3]).listSync().whereType<Directory>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final dir in dirs) {
    final id = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final json = File('${dir.path}/$id.json');
    if (!json.existsSync()) continue;
    String? read(String name) {
      final f = File('${dir.path}/$name');
      return f.existsSync() ? f.readAsStringSync() : null;
    }

    try {
      await client.installCharacterSchema(
        jsonDecode(json.readAsStringSync()) as Map<String, Object?>,
        layout: read('$id.html'),
        styles: read('$id.css'),
        mobileLayout: read('$id.mobile.html'),
        mobileStyles: read('$id.mobile.css'),
      );
    } on GrimoireException catch (e) {
      stdout.writeln('skip $id: install refused (${e.message})');
      continue;
    }
    final document = (await client.characterSchema(id)).document!;
    for (final variant in ['defaults', 'filled']) {
      final created = await client.createCharacter(id, name: 'Parity $variant');
      var detail = created;
      if (variant == 'filled') {
        detail = await client.updateCharacter(created.id, data: _filled(document));
      }
      final local = SheetEvaluator(document, detail.data ?? {}, entries: detail.entries);
      final diffs = <String>[];
      final server = detail.computed ?? {};
      for (final name in {...server.keys, ...local.computed.keys}) {
        if (!_same(server[name], local.computed[name])) {
          diffs.add(
            '$name: server=${jsonEncode(server[name])} local=${jsonEncode(local.computed[name])}',
          );
        }
      }
      final serverRules = [for (final v in detail.validators ?? <ValidatorResult>[]) v.rule]
        ..sort();
      final localRules = [for (final v in local.validators()) v.rule]..sort();
      if (jsonEncode(serverRules) != jsonEncode(localRules)) {
        diffs.add('validators: server=$serverRules local=$localRules');
      }
      await client.deleteCharacter(created.id);
      final total = server.length;
      if (diffs.isEmpty) {
        stdout.writeln(
          'ok   $id ($variant): $total computed values, ${serverRules.length} validators fired',
        );
      } else {
        failures++;
        stdout.writeln('FAIL $id ($variant): ${diffs.length} differences');
        for (final d in diffs.take(8)) {
          stdout.writeln('       $d');
        }
      }
    }
  }
  client.close();
  stdout.writeln(failures == 0 ? '\nAll sheets agree.' : '\n$failures sheet runs differ.');
  exit(failures == 0 ? 0 : 1);
}

/// Every field given a value, so formulas run on something other than defaults.
Map<String, Object?> _filled(Map<String, Object?> document) {
  final fields = (document['fields'] as Map?)?.cast<String, Object?>() ?? {};
  final data = <String, Object?>{};
  var n = 0;
  fields.forEach((name, def) {
    if (def is! Map) return;
    n++;
    final options = (def['options'] as List?)?.map((o) => o is Map ? o['value'] : o).toList();
    switch (def['type']) {
      case 'number':
        data[name] = 3 + n % 15;
      case 'checkbox':
        data[name] = n.isEven;
      case 'text' || 'textarea':
        data[name] = 'Text $n';
      case 'select' when options != null && options.isNotEmpty:
        data[name] = options[n % options.length];
      case 'multiselect' when options != null && options.isNotEmpty:
        data[name] = options.take(2).toList();
      case 'list':
        final columns = (def['columns'] as List?)?.cast<Map<String, Object?>>() ?? [];
        data[name] = [
          for (var r = 0; r < 2; r++)
            {
              for (final c in columns)
                c['key']! as String: switch (c['type']) {
                  'number' => r + 2,
                  'checkbox' => r == 0,
                  _ => 'Row $r',
                },
            },
        ];
    }
  });
  return data;
}

bool _same(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  return jsonEncode(a) == jsonEncode(b);
}

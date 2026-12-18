// What picking an entry does to the rest of a character: a port of the web
// app's onPick.tsx.
//
// A content_ref field may carry `on_pick` rules: picking a background grants
// its skills and origin feat, picking a class asks for its skill choices. The
// rules are data in the sheet, so this engine knows nothing about any game.
//
// Everything a pick adds is recorded under `_granted[field]`, which is what
// lets re-picking take it back off: switch Acolyte for Sage and the Acolyte's
// skills go. Only what a pick actually *added* is recorded, so a skill the
// player already had is never removed by changing their mind about something
// else. Nothing here locks a value: the player can still edit anything.

import '../generated/models.g.dart' show ResolvedEntry;
import 'entry_rows.dart';
import 'sheet.dart' show Json;
import 'values.dart';

const grantedKey = '_granted';

/// A choice a pick still asks the player to make: "choose 2 skills".
class PickChoice {
  const PickChoice({
    required this.source,
    required this.target,
    required this.count,
    required this.options,
    this.label = '',
  });

  /// The content_ref field whose pick asked.
  final String source;

  /// The multiselect the chosen values go into.
  final String target;
  final int count;
  final List<String> options;
  final String label;

  @override
  String toString() => 'PickChoice($source -> $target, $count of $options)';
}

/// What a pick changes: the data to write, the choices still to make, and
/// the sheet prompts it opens (by name).
class PickPlan {
  const PickPlan({required this.patch, required this.choices, required this.prompts});

  final Json patch;
  final List<PickChoice> choices;
  final List<String> prompts;
}

/// Resolves entry ids against the catalog, in one request.
typedef EntryLookup = Future<Map<String, ResolvedEntry>> Function(List<String> ids);

/// A value as JavaScript's `String()` writes it, which is what the web app
/// compares grants and options by.
String jsString(Object? v) => switch (v) {
  null => '',
  String s => s,
  bool b => b ? 'true' : 'false',
  num n => toText(n),
  List<Object?> l => l.map((e) => e == null ? '' : jsString(e)).join(','),
  _ => '[object Object]',
};

bool _jsTruthy(Object? v) => switch (v) {
  null => false,
  bool b => b,
  num n => n != 0 && !n.isNaN,
  String s => s.isNotEmpty,
  _ => true,
};

/// A property read off an entry as a list: a real list item for item, or
/// comma-separated text. An object (a content_list's row, an `entry` step's
/// answer) is read by [key] (its `_ref` for an id, its `name` for a name); one
/// object on its own is a list of one. A number is not: a formula reads a
/// missing property as 0, which would grant an entry "0".
///
/// [slots] keeps the empty items of comma-separated text, for a list paired
/// with another by position.
List<String> asList(Object? value, {String key = '_ref', bool slots = false}) {
  String read(Object? item) {
    if (item is Map) return item[key] == null ? '' : jsString(item[key]);
    return jsString(item);
  }

  if (value is List) return value.map(read).toList();
  if (value is String) {
    final items = value.split(',').map((item) => item.trim()).toList();
    return slots
        ? (items.any((i) => i.isNotEmpty) ? items : [])
        : items.where((i) => i.isNotEmpty).toList();
  }
  if (value is Map) {
    final one = read(value);
    return one.isEmpty ? [] : [one];
  }
  return [];
}

List<String> _optionValues(Json? definition) => [
  for (final option in (definition?['options'] as List?) ?? const [])
    option is Map ? jsString(option['value']) : jsString(option),
];

/// Two keys a list row is matched by, compared trimmed and in any case.
bool sameKey(Object? a, Object? b) =>
    jsString(a).trim().toLowerCase() == jsString(b).trim().toLowerCase();

/// The key a content-list row is recorded under: a reference's id, a
/// freeform entry's name; null for anything else.
String? rowKey(Object? value) {
  if (value is! Map) return null;
  if (value['_ref'] != null) return jsString(value['_ref']);
  return _jsTruthy(value['_inline']) ? jsString(value['name']) : null;
}

// Exact: a record holds the key of the very row it added, so taking it back
// never reaches a row the player added by hand that differs only in case.
bool _matchesKey(Object? value, String key) {
  final own = rowKey(value);
  return own != null && own == key;
}

List<Object?> _currentList(Json? data, Json patch, String target) {
  final value = patch.containsKey(target) ? patch[target] : data?[target];
  return value is List ? [...value] : [];
}

/// Adds granted values to a multiselect, or granted entries to a content
/// list, skipping any it already holds; [record] hears each one added.
///
/// [pairs] are `(id, name)`: a multiselect takes the ids among its options
/// (any id when it has none); a content list takes a reference when the
/// catalog really has the id *as its content type*, otherwise a freeform
/// entry named `name` (or the id) with the [carried] values. A row added to a
/// content list starts its per-entry fields as one added by hand does.
///
/// Returns the new list, or null for any other kind of field.
List<Object?>? grantInto({
  required Json definition,
  required List<Object?> list,
  required List<(String, String)> pairs,
  Json carried = const {},
  Map<String, ResolvedEntry> resolved = const {},
  required void Function(String key) record,
  Json Function()? sheet,
}) {
  if (definition['type'] == 'multiselect') {
    final allowed = _optionValues(definition).toSet();
    for (final (value, _) in pairs) {
      if (value.isEmpty ||
          (allowed.isNotEmpty && !allowed.contains(value)) ||
          list.contains(value)) {
        continue;
      }
      list.add(value);
      record(value);
    }
    return list;
  }
  if (definition['type'] != 'content_list') return null;
  Json start(Json item, Json? entry) =>
      startEntryRow(definition, item, entry, sheet ?? () => const {});
  for (final (id, name) in pairs) {
    final found = id.isNotEmpty ? resolved[id] : null;
    // A reference only when the catalog has this id as this type: resolve
    // does not filter by type, and a feat and a spell may share an id.
    if (found != null && !found.missing && found.contentType == definition['content_type']) {
      if (!list.any((item) => _matchesKey(item, id))) {
        final source = found.source;
        final item = <String, Object?>{
          '_ref': id,
          if (source != null && source.isNotEmpty) '_source': source,
        };
        final data = found.data;
        final entry = data == null
            ? null
            : <String, Object?>{...data, 'name': found.name.isEmpty ? null : found.name};
        list.add(start(item, entry));
        record(id);
      }
    } else if (name.isNotEmpty || id.isNotEmpty) {
      final label = name.isNotEmpty ? name : id;
      if (!list.any((item) => _matchesKey(item, label))) {
        list.add(start({'_inline': true, ...carried, 'name': label}, null));
        record(label);
      }
    }
  }
  return list;
}

/// Works out what picking [entry] into content_ref [field] changes, against
/// the character's [data] *before* the pick. [entry] is the picked entry's
/// own properties, or null when the pick was cleared. [lookup] resolves the
/// ids a grant names, so it becomes a reference only when the catalog really
/// has it. [sheet] is read only for a granted row's per-entry `default_from`.
Future<PickPlan> planPick({
  required Json document,
  required Json? data,
  required String field,
  required Json? entry,
  EntryLookup? lookup,
  Json Function()? sheet,
}) async {
  final fields = (document['fields'] as Json?) ?? const {};
  final rawRules = (fields[field] as Json?)?['on_pick'];
  final rules = [
    if (rawRules is List)
      for (final r in rawRules)
        if (r is Json) r,
  ];
  final patch = <String, Object?>{};
  final choices = <PickChoice>[];
  final prompts = <String>[];

  final granted = <String, Object?>{...?(data?[grantedKey] as Json?)};
  final previous = granted[field] is Json ? granted[field]! as Json : const <String, Object?>{};
  final hadGrants = previous.isNotEmpty;
  granted.remove(field);

  // Take back whatever the previous pick added.
  for (final MapEntry(key: target, value: keys) in previous.entries) {
    final remove = {for (final k in keys is List ? keys : const []) jsString(k)};
    final list = _currentList(data, patch, target);
    final targetType = (fields[target] as Json?)?['type'];
    patch[target] = targetType == 'content_list'
        ? list.where((item) => !remove.any((key) => _matchesKey(item, key))).toList()
        : list.where((value) => !remove.contains(jsString(value))).toList();
  }

  final recorded = <String, List<String>>{};
  void record(String target, String key) => (recorded[target] ??= []).add(key);

  if (entry != null && rules.isNotEmpty) {
    // Resolved up front, in one request, for every reference any rule grants.
    final wanted = <String>[];
    for (final rule in rules) {
      final grant = rule['grant'];
      if (grant is! String || grant.isEmpty) continue;
      final ref = rule['ref'];
      if (ref is String && ref.isNotEmpty && _jsTruthy(entry[ref])) {
        wanted.add(jsString(entry[ref]));
      }
      final from = rule['from'];
      if (from is String &&
          from.isNotEmpty &&
          (fields[grant] as Json?)?['type'] == 'content_list') {
        wanted.addAll(asList(entry[from]).where((id) => id.isNotEmpty));
      }
    }
    var resolved = <String, ResolvedEntry>{};
    if (wanted.isNotEmpty && lookup != null) {
      try {
        resolved = await lookup(wanted);
      } catch (_) {
        // No catalog to ask is the same as the catalog not having it: the
        // grant falls back to a named entry rather than failing the pick.
      }
    }

    for (final rule in rules) {
      final prompt = rule['prompt'];
      if (prompt is String && prompt.isNotEmpty) {
        prompts.add(prompt);
        continue;
      }
      final grant = rule['grant'];
      if (grant is String && grant.isNotEmpty) {
        final definition = fields[grant];
        if (definition is! Json) continue;
        final carried = <String, Object?>{
          for (final MapEntry(key: to, value: from)
              in ((rule['carry'] as Json?) ?? const {}).entries)
            if (entry.containsKey('$from') && entry['$from'] != null) to: entry['$from'],
        };
        // One entry (`ref`/`name`) or several (`from`, with `names` in the
        // same order to fall back to).
        final namesKey = rule['names'];
        final hasNames = namesKey is String && namesKey.isNotEmpty;
        final names = hasNames
            ? asList(entry[namesKey], key: 'name', slots: true)
            : const <String>[];
        final from = rule['from'];
        final List<(String, String)> pairs;
        if ((from is String && from.isNotEmpty) || definition['type'] == 'multiselect') {
          final ids = asList(from is String ? entry[from] : null, slots: hasNames);
          pairs = [for (final (i, id) in ids.indexed) (id, i < names.length ? names[i] : '')];
        } else {
          final ref = rule['ref'];
          final name = rule['name'];
          pairs = [
            (
              ref is String && ref.isNotEmpty ? jsString(entry[ref]) : '',
              name is String && name.isNotEmpty ? jsString(entry[name]) : '',
            ),
          ];
        }
        final list = grantInto(
          definition: definition,
          list: _currentList(data, patch, grant),
          pairs: pairs,
          carried: carried,
          resolved: resolved,
          record: (key) => record(grant, key),
          sheet: sheet,
        );
        if (list != null) patch[grant] = list;
        continue;
      }
      final choose = rule['choose'];
      if (choose is String && choose.isNotEmpty) {
        final definition = fields[choose];
        if (definition is! Json) continue;
        final allowed = _optionValues(definition).toSet();
        final from = rule['from'];
        final options = asList(from is String ? entry[from] : null)
            .where(allowed.contains)
            .toList();
        final count = rule['count'];
        final raw = count is String
            ? toNumber(entry[count])
            : (count == null ? 1 : toNumber(count));
        final n = raw.isFinite ? raw : 0;
        if (n > 0 && options.isNotEmpty) {
          choices.add(
            PickChoice(
              source: field,
              target: choose,
              // Picks go on while fewer than the count are made: 1.5 allows two.
              count: n.ceil(),
              options: options,
              label: rule['label'] is String ? rule['label']! as String : '',
            ),
          );
        }
      }
    }
  }

  if (recorded.isNotEmpty) granted[field] = recorded;
  if (hadGrants || recorded.isNotEmpty) patch[grantedKey] = granted;
  return PickPlan(patch: patch, choices: choices, prompts: prompts);
}

/// The values a player chose in a [choice], applied to [data]: recorded under
/// the pick that asked, so re-picking takes the chosen values back off too.
Json applyChoice(Json? data, PickChoice choice, List<String> picked) {
  final current = data?[choice.target];
  final list = current is List ? [...current] : <Object?>[];
  final added = <Object?>[];
  for (final value in picked) {
    if (list.contains(value)) continue;
    list.add(value);
    added.add(value);
  }
  final granted = <String, Object?>{...?(data?[grantedKey] as Json?)};
  final fromSource = <String, Object?>{...?(granted[choice.source] as Json?)};
  fromSource[choice.target] = [...?(fromSource[choice.target] as List?), ...added];
  granted[choice.source] = fromSource;
  return {choice.target: list, grantedKey: granted};
}

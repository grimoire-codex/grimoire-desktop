import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:grimoire_client/grimoire_client.dart';

/// Where saving a character's edits stands.
enum SaveState { saved, pending, saving, retrying, failed }

/// One open character: its sheet, its values, and its edits on their way to the server.
///
/// Saving follows the web app: edits collect as a patch of top-level keys
/// (plus keys to unset), go out 600 ms after the last one, one save at a time,
/// and the server's stored values come back with any newer edits laid on top.
/// A save that can be retried (offline, a 5xx, an expired token being
/// refreshed, rate limiting) puts its edits back and tries again.
class SheetController extends ChangeNotifier {
  SheetController({required this.client, required this.characterId});

  final GrimoireClient client;
  final String characterId;

  static const debounce = Duration(milliseconds: 600);

  CharacterDetail? detail;

  /// The sheet's document; null while loading, or when the sheet is gone.
  Json? document;

  /// The character's stored values, with unsaved edits applied.
  Json data = {};
  Object? loadError;
  bool loading = true;

  SaveState saveState = SaveState.saved;
  String? saveError;

  final _patch = <String, Object?>{};
  final _unset = <String>{};
  Timer? _timer;
  Future<void>? _saving;
  var _retryDelay = const Duration(seconds: 2);
  bool _disposed = false;

  SheetEvaluator? _evaluator;

  /// Entries the player just picked, laid over the resolved ones until the
  /// next save brings them back from the server. Without it a value derived
  /// from a pick would lag it by a round trip.
  final _picked = <String, Json>{};

  /// The catalog entries the character's references point at, keyed by id.
  Json get entries => {...?detail?.entries, ..._picked};

  /// The sheet worked out against the current values (recomputed after each edit).
  SheetEvaluator get sheet =>
      _evaluator ??= SheetEvaluator(document ?? const {}, data, entries: entries);

  bool get editable => detail?.editable ?? false;

  Json get fields => (document?['fields'] as Json?) ?? const {};

  Json? fieldDef(String name) => fields[name] as Json?;

  /// What a `content_ref`/`content_list` field definition picks from: the
  /// content type as this sheet declares it.
  Json? contentTypeOf(Json def) {
    final types = document?['content_types'];
    final type = def['content_type'];
    return types is Json && types[type] is Json ? types[type]! as Json : null;
  }

  Future<void> load() async {
    loading = true;
    loadError = null;
    _notify();
    try {
      final d = await client.character(characterId);
      Json? doc;
      if (!d.schemaMissing) doc = (await client.characterSchema(d.schemaRef)).document;
      detail = d;
      document = doc;
      data = Map.of(d.data ?? const {});
      _evaluator = null;
    } catch (e) {
      loadError = e;
    } finally {
      loading = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------- edits

  /// Sets top-level field [name] (or `_overrides`) to [value].
  ///
  /// A change the player makes is followed by the field's `on_change`; one
  /// the sheet makes itself ([written]: an action's, a rule's) is not, so one
  /// change can't set off another.
  void set(String name, Object? value, {bool written = false}) {
    data = {...data, name: value};
    _patch[name] = value;
    _unset.remove(name);
    _changed();
    if (!written) _afterEdit(name);
  }

  // ------------------------------------------------- on_change and actions

  /// A typed field's `on_change` waits for a pause in the typing, so "12"
  /// runs it once, not once for "1" and again for "12". It is shorter than
  /// the save's wait, so its writes go out with the edit that set it off.
  static const onChangeDelay = Duration(milliseconds: 400);
  static const _typedFields = {'text', 'number', 'textarea'};
  final _followUps = <String, Timer>{};

  void _afterEdit(String name) {
    if (onChangeAction(document, name) == null) return;
    if (_typedFields.contains(fieldDef(name)?['type'] ?? 'text')) {
      _followUps.remove(name)?.cancel();
      _followUps[name] = Timer(onChangeDelay, () {
        _followUps.remove(name);
        _followUp(name);
      });
    } else {
      _followUp(name);
    }
  }

  /// Field [name]'s `on_change`, read against the sheet with its new value.
  /// Its writes are saved as they are, without an `on_change` of their own.
  void _followUp(String name) {
    final action = onChangeAction(document, name);
    if (action == null) return;
    final patch = planAction(
      action,
      document: document,
      data: data,
      context: sheet.scope,
      entries: entries,
    );
    if (patch.isNotEmpty) _setAll(patch);
    _opened(actionPrompts(action));
  }

  /// Runs every `on_change` still waiting for the typing to stop.
  void _runWaitingFollowUps() {
    for (final name in [..._followUps.keys]) {
      _followUps.remove(name)!.cancel();
      _followUp(name);
    }
  }

  /// Whether the sheet's action [name] can run in the app: it exists, and it
  /// opens none of the sheet's prompts, which the app can't show yet.
  bool canRunAction(String name) {
    final action = findAction(document, name);
    return action != null && actionPrompts(action).isEmpty;
  }

  /// Presses the sheet's action [name]: every step is worked out against the
  /// sheet as it stands, and the writes are saved like any edit. A content
  /// pick it writes is followed up by that field's `on_pick`; no write sets
  /// off an `on_change`.
  void runAction(String name) {
    final action = findAction(document, name);
    if (action == null || !editable) return;
    _runWaitingFollowUps();
    final patch = planAction(
      action,
      document: document,
      data: data,
      context: sheet.scope,
      entries: entries,
    );
    final picks = <String, Object?>{};
    final writes = <String, Object?>{};
    for (final MapEntry(:key, :value) in patch.entries) {
      (fieldDef(key)?['type'] == 'content_ref' ? picks : writes)[key] = value;
    }
    if (writes.isNotEmpty) _setAll(writes);
    for (final MapEntry(:key, :value) in picks.entries) {
      unawaited(pick(key, value is Json ? value : null, written: true));
    }
    _opened(actionPrompts(action));
  }

  void _opened(List<String> prompts) {
    if (prompts.isEmpty) return;
    openedPrompts = [...openedPrompts, ...prompts];
    _notify();
  }

  /// Hands [name] back to its `default_from` (or default).
  void reset(String name) {
    data = Map.of(data)..remove(name);
    _patch.remove(name);
    _unset.add(name);
    _changed();
  }

  /// Whether the player has set [name] themselves (a `default_from` field
  /// shows a reset button then).
  bool isSet(String name) => data.containsKey(name);

  /// A list field's stored rows, for editing. Not the evaluated rows: those
  /// have `default_from` cells worked out, and storing them would freeze the
  /// derived values. Draw from `sheet.context` instead.
  List<Json> rows(String listField) {
    final v = data.containsKey(listField) ? data[listField] : fieldDef(listField)?['default'];
    return [
      if (v is List)
        for (final r in v)
          if (r is Json) r,
    ];
  }

  void setCell(String listField, int index, String key, Object? value) {
    final list = rows(listField);
    if (index < 0 || index >= list.length) return;
    list[index] = {...list[index], key: value};
    set(listField, list);
  }

  void addRow(String listField) {
    final def = fieldDef(listField);
    final columns = (def?['columns'] as List?)?.whereType<Json>() ?? const <Json>[];
    final row = <String, Object?>{
      for (final c in columns)
        c['key']! as String: c.containsKey('default') && c['default_from'] == null
            ? c['default']
            : emptyValueFor(c['type'] as String?),
    };
    set(listField, [...rows(listField), row]);
  }

  void removeRow(String listField, int index) {
    final list = rows(listField);
    if (index < 0 || index >= list.length) return;
    set(listField, list..removeAt(index));
  }

  void moveRow(String listField, int index, int delta) {
    final list = rows(listField);
    final to = index + delta;
    if (index < 0 || index >= list.length || to < 0 || to >= list.length) return;
    final row = list.removeAt(index);
    list.insert(to, row);
    set(listField, list);
  }

  /// A per-entry note (`_per`) on the [index]th entry of a content list.
  void setPerEntry(String field, int index, String key, Object? value) {
    final v = data[field];
    final list = v is List ? [...v] : <Object?>[];
    if (index < 0 || index >= list.length || list[index] is! Json) return;
    final entry = Map<String, Object?>.of(list[index]! as Json);
    final per = Map<String, Object?>.of((entry['_per'] as Json?) ?? const {});
    per[key] = value;
    entry['_per'] = per;
    list[index] = entry;
    set(field, list);
  }

  /// Choices picks still ask the player to make ("choose 2 skills"), first first.
  List<PickChoice> choices = const [];

  /// Sheet prompts picks, actions and `on_change` steps opened. The app
  /// doesn't show sheet prompts yet; no community sheet uses one.
  List<String> openedPrompts = const [];

  /// Why the last pick's rules couldn't run, until the next pick.
  String? pickError;

  /// Bumped by every pick, so a slow lookup for an older one is dropped.
  var _pickGeneration = 0;

  /// Picks [value] for content_ref [field] (a reference, a freeform entry, or
  /// null to clear) and follows its `on_pick` rules: what the old pick granted
  /// is taken back, the new one's grants are added, and its choices queue up.
  ///
  /// [entry] is the picked catalog entry's own properties, when the picker has
  /// them; otherwise a freeform entry is its own, and a reference is resolved.
  Future<void> pick(String field, Json? value, {Json? entry, bool written = false}) async {
    final def = fieldDef(field);
    if (def == null) return;
    final ref = value?['_ref'];
    if (ref is String && entry != null) _picked[ref] = entry;
    set(field, coerceValue(def, value, document?['content_types'] as Json?), written: written);
    final generation = ++_pickGeneration;
    pickError = null;
    final rules = def['on_pick'];
    try {
      var picked = entry;
      if (picked == null && value != null) {
        if (value['_inline'] == true) {
          picked = value;
        } else if (ref is String && ref.isNotEmpty) {
          await _lookup([ref]);
          if (_disposed || generation != _pickGeneration) return;
          picked = _picked[ref];
        }
      }
      if (rules is! List || rules.isEmpty) return;
      final plan = await planPick(
        document: document ?? const {},
        data: data,
        field: field,
        entry: picked,
        lookup: _lookup,
        sheet: () => sheet.scope,
      );
      if (_disposed || generation != _pickGeneration) return;
      if (plan.patch.isNotEmpty) _setAll(plan.patch);
      // A new pick replaces whatever the last one from this field still asked.
      choices = [...choices.where((c) => c.source != field), ...plan.choices];
      openedPrompts = [...openedPrompts, ...plan.prompts];
      _notify();
    } on GrimoireException catch (e) {
      // A pick that couldn't be followed up is still a pick: it is saved, and
      // the player can add what it would have granted by hand.
      pickError = "Couldn't follow up the pick: ${e.message}";
      _notify();
    }
  }

  Future<Map<String, ResolvedEntry>> _lookup(List<String> ids) async {
    final schema = detail?.schemaRef;
    if (schema == null || ids.isEmpty) return const {};
    final found = (await client.resolveContent(schema, ids)).entries;
    // What a pick grants shows by name straight away, not after the save.
    for (final MapEntry(:key, value: e) in found.entries) {
      if (!e.missing) _picked[key] = {...?e.data, 'name': e.name.isEmpty ? null : e.name};
    }
    _evaluator = null;
    return found;
  }

  /// Applies the values chosen for the first queued choice.
  void confirmChoice(List<String> picked) {
    if (choices.isEmpty) return;
    final choice = choices.first;
    choices = choices.sublist(1);
    _setAll(applyChoice(data, choice, picked));
  }

  /// Puts the first queued choice off; the player can still make it by hand.
  void skipChoice() {
    if (choices.isEmpty) return;
    choices = choices.sublist(1);
    _notify();
  }

  /// Sets several top-level keys as one edit.
  void _setAll(Json patch) {
    data = {...data, ...patch};
    _patch.addAll(patch);
    _unset.removeAll(patch.keys);
    _changed();
  }

  /// Lays a freshly picked catalog entry over the resolved ones, so the sheet
  /// reads it straight away rather than after the save comes back.
  void rememberEntry(String ref, Json entry) {
    _picked[ref] = entry;
    _evaluator = null;
  }

  void removeEntry(String field, int index) {
    final v = data[field];
    if (v is! List || index < 0 || index >= v.length) return;
    set(field, [...v]..removeAt(index));
  }

  /// The player's own value for computed [name], replacing its formula.
  void setOverride(String name, Object? value) {
    final overrides = Map<String, Object?>.of((data[overridesKey] as Json?) ?? const {});
    overrides[name] = value;
    set(overridesKey, overrides); // `_overrides` is always sent whole
  }

  void clearOverride(String name) {
    final overrides = Map<String, Object?>.of((data[overridesKey] as Json?) ?? const {});
    if (overrides.remove(name) == null) return;
    set(overridesKey, overrides);
  }

  bool isOverridden(String name) {
    final o = data[overridesKey];
    return o is Json && o.containsKey(name);
  }

  Future<void> rename(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == detail?.name) return;
    await _flushNow();
    detail = await client.updateCharacter(characterId, name: trimmed);
    data = {...(detail!.data ?? const {}), ..._patch}..removeWhere((k, _) => _unset.contains(k));
    _evaluator = null;
    _notify();
  }

  /// Replaces the character after something saved outside the edit queue
  /// (a portrait, an image field).
  Future<void> refresh() async {
    await _flushNow();
    final d = await client.character(characterId);
    detail = d;
    data = {...(d.data ?? const {}), ..._patch}..removeWhere((k, _) => _unset.contains(k));
    _evaluator = null;
    _notify();
  }

  // --------------------------------------------------------------- saving

  void _changed() {
    _evaluator = null;
    saveState = SaveState.pending;
    saveError = null;
    _timer?.cancel();
    _timer = Timer(debounce, _flush);
    _notify();
  }

  /// Saves now and waits, for actions that must see the stored state.
  Future<void> _flushNow() async {
    _runWaitingFollowUps();
    _timer?.cancel();
    while (_saving != null || _patch.isNotEmpty || _unset.isNotEmpty) {
      if (_saving != null) {
        await _saving;
      } else {
        await _flush();
      }
      if (saveState == SaveState.failed || saveState == SaveState.retrying) break;
    }
  }

  Future<void> _flush() {
    if (_saving != null) return _saving!; // the next one goes out when this ends
    if (_patch.isEmpty && _unset.isEmpty) return Future.value();
    return _saving = _save().whenComplete(() {
      _saving = null;
      if ((_patch.isNotEmpty || _unset.isNotEmpty) && saveState != SaveState.retrying) {
        _timer?.cancel();
        _timer = Timer(Duration.zero, _flush);
      }
    });
  }

  Future<void> _save() async {
    final patch = Map<String, Object?>.of(_patch);
    final unset = Set<String>.of(_unset);
    _patch.clear();
    _unset.clear();
    saveState = SaveState.saving;
    _notify();
    try {
      final saved = await client.updateCharacter(
        characterId,
        data: patch.isEmpty ? null : patch,
        unset: unset.toList(),
      );
      detail = saved;
      // The server's values, with anything edited since this save went out on top.
      data = {...(saved.data ?? const {}), ..._patch}..removeWhere((k, _) => _unset.contains(k));
      _evaluator = null;
      _retryDelay = const Duration(seconds: 2);
      saveState = _patch.isEmpty && _unset.isEmpty ? SaveState.saved : SaveState.pending;
      saveError = null;
    } on GrimoireException catch (e) {
      if (_retryable(e)) {
        // Put the edits back under anything newer, and try again later.
        for (final entry in patch.entries) {
          if (!_patch.containsKey(entry.key) && !_unset.contains(entry.key)) {
            _patch[entry.key] = entry.value;
          }
        }
        for (final key in unset) {
          if (!_patch.containsKey(key)) _unset.add(key);
        }
        saveState = SaveState.retrying;
        saveError = e.isNetwork ? "Can't reach the server - your changes are kept" : e.message;
        _timer?.cancel();
        _timer = Timer(_retryDelay, () {
          saveState = SaveState.pending;
          _flush();
        });
        final next = _retryDelay * 2;
        _retryDelay = next > const Duration(seconds: 30) ? const Duration(seconds: 30) : next;
      } else {
        saveState = SaveState.failed;
        saveError = e.message;
      }
    } finally {
      _notify();
    }
  }

  static bool _retryable(GrimoireException e) {
    final s = e.statusCode;
    return s == null || s >= 500 || s == 401 || s == 408 || s == 429;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Sends anything unsaved before the screen goes away.
  @override
  void dispose() {
    _disposed = true;
    _runWaitingFollowUps(); // their writes join the last save
    _timer?.cancel();
    if (_patch.isNotEmpty || _unset.isNotEmpty) unawaited(_save().catchError((_) {}));
    super.dispose();
  }
}

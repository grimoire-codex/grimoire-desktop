import 'dart:async';
import 'dart:convert';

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
      _openStartPrompt();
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

  void _opened(List<String> names) {
    if (names.isEmpty) return;
    prompts = [...prompts, for (final name in names) PromptRequest(prompt: name)];
    _notify();
  }

  // ------------------------------------------------------------ prompts

  /// The sheet's prompts waiting to be asked, after any choice: a level's hit
  /// points and feat, a background's ability increases.
  List<PromptRequest> prompts = const [];

  /// The prompts confirmed since the queue was last empty, latest last, so
  /// Back can take one back.
  final _chain = <_Confirmed>[];

  /// Prompts still being confirmed: their picks and grants waiting on the
  /// catalog. The next prompt waits for them, so it reads the sheet they left.
  var _settling = 0;

  /// The prompt last confirmed, put off or gone back from: a second click
  /// before the next one shows does nothing.
  PromptRequest? _handled;

  PromptRequest? _sheetFor;
  Json _promptSheet = const {};
  var _started = false;

  /// The prompt to ask now, once no choice is waiting.
  PromptRequest? get currentPrompt =>
      choices.isEmpty && _settling == 0 ? prompts.firstOrNull : null;

  /// The sheet as the current prompt's formulas read it: as it stood when
  /// the prompt opened.
  Json get promptSheet {
    final current = currentPrompt;
    if (current == null) return const {};
    if (!identical(current, _sheetFor)) {
      _sheetFor = current;
      _promptSheet = sheet.scope;
    }
    return _promptSheet;
  }

  /// Whether Back from the current prompt's first page has a prompt to take back.
  bool get canGoBack => _chain.isNotEmpty;

  /// The prompts the player put off, kept with the character.
  List<PromptRequest> get putOffPrompts => pendingPrompts(data);

  /// Opens one of the sheet's prompts, after whatever is waiting.
  void openPrompt(PromptRequest request) {
    if (!editable) return;
    prompts = [...prompts, request];
    _notify();
  }

  // A sheet's start prompt (a new character's first level) opens by itself
  // when the character is opened, and only for its own player.
  void _openStartPrompt() {
    if (_started || !editable || !(detail?.owned ?? false) || document == null) return;
    _started = true;
    final name = startPrompt(document, sheet.scope);
    if (name != null) prompts = [...prompts, PromptRequest(prompt: name)];
  }

  // A prompt the sheet no longer has, or with no question for this
  // character, is passed over rather than shown empty; and a chain ends once
  // nothing is left to ask.
  void _settleQueue() {
    while (true) {
      final current = currentPrompt;
      if (current == null) break;
      final definition = findPrompt(document, current.prompt);
      if (definition != null && visibleSteps(definition, promptSheet, {}, current.row).isNotEmpty) {
        break;
      }
      prompts = prompts.sublist(1);
    }
    if (_settling == 0 && prompts.isEmpty && choices.isEmpty) _chain.clear();
  }

  PromptRequest? _take() {
    final request = prompts.firstOrNull;
    if (request == null || identical(request, _handled)) return null;
    _handled = request;
    return request;
  }

  /// Confirms the current prompt with [answers]. [later] are the `later`
  /// prompts of the pages skipped, kept among the choices to make; [skipped]
  /// the pages skipped, to open it again as it was confirmed.
  void confirmPrompt(
    Json answers, {
    List<String> later = const [],
    List<String> skipped = const [],
  }) {
    final request = _take();
    if (request == null) return;
    _settling++;
    _confirmNow(request, answers, later, skipped).whenComplete(() {
      _settling--;
      _notify();
    });
  }

  Future<void> _confirmNow(
    PromptRequest request,
    Json answers,
    List<String> later,
    List<String> skipped,
  ) async {
    final context = _promptSheet;
    final rest = prompts.length > 1 ? prompts.sublist(1) : const <PromptRequest>[];
    prompts = rest;
    final definition = findPrompt(document, request.prompt);
    if (definition == null) return;
    _chain.add(
      _Confirmed(
        request: PromptRequest(
          prompt: request.prompt,
          source: request.source,
          ref: request.ref,
          row: request.row,
        ),
        answers: answers,
        skipped: skipped,
        before: Map.of(data),
        rest: rest,
      ),
    );
    final plan = planPrompt(
      definition,
      document: document,
      data: data,
      context: context,
      answers: answers,
      row: request.row,
      source: request.source,
    );
    // The plain writes land at once, before anything waits on the catalog. A
    // page skipped leaves its `later` prompt among the choices to make,
    // opened from the same pick, so what it adds is recorded where this
    // prompt's is.
    final patch = <String, Object?>{...plan.patch, ...withoutPending(data, request)};
    for (final name in later) {
      if (findPrompt(document, name) == null) continue;
      patch.addAll(
        withPending({
          ...data,
          ...patch,
        }, PromptRequest(prompt: name, source: request.source, ref: request.ref)),
      );
    }
    if (patch.isNotEmpty) _setAll(patch);
    // Each content_ref pick goes the way a pick by hand goes, so its own
    // on_pick runs; a content_list's row is added or taken out against the
    // list as the picks before it left it.
    for (final p in plan.picks) {
      if (p.isValue) {
        await pick(p.field, p.value, entry: p.entry, written: true);
        if (_disposed) return;
      } else {
        final change = listPick(data, p);
        if (change.isNotEmpty) _setAll(change);
      }
    }
    // The grants last, into the lists as the picks left them.
    if (plan.grants.isNotEmpty) {
      try {
        final granted = await planGrants(
          plan.grants,
          document: document,
          readData: () => data,
          lookup: _lookup,
          sheet: () => sheet.scope,
        );
        if (_disposed) return;
        if (granted.isNotEmpty) _setAll(granted);
      } on GrimoireException catch (e) {
        pickError = "Couldn't finish the prompt's grants: ${e.message}";
      }
    }
    if (plan.prompts.isNotEmpty) {
      prompts = [...prompts, for (final name in plan.prompts) PromptRequest(prompt: name)];
    }
  }

  /// Puts the current prompt off. One a pick opened is kept under «Choices
  /// to make»; one a button opened is let go (the button opens it again). A
  /// prompt with `on_skip` makes those writes instead of being kept.
  void skipPrompt() {
    final request = _take();
    if (request == null) return;
    prompts = prompts.sublist(1);
    _chain.clear(); // put off, it breaks the chain: Back doesn't reach past it
    final onSkip = findPrompt(document, request.prompt)?['on_skip'];
    if (editable && onSkip is List && onSkip.isNotEmpty) {
      final patch = planAction(
        {'name': request.prompt, 'label': request.prompt, 'steps': onSkip},
        document: document,
        data: data,
        context: sheet.scope,
        entries: entries,
      );
      if (patch.isNotEmpty) {
        _setAll(patch);
        return;
      }
    } else if (editable && request.source != null) {
      final patch = withPending(data, request);
      if (patch.isNotEmpty) {
        _setAll(patch);
        return;
      }
    }
    _notify();
  }

  /// Back from a paged prompt's first page: the prompt confirmed before it is
  /// taken back (the sheet and the queue as they were) and opened again on
  /// its last page, with its answers.
  void backPrompt() {
    if (_chain.isEmpty || _take() == null) return;
    final entry = _chain.removeLast();
    choices = const [];
    prompts = [
      PromptRequest(
        prompt: entry.request.prompt,
        source: entry.request.source,
        ref: entry.request.ref,
        row: entry.request.row,
        answers: entry.answers,
        skipped: entry.skipped,
        atEnd: true,
      ),
      ...entry.rest,
    ];
    _restore(entry.before);
  }

  /// Puts every value back as it was in [before], saving the difference.
  void _restore(Json before) {
    final now = data;
    for (final name in {...now.keys, ...before.keys}) {
      if (!before.containsKey(name)) {
        _patch.remove(name);
        _unset.add(name);
      } else if (jsonEncode(before[name]) != jsonEncode(now[name])) {
        _patch[name] = before[name];
        _unset.remove(name);
      }
    }
    data = Map.of(before);
    _changed();
  }

  /// A prompt put off, opened again, with the entry its pick read fetched anew.
  Future<void> reopenPrompt(PromptRequest request) async {
    Json? row;
    final ref = request.ref;
    if (ref != null && ref.isNotEmpty) {
      try {
        await _lookup([ref]);
      } on GrimoireException {
        // Opened without the entry: its questions read an empty row.
      }
      if (_disposed) return;
      row = _picked[ref];
    }
    openPrompt(PromptRequest(prompt: request.prompt, source: request.source, ref: ref, row: row));
  }

  /// Forgets a prompt put off.
  void dismissPending(PromptRequest request) {
    final patch = withoutPending(data, request);
    if (patch.isNotEmpty) _setAll(patch);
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
      // A new pick replaces the old one's prompts, answered or put off, and
      // whatever else it still asked.
      final patch = {...plan.patch, ...withoutPendingFrom(data, field)};
      if (patch.isNotEmpty) _setAll(patch);
      choices = [...choices.where((c) => c.source != field), ...plan.choices];
      prompts = [
        ...prompts.where((p) => p.source != field),
        for (final name in plan.prompts)
          PromptRequest(prompt: name, source: field, ref: ref is String ? ref : null, row: picked),
      ];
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
    _replace(await client.updateCharacter(characterId, name: trimmed));
  }

  /// Moves the character to another campaign (an empty [campaignId] takes it
  /// out of any), marks it [status], or lets the campaign's GM edit it. Only
  /// the owner may; moving to another campaign switches GM editing off again.
  Future<void> place({String? campaignId, String? status, bool? gmCanEdit}) async {
    await _flushNow();
    _replace(
      await client.updateCharacter(
        characterId,
        campaignId: campaignId,
        status: status,
        gmCanEdit: gmCanEdit,
      ),
    );
  }

  /// Gives the character to [userId], a player at a table its owner runs. It
  /// becomes theirs; the giver keeps edit access until the player turns it off.
  Future<void> transfer(String userId) async {
    await _flushNow();
    _replace(await client.transferCharacter(characterId, userId));
  }

  void _replace(CharacterDetail d) {
    detail = d;
    data = {...(d.data ?? const {}), ..._patch}..removeWhere((k, _) => _unset.contains(k));
    _evaluator = null;
    _notify();
  }

  /// Replaces the character after something saved outside the edit queue
  /// (a portrait, an image field).
  Future<void> refresh() async {
    await _flushNow();
    _replace(await client.character(characterId));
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
    if (_disposed) return;
    _settleQueue();
    notifyListeners();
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

/// A prompt confirmed in the chain the current one belongs to: the request,
/// how it was answered, and the sheet and the queue as they stood before it.
class _Confirmed {
  const _Confirmed({
    required this.request,
    required this.answers,
    required this.skipped,
    required this.before,
    required this.rest,
  });

  final PromptRequest request;
  final Json answers;
  final List<String> skipped;
  final Json before;
  final List<PromptRequest> rest;
}

// A sheet's `prompts`: a port of the web app's sheetPrompts.ts.
//
// Prompts are windows that ask the player a few questions and write the
// answers - a level gained is hit points, then an ability increase or a feat,
// the feat picked from the catalog. Each is data, checked by the server when
// the sheet is installed: a list of `steps`, one question each, and an `apply`
// list of writes made once the player confirms.
//
// A prompt opens from an `on_pick` rule (`{prompt}`, reading the picked entry
// as `row`), from an action's `{prompt}` step, or from a `<g-action prompt>`
// button. Skipping is always allowed: the prompt is then kept under
// `_pending_prompts`, and the sheet offers to open it again.
//
// Answers are a Json map keyed by step key. Where the web app tells an
// answer that is `undefined` from a missing one, this port uses null.

import '../generated/models.g.dart' show ResolvedEntry;
import 'entry_rows.dart';
import 'evaluator.dart';
import 'on_pick.dart';
import 'sheet.dart' show Json, SheetEvaluator;
import 'sheet_actions.dart';
import 'values.dart';

const pendingPromptsKey = '_pending_prompts';

const _failed = Object();

Object? _work(Object? source, Json context) =>
    source is String ? evaluate(source, context, fallback: _failed) : _failed;

/// JavaScript's `Boolean(value)`, which is how the web app reads a condition.
bool jsTruthy(Object? v) => switch (v) {
  null => false,
  bool b => b,
  num n => n != 0 && !n.isNaN,
  String s => s.isNotEmpty,
  _ => true,
};

/// A prompt waiting to be shown: which one, and the pick that opened it.
class PromptRequest {
  const PromptRequest({
    required this.prompt,
    this.source,
    this.ref,
    this.row,
    this.answers,
    this.skipped,
    this.atEnd = false,
  });

  /// A stored request (`_pending_prompts` item), or null when it is not one.
  static PromptRequest? fromJson(Object? json) {
    if (json is! Json || json['prompt'] is! String) return null;
    return PromptRequest(
      prompt: json['prompt']! as String,
      source: json['source'] is String ? json['source']! as String : null,
      ref: json['ref'] is String ? json['ref']! as String : null,
    );
  }

  final String prompt;

  /// The field whose pick opened it, and the entry picked: what `row` reads,
  /// and where what the prompt grants is recorded so a new pick takes it back.
  final String? source;
  final String? ref;
  final Json? row;

  /// A prompt taken back to be answered again: the answers it was confirmed
  /// with and the pages skipped, opened on its last page. Never stored.
  final Json? answers;
  final List<String>? skipped;
  final bool atEnd;

  /// What `_pending_prompts` keeps of it: never the row or the answers.
  Json toStored() => {
    'prompt': prompt,
    if (source != null && source!.isNotEmpty) 'source': source,
    if (source != null && source!.isNotEmpty && ref != null && ref!.isNotEmpty) 'ref': ref,
  };

  @override
  String toString() => 'PromptRequest($prompt, source: $source, ref: $ref)';
}

/// One option of a `choose`, `distribute` or `select` step.
class PromptOption {
  const PromptOption(this.value, this.label);

  final String value;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is PromptOption && other.value == value && other.label == label;

  @override
  int get hashCode => Object.hash(value, label);

  @override
  String toString() => 'PromptOption($value, $label)';
}

/// The prompt called [name] in the sheet's `prompts`, or null.
Json? findPrompt(Json? document, String? name) {
  final prompts = document?['prompts'];
  if (name == null || name.isEmpty || prompts is! Json || !prompts.containsKey(name)) return null;
  final prompt = prompts[name];
  return prompt is Json && prompt['steps'] is List ? prompt : null;
}

/// The sheet as its formulas read it - field values with their defaults,
/// computed values, the resolved entries - as the sheet itself builds it.
Json sheetContext(Json? document, Json? data, [Json entries = const {}]) =>
    SheetEvaluator(document ?? const {}, data ?? const {}, entries: entries).scope;

/// What a prompt's formulas read: the sheet, the answers, the picked entry.
Json promptContext(Json context, Json answers, [Json? row]) => {
  ...context,
  'answer': answers,
  'row': row ?? const <String, Object?>{},
};

List<Json> _promptSteps(Json prompt) => [
  for (final step in (prompt['steps'] as List?) ?? const [])
    if (step is Json) step,
];

bool _visible(Json step, Json context) {
  final condition = step['visible_if'];
  if (condition is! String || condition.isEmpty) return true;
  final value = _work(condition, context);
  return !identical(value, _failed) && jsTruthy(value);
}

/// The steps showing for these answers, in order. A step's `visible_if`
/// reads only the answers of the visible steps before it, so a hidden
/// branch's leftovers never show a step they no longer call for.
List<Json> visibleSteps(Json prompt, Json context, Json answers, [Json? row]) {
  final shown = <Json>[];
  final seen = <String, Object?>{};
  for (final step in _promptSteps(prompt)) {
    if (_visible(step, promptContext(context, seen, row))) {
      shown.add(step);
      final key = '${step['key']}';
      if (answers.containsKey(key)) seen[key] = answers[key];
    }
  }
  return shown;
}

/// The answers of the visible steps only: what `apply` reads.
Json visibleAnswers(Json prompt, Json context, Json answers, [Json? row]) {
  final kept = <String, Object?>{};
  for (final step in visibleSteps(prompt, context, answers, row)) {
    final key = '${step['key']}';
    if (answers.containsKey(key)) kept[key] = answers[key];
  }
  return kept;
}

// A formula's result as a list: a list as it is, text split on its commas.
List<Object?> _listOf(Object? value) {
  if (value is List) return value;
  if (value is String) {
    return value.split(',').map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
  }
  return const [];
}

PromptOption? _toOption(Object? option) {
  if (option is Map) {
    final value = option['value'];
    if (value == null) return null;
    final label = option['label'];
    return PromptOption(
      jsString(value),
      label is String && label.isNotEmpty ? label : jsString(value),
    );
  }
  if (option == null || option == '') return null;
  return PromptOption(jsString(option), jsString(option));
}

Json? _field(Json? document, Object? name) {
  if (name is! String) return null;
  final def = (document?['fields'] as Json?)?[name];
  return def is Json ? def : null;
}

/// A step's options: listed by hand, worked out by a formula, or - for a
/// `choose` without either - the target multiselect's own. A value the
/// target does not offer is left out, as a grant leaves it out.
List<PromptOption> stepOptions(Json step, Json context, Json? document) {
  final target = step['target'] is String && (step['target'] as String).isNotEmpty
      ? _field(document, step['target'])
      : null;
  final targetOptions = [
    for (final option in (target?['options'] as List?) ?? const []) ?_toOption(option),
  ];
  final List<Object?> raw;
  final options = step['options'];
  if (options is String) {
    raw = _listOf(_work(options, context));
  } else if (options is List) {
    raw = options;
  } else {
    raw = [
      for (final o in targetOptions) {'value': o.value, 'label': o.label},
    ];
  }
  final labels = {for (final o in targetOptions) o.value: o.label};
  final seen = <String>{};
  final result = <PromptOption>[];
  for (final item in raw) {
    final option = _toOption(item);
    if (option == null || seen.contains(option.value)) continue;
    if (target != null && labels.isNotEmpty && !labels.containsKey(option.value)) continue;
    seen.add(option.value);
    result.add(
      option.label == option.value && labels.containsKey(option.value)
          ? PromptOption(option.value, labels[option.value]!)
          : option,
    );
  }
  return result;
}

/// How many a `choose` (or `entries`) asks for.
int stepCount(Json step, Json context) {
  final count = step['count'];
  final num raw = count is String
      ? toNumber(evaluate(count, context))
      : (count == null ? 1 : toNumber(count));
  if (raw.isNaN) return 0;
  if (raw.isInfinite) return raw > 0 ? 1 << 30 : 0;
  final whole = raw.floor();
  return whole < 0 ? 0 : whole;
}

/// A `distribute` step's patterns as amounts, largest first: "1,2" -> [2, 1].
List<List<num>> stepPatterns(Json step) => [
  for (final pattern in (step['patterns'] as List?) ?? const [])
    if ([
          for (final amount in jsString(pattern).split(','))
            if (_jsNumber(amount) > 0) _jsNumber(amount),
        ]..sort((a, b) => b.compareTo(a))
        case final amounts when amounts.isNotEmpty)
      amounts,
];

// JavaScript's `Number(text)`: blank is 0, anything not a number is NaN.
num _jsNumber(Object? value) {
  if (value is num) return value;
  if (value is bool) return value ? 1 : 0;
  if (value == null) return 0;
  final text = jsString(value).trim();
  if (text.isEmpty) return 0;
  return num.tryParse(text) ?? double.nan;
}

/// Whether points spread as [spread] follow one of the patterns allowed.
bool matchesPattern(Object? spread, List<List<num>> patterns) {
  if (spread is! Map) return false;
  final amounts = [
    for (final amount in spread.values)
      if (_orZero(_jsNumber(amount)) > 0) _orZero(_jsNumber(amount)),
  ]..sort((a, b) => b.compareTo(a));
  return patterns.any(
    (pattern) =>
        pattern.length == amounts.length &&
        [for (var i = 0; i < pattern.length; i++) pattern[i] == amounts[i]].every((ok) => ok),
  );
}

num _orZero(num n) => n.isNaN ? 0 : n;

/// The values a `choose` step's target already holds, which it leaves out.
Set<String> ownedValues(Json step, Json? data) {
  final target = step['target'];
  final held = target is String && target.isNotEmpty ? (data?[target]) : null;
  return {
    if (held is List)
      for (final v in held) jsString(v),
  };
}

/// How many a `choose` really asks for: no more than there are left to take.
int chooseTarget(Json step, Json context, Json? document, Json? data) {
  final owned = ownedValues(step, data);
  final free = stepOptions(step, context, document).where((o) => !owned.contains(o.value)).length;
  final count = stepCount(step, context);
  return count < free ? count : free;
}

/// Whether an `entry` answer, or one of an `entries` answer, is a catalog entry.
bool isEntry(Object? value) => value is Json && value['_ref'] is String && value['_ref'] != '';

/// How many an `entries` step really asks for: its `count`, or as many as the
/// catalog offers when that is fewer ([available], once it is known).
int entriesTarget(Json step, Json context, [int? available]) {
  final count = stepCount(step, context);
  return available == null || count < available ? count : available;
}

/// Whether a step has an answer the prompt can be confirmed with.
///
/// [available] is, for an `entries` step, how many entries the catalog
/// offers it; until that is known it needs its whole `count`.
bool isAnswered(
  Json step,
  Object? answer,
  Json context,
  Json? document,
  Json? data, [
  int? available,
]) {
  switch (step['type']) {
    case 'choose':
      final wanted = chooseTarget(step, context, document, data);
      return wanted == 0 || (answer is List && answer.length == wanted);
    case 'distribute':
      return matchesPattern(answer, stepPatterns(step));
    case 'entry':
      return isEntry(answer);
    case 'entries':
      final wanted = entriesTarget(step, context, available);
      return wanted == 0 || (answer is List && answer.length == wanted && answer.every(isEntry));
    case 'number':
      return answer is num && answer.isFinite;
    case 'select':
      return answer is String && stepOptions(step, context, document).any((o) => o.value == answer);
    default:
      return false;
  }
}

/// Whether every step showing has its answer.
bool isComplete(Json prompt, Json context, Json answers, Json? document, Json? data, [Json? row]) {
  final steps = visibleSteps(prompt, context, answers, row);
  final seen = <String, Object?>{};
  for (final step in steps) {
    final key = '${step['key']}';
    if (!isAnswered(step, answers[key], promptContext(context, seen, row), document, data)) {
      return false;
    }
    seen[key] = answers[key];
  }
  return steps.isNotEmpty;
}

/// A `number` step's starting value, from its `default` formula.
num? numberDefault(Json step, Json context) {
  final source = step['default'];
  if (source is! String || source.isEmpty) return null;
  final value = _work(source, context);
  if (identical(value, _failed) || value == '' || value == null) return null;
  final number = toNumber(value);
  return number.isFinite ? clampNumber(step, number) : null;
}

/// A `number` step's average, for its "Use average" button.
num? numberAverage(Json step, Json context) {
  final source = step['average'];
  if (source is! String || source.isEmpty) return null;
  final value = _work(source, context);
  if (identical(value, _failed)) return null;
  final number = toNumber(value);
  return number.isFinite ? clampNumber(step, number) : null;
}

/// [value] held to a `number` step's `min` and `max`.
num clampNumber(Json step, num value) {
  var result = value;
  final low = step['min'];
  final high = step['max'];
  if (low is num && low > result) result = low;
  if (high is num && high < result) result = high;
  return result;
}

/// A catalog entry as an `entry` step's answer, and as its `filter` reads it:
/// its own properties, its name, and its id and source as `_ref` and `_source`.
Json entryAnswer({required String entryId, String? source, String? name, Object? data}) {
  final answer = <String, Object?>{if (data is Json) ...data};
  // As the web app's spread does: a missing name or source leaves none.
  if (name == null) {
    answer.remove('name');
  } else {
    answer['name'] = name;
  }
  answer['_ref'] = entryId;
  if (source == null) {
    answer.remove('_source');
  } else {
    answer['_source'] = source;
  }
  return answer;
}

/// A pick a prompt makes, in order. A content_ref's [value] goes the way a
/// pick by hand goes, so its `on_pick` runs. A content_list's row to [add],
/// or the entry whose row to [remove] (`unpick`), is a change made to the
/// list as it stands when its turn comes ([listPick]), so a pick before it
/// that granted into the same list keeps what it granted.
class PromptPick {
  const PromptPick.value(this.field, Json this.value, Json this.entry) : add = null, remove = null;
  const PromptPick.add(this.field, Json this.add, Json this.entry) : value = null, remove = null;
  const PromptPick.remove(this.field, Json this.remove) : value = null, add = null, entry = null;

  final String field;
  final Json? value;
  final Json? add;
  final Json? remove;

  /// The entry picked, its properties: what `on_pick` reads.
  final Json? entry;

  bool get isValue => value != null;

  Json toJson() => {
    'field': field,
    'value': ?value,
    'add': ?add,
    'remove': ?remove,
    'entry': ?entry,
  };

  @override
  String toString() => 'PromptPick(${toJson()})';
}

/// A `grant` a prompt makes, its formulas worked out: what [planGrants] adds
/// once the catalog has said which ids it really has.
class PromptGrant {
  const PromptGrant({
    required this.target,
    required this.pairs,
    this.carried = const {},
    this.source,
  });

  final String target;

  /// `(id, name)`: the id to grant and the name it falls back to.
  final List<(String, String)> pairs;
  final Json carried;

  /// The pick it is recorded under.
  final String? source;

  Json toJson() => {
    'target': target,
    'pairs': [
      for (final (id, name) in pairs) [id, name],
    ],
    'carried': carried,
    'source': ?source,
  };

  @override
  String toString() => 'PromptGrant(${toJson()})';
}

/// What confirming a prompt does: the [patch] of plain writes, the [picks]
/// to make through the sheet's own pick path, the [grants] to make once the
/// catalog has answered, and the [prompts] its `apply` opens next.
class PromptPlan {
  const PromptPlan({
    required this.patch,
    required this.picks,
    required this.prompts,
    required this.grants,
  });

  final Json patch;
  final List<PromptPick> picks;
  final List<String> prompts;
  final List<PromptGrant> grants;
}

/// Works out what confirming [prompt] with [answers] does.
///
/// Every formula reads the sheet as it stood when the prompt opened
/// ([context]), plus the answers. `set`, `each` and `append` are worked out as
/// an action's steps; `add` after them, then `pick` and `unpick` in order,
/// made one after another; the grants last of all, wherever they are written,
/// into the lists as the picks left them. [source] is the pick that opened
/// the prompt, which what it adds is recorded under.
PromptPlan planPrompt(
  Json prompt, {
  required Json? document,
  required Json? data,
  required Json context,
  required Json answers,
  Json? row,
  String? source,
}) {
  final ctx = promptContext(context, visibleAnswers(prompt, context, answers, row), row);
  final steps = [
    for (final step in (prompt['apply'] as List?) ?? const [])
      if (step is Json) step,
  ];
  bool isText(Object? v) => v is String;
  final writes = [
    for (final step in steps)
      if ((isText(step['each']) || isText(step['append']) || isText(step['set'])) &&
          !isText(step['add']) &&
          !isText(step['pick']) &&
          !isText(step['unpick']) &&
          !isText(step['grant']) &&
          !isText(step['prompt']))
        step,
  ];
  final patch = writes.isEmpty
      ? <String, Object?>{}
      : planAction(
          {'name': '', 'label': '', 'steps': writes},
          document: document,
          data: data ?? const {},
          context: ctx,
        );
  final picks = <PromptPick>[];
  final prompts = <String>[];
  final grants = <PromptGrant>[];
  final granted = <String, List<String>>{};
  Object? current(String name) => patch.containsKey(name) ? patch[name] : data?[name];

  for (final step in steps) {
    final opens = step['prompt'];
    if (opens is String) {
      prompts.add(opens);
      continue;
    }
    final grant = step['grant'];
    if (grant is String) {
      // Worked out now, against the sheet as the prompt read it; made by
      // `planGrants`, which asks the catalog first. Paired by position, so an
      // empty slot in either keeps its place.
      final names = step['names'];
      final slots = jsTruthy(names);
      final ids = asList(_work(step['from'], ctx), slots: slots);
      final nameList = slots
          ? asList(_work(names, ctx), key: 'name', slots: true)
          : const <String>[];
      final carried = <String, Object?>{};
      final carry = step['carry'];
      if (carry is Json) {
        for (final MapEntry(:key, value: formula) in carry.entries) {
          final value = _work(formula, ctx);
          if (!identical(value, _failed) && value != '' && value != null) carried[key] = value;
        }
      }
      final pairs = [
        for (final (i, id) in ids.indexed)
          if (id.isNotEmpty || (i < nameList.length && nameList[i].isNotEmpty))
            (id, i < nameList.length ? nameList[i] : ''),
      ];
      if (pairs.isNotEmpty) {
        final under = step['source'] is String && (step['source'] as String).isNotEmpty
            ? step['source']! as String
            : source;
        grants.add(
          PromptGrant(
            target: grant,
            pairs: pairs,
            carried: carried,
            source: under != null && under.isNotEmpty ? under : null,
          ),
        );
      }
      continue;
    }
    final add = step['add'];
    if (add is String) {
      final definition = _field(document, add);
      if (definition?['type'] != 'multiselect') continue;
      final allowed = {
        for (final option in (definition!['options'] as List?) ?? const [])
          if (_toOption(option) case final PromptOption o) o.value,
      };
      final held = current(add);
      final list = held is List ? [...held] : <Object?>[];
      final have = {for (final v in list) jsString(v)};
      for (final item in _listOf(_work(step['values'], ctx))) {
        final value = jsString(item);
        if ((allowed.isNotEmpty && !allowed.contains(value)) || have.contains(value)) continue;
        list.add(value);
        have.add(value);
        (granted[add] ??= []).add(value);
      }
      patch[add] = list;
      continue;
    }
    final unpick = step['unpick'];
    if (unpick is String) {
      // The row is found when its turn comes (`listPick`), in the list as the
      // picks before it left it. A list of entries is taken out one by one.
      if (_field(document, unpick)?['type'] != 'content_list') continue;
      for (final entry in _entriesOf(_work(step['entry'], ctx))) {
        if (_unpickKeys(entry).isNotEmpty) picks.add(PromptPick.remove(unpick, entry));
      }
      continue;
    }
    final pick = step['pick'];
    if (pick is String) {
      final definition = _field(document, pick);
      if (definition == null) continue;
      // A list of entries is picked one by one; into a content_ref, its first.
      final chosen = _entriesOf(_work(step['entry'], ctx)).where(isEntry).toList();
      final isRef = definition['type'] == 'content_ref';
      for (final entry in isRef ? chosen.take(1) : chosen) {
        // Each value reads the entry being picked as `entry`.
        final perContext = {...ctx, 'entry': entry};
        final per = <String, Object?>{};
        final values = step['values'];
        if (values is Json) {
          for (final MapEntry(:key, value: formula) in values.entries) {
            final value = _work(formula, perContext);
            if (!identical(value, _failed)) per[key] = value;
          }
        }
        final picked = <String, Object?>{'_ref': entry['_ref']};
        final entrySource = entry['_source'];
        if (entrySource is String && entrySource.isNotEmpty) picked['_source'] = entrySource;
        if (per.isNotEmpty) picked['_per'] = per;
        if (isRef) {
          picks.add(PromptPick.value(pick, picked, entry));
        } else if (definition['type'] == 'content_list') {
          // Its other per-entry fields start as an entry added by hand does.
          final added = startEntryRow(definition, picked, entry, () => context);
          picks.add(PromptPick.add(pick, added, entry));
          (granted[pick] ??= []).add(entry['_ref']! as String);
        }
      }
    }
  }

  // Recorded under the pick that opened the prompt, so picking something
  // else there takes back what the prompt added along with the pick's own.
  if (source != null && source.isNotEmpty && granted.isNotEmpty) {
    final recorded = <String, Object?>{...?(data?[grantedKey] as Json?)};
    final fromSource = <String, Object?>{...?(recorded[source] as Json?)};
    for (final MapEntry(key: target, value: values) in granted.entries) {
      fromSource[target] = [...?(fromSource[target] as List?), ...values];
    }
    recorded[source] = fromSource;
    patch[grantedKey] = recorded;
  }
  return PromptPlan(patch: patch, picks: picks, prompts: prompts, grants: grants);
}

// What a `pick` or `unpick` formula gave, as entries: one, or a list of them.
List<Json> _entriesOf(Object? value) => [
  for (final item in value is List ? value : [value])
    if (item is Json) item,
];

// The keys an `unpick` answer is matched by: its id, and its name for a
// freeform row (or the id a grant fell back from).
List<String> _unpickKeys(Json entry) => [
  for (final key in [entry['_ref'], entry['name']])
    if (key is String && key.trim().isNotEmpty) key,
];

bool _isReference(Object? item) => item is Json && item['_ref'] != null;

/// Makes one of a prompt's content_list picks against the sheet as it is
/// now ([data]): adds its row, or takes out the row of the entry an `unpick`
/// names. Returns the patch to make, empty when there is nothing to change.
///
/// An unpick matches the player's answer against the rows, in any case: a
/// reference by its id (the copy from the answer's source first, when the
/// list holds the id twice), a freeform row by its name. The row's key then
/// leaves the `_granted` records, in any case too, unless a row still on the
/// list answers to that key. Only bookkeeping goes, never a row.
Json listPick(Json? data, PromptPick pick) {
  final held = data?[pick.field];
  final rows = held is List ? held : const <Object?>[];
  if (pick.add != null) {
    return {
      pick.field: [...rows, pick.add],
    };
  }
  final entry = pick.remove;
  if (entry == null) return const {};
  final keys = _unpickKeys(entry);
  final id = entry['_ref'] is String ? entry['_ref']! as String : '';
  bool matches(Object? item) {
    final own = rowKey(item);
    if (own == null) return false;
    return _isReference(item)
        ? id.isNotEmpty && sameKey(own, id)
        : keys.any((key) => sameKey(own, key));
  }

  final source = entry['_source'] is String ? entry['_source']! as String : '';
  var index = source.isNotEmpty
      ? rows.indexWhere(
          (item) => matches(item) && _isReference(item) && (item! as Json)['_source'] == source,
        )
      : -1;
  if (index < 0) index = rows.indexWhere(matches);
  if (index < 0) return const {};

  final removed = rowKey(rows[index])!;
  final left = [
    for (final (i, item) in rows.indexed)
      if (i != index) item,
  ];
  final patch = <String, Object?>{pick.field: left};
  if (left.any((item) => sameKey(rowKey(item) ?? '', removed))) return patch;
  final recorded = <String, Object?>{...?(data?[grantedKey] as Json?)};
  var cleaned = false;
  for (final MapEntry<String, Object?>(key: from, value: targets) in [...recorded.entries]) {
    final list = targets is Json ? targets[pick.field] : null;
    if (list is! List || !list.any((key) => sameKey(key, removed))) continue;
    recorded[from] = {
      ...targets! as Json,
      pick.field: [
        for (final key in list)
          if (!sameKey(key, removed)) key,
      ],
    };
    cleaned = true;
  }
  if (cleaned) patch[grantedKey] = recorded;
  return patch;
}

/// Makes a prompt's grants, as a pick's `grant` rules make theirs: each id
/// the catalog has as the target's content type becomes a reference, any
/// other a freeform entry by its name. What is added is recorded under the
/// grant's source, so picking something else there takes it back.
///
/// [data] is the character's data with the prompt's own writes and picks
/// made; pass [readData] instead to read it once the catalog has answered, so
/// what changed while it was asked is kept. [sheet] is read for a granted
/// entry's per-entry `default_from`.
Future<Json> planGrants(
  List<PromptGrant> grants, {
  required Json? document,
  Json? data,
  Json? Function()? readData,
  EntryLookup? lookup,
  Json Function()? sheet,
}) async {
  final wanted = <String>{
    for (final grant in grants)
      if (_field(document, grant.target)?['type'] == 'content_list')
        for (final (id, _) in grant.pairs)
          if (id.isNotEmpty) id,
  };
  var resolved = <String, ResolvedEntry>{};
  if (wanted.isNotEmpty && lookup != null) {
    try {
      resolved = await lookup(wanted.toList());
    } catch (_) {
      // No catalog to ask is the catalog not having it: named entries instead.
    }
  }
  final current = readData != null ? readData() : data;
  final patch = <String, Object?>{};
  final all = <String, Object?>{...?(current?[grantedKey] as Json?)};
  var recordedAny = false;
  for (final grant in grants) {
    final definition = _field(document, grant.target);
    if (definition == null) continue;
    final held = patch.containsKey(grant.target) ? patch[grant.target] : current?[grant.target];
    final added = <String>[];
    final list = grantInto(
      definition: definition,
      list: held is List ? [...held] : [],
      pairs: grant.pairs,
      carried: grant.carried,
      resolved: resolved,
      record: added.add,
      sheet: sheet,
    );
    if (list == null) continue;
    patch[grant.target] = list;
    final under = grant.source;
    if (under != null && under.isNotEmpty && added.isNotEmpty) {
      final fromSource = <String, Object?>{...?(all[under] as Json?)};
      fromSource[grant.target] = [...?(fromSource[grant.target] as List?), ...added];
      all[under] = fromSource;
      recordedAny = true;
    }
  }
  if (recordedAny) patch[grantedKey] = all;
  return patch;
}

/// A step's heading: its `label_formula` worked out, when that gives text
/// that is not blank, or else its `label` - so `false` or `0` from a formula
/// falls back rather than showing.
String stepLabel(Json step, Json context) {
  final formula = step['label_formula'];
  if (formula is String && formula.isNotEmpty) {
    final value = _work(formula, context);
    if (value is String && value.trim().isNotEmpty) return value;
  }
  final label = step['label'];
  return label is String ? label : '';
}

/// The prompt a sheet opens by itself when a character is opened: its
/// `start_prompt`, when its `when` holds. Put off, it is not kept (it has no
/// pick as its source), so it opens again the next time while `when` holds.
String? startPrompt(Json? document, Json context) {
  final start = document?['start_prompt'];
  if (start is! Json || start['prompt'] is! String) return null;
  final name = start['prompt']! as String;
  if (findPrompt(document, name) == null) return null;
  final when = start['when'];
  if (when is String && when.trim().isNotEmpty) {
    final value = _work(when, context);
    if (identical(value, _failed) || !jsTruthy(value)) return null;
  }
  return name;
}

List<Json> _pendingRaw(Json? data) => [
  for (final item
      in (data?[pendingPromptsKey] is List ? data![pendingPromptsKey]! as List : const []))
    if (item is Json && item['prompt'] is String) item,
];

bool _samePrompt(Json a, PromptRequest b) =>
    a['prompt'] == b.prompt &&
    (a['source'] ?? '') == (b.source ?? '') &&
    (a['ref'] ?? '') == (b.ref ?? '');

/// The prompts the player put off, as stored.
List<PromptRequest> pendingPrompts(Json? data) => [
  for (final item in _pendingRaw(data)) ?PromptRequest.fromJson(item),
];

/// The patch that keeps a prompt to open later.
Json withPending(Json? data, PromptRequest request) {
  final list = _pendingRaw(data);
  if (list.any((item) => _samePrompt(item, request))) return const {};
  return {
    pendingPromptsKey: [...list, request.toStored()],
  };
}

/// The patch that forgets a prompt put off - answered, or dismissed.
Json withoutPending(Json? data, PromptRequest request) {
  final list = _pendingRaw(data);
  final next = [
    for (final item in list)
      if (!_samePrompt(item, request)) item,
  ];
  return next.length == list.length ? const {} : {pendingPromptsKey: next};
}

/// The patch that forgets every prompt a field's pick opened: it was picked again.
Json withoutPendingFrom(Json? data, String source) {
  final list = _pendingRaw(data);
  final next = [
    for (final item in list)
      if (item['source'] != source) item,
  ];
  return next.length == list.length ? const {} : {pendingPromptsKey: next};
}

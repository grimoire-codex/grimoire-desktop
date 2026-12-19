// A prompt as its dialog shows it: a port of the web app's promptPages.ts.
//
// Its pages, and for the answers given so far which steps show, what each
// catalog step offers, and which are answered. A prompt that is not `paged`
// is one page holding every step. A paged one has a page per `page` name its
// steps give, in the order the steps first name it, and a step without one is
// alone on its own page. A page none of whose steps shows is passed over.

import 'evaluator.dart';
import 'prompt_catalog.dart';
import 'sheet.dart' show Json;
import 'sheet_prompts.dart';

const _failed = Object();

/// One page of a prompt: its [name], how `pages` describes it, and its
/// steps' [keys].
class PromptPage {
  const PromptPage({required this.name, required this.keys, this.label, this.later});

  final String name;
  final List<String> keys;
  final String? label;

  /// Another of the sheet's prompts, kept among the choices still to make
  /// when the player skips this page.
  final String? later;

  Json toJson() => {'name': name, 'label': ?label, 'later': ?later, 'keys': keys};

  @override
  String toString() => 'PromptPage(${toJson()})';
}

/// One step showing, as the dialog draws it.
class PromptStepState {
  const PromptStepState({
    required this.step,
    required this.context,
    required this.answer,
    required this.skipped,
    required this.answered,
    this.options,
    this.failed,
  });

  final Json step;

  /// The sheet and the answers of the steps showing before it.
  final Json context;

  /// Its answer, once the `filter` has let go of a choice it no longer passes.
  final Object? answer;

  /// A catalog step's entries once the catalog is read, or why it could not be.
  final List<Json>? options;
  final String? failed;

  /// On a page the player skipped: it waits for later and blocks nothing.
  final bool skipped;
  final bool answered;
}

/// The dialog's state for a set of answers.
class PromptState {
  const PromptState({required this.steps, required this.answers, required this.dropped});

  final List<PromptStepState> steps;

  /// The answers of the steps showing, skipped pages left out: what `apply` reads.
  final Json answers;

  /// Answers the `filter` let go of, each with what is left of it (null for
  /// nothing), to be taken into the dialog's own answers.
  final Json dropped;
}

/// A prompt's pages, in order.
List<PromptPage> promptPages(Json prompt) {
  final steps = [
    for (final step in (prompt['steps'] as List?) ?? const [])
      if (step is Json && step['key'] is String) step,
  ];
  if (prompt['paged'] != true) {
    return [
      PromptPage(name: '', keys: [for (final step in steps) step['key']! as String]),
    ];
  }
  final order = <String>[];
  final keys = <String, List<String>>{};
  final definitions = <String, Json>{};
  final described = prompt['pages'];
  for (final step in steps) {
    final page = step['page'];
    final named = page is String && page.isNotEmpty ? page : '';
    // An unnamed step's page cannot share a name with a named one: a page
    // name is an identifier, and this is not.
    final name = named.isNotEmpty ? named : '#${step['key']}';
    if (!keys.containsKey(name)) {
      order.add(name);
      keys[name] = [];
      final definition = named.isNotEmpty && described is Json ? described[named] : null;
      if (definition is Json) definitions[name] = definition;
    }
    keys[name]!.add(step['key']! as String);
  }
  return [
    for (final name in order)
      PromptPage(
        name: name,
        keys: keys[name]!,
        label: _text(definitions[name]?['label']),
        later: _text(definitions[name]?['later']),
      ),
  ];
}

String? _text(Object? value) => value is String && value.isNotEmpty ? value : null;

bool _visibleFor(Json step, Json context) {
  final condition = step['visible_if'];
  if (condition is! String || condition.isEmpty) return true;
  final value = evaluate(condition, context, fallback: _failed);
  return !identical(value, _failed) && jsTruthy(value);
}

// What a catalog step offers for its answer, and what is left of the answer
// once the `filter` has had its say. The filter reads the answers before the
// step and the step's own, so an `entries` choice whose prerequisite is
// another choice of the same step goes when that one is unticked - and one
// resting on it after that, until nothing more goes.
({List<Json> options, Object? answer}) _narrow(
  Json step,
  List<Json> catalog,
  Json before,
  Object? answer,
  Json? row,
  Json base,
) {
  final key = '${step['key']}';
  List<Json> read(Object? own) =>
      filterCatalog(step, catalog, promptContext(base, {...before, key: own}, row));
  if (step['type'] == 'entries') {
    var kept = [
      if (answer is List)
        for (final entry in answer)
          if (isEntry(entry)) entry as Json,
    ];
    // Each pass lets at least one go, so this many passes always settle.
    final passes = kept.length;
    for (var pass = 0; pass <= passes; pass++) {
      final options = read(kept);
      final offered = {for (final entry in options) entryKey(entry)};
      final next = [
        for (final entry in kept)
          if (offered.contains(entryKey(entry))) entry,
      ];
      if (next.length == kept.length) {
        return (options: options, answer: kept.isEmpty ? null : kept);
      }
      kept = next;
    }
    return (options: read(kept), answer: kept.isEmpty ? null : kept);
  }
  if (!isEntry(answer)) return (options: read(answer), answer: answer);
  final options = read(answer);
  final mine = entryKey(answer! as Json);
  if (options.any((entry) => entryKey(entry) == mine)) return (options: options, answer: answer);
  return (options: read(null), answer: null);
}

bool _sameEntries(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is! List || b is! List) {
    return isEntry(a) && isEntry(b) && entryKey(a! as Json) == entryKey(b! as Json);
  }
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] is! Json || b[i] is! Json || entryKey(a[i]! as Json) != entryKey(b[i]! as Json)) {
      return false;
    }
  }
  return true;
}

/// Works out what the dialog shows for these [answers].
///
/// [catalogs] holds each catalog step's read, by [catalogKey]; a read not
/// there yet is still loading, and its step's answer is left as it is.
/// [skipped] names the pages the player skipped.
PromptState promptState(
  Json prompt, {
  required Json context,
  required Json answers,
  Json? row,
  required Json? document,
  required Json? data,
  Map<String, CatalogRead> catalogs = const {},
  Set<String> skipped = const {},
}) {
  final pageOf = <String, String>{
    for (final page in promptPages(prompt))
      for (final key in page.keys) key: page.name,
  };
  final kept = <String, Object?>{};
  final dropped = <String, Object?>{};
  final steps = <PromptStepState>[];
  for (final step in (prompt['steps'] as List?) ?? const []) {
    if (step is! Json || step['key'] is! String) continue;
    final key = step['key']! as String;
    final before = {...kept};
    final stepContext = promptContext(context, before, row);
    if (!_visibleFor(step, stepContext)) continue;
    final isSkipped = skipped.contains(pageOf[key] ?? '');
    var answer = isSkipped ? null : answers[key];
    List<Json>? options;
    String? failed;
    final catalogName = catalogKey(step);
    final read = catalogName == null ? null : catalogs[catalogName];
    if (read?.entries case final List<Json> entries) {
      final narrowed = _narrow(step, entries, before, answer, row, context);
      options = narrowed.options;
      if (!isSkipped && !_sameEntries(narrowed.answer, answer)) {
        dropped[key] = narrowed.answer;
        answer = narrowed.answer;
      }
    } else if (read != null) {
      options = const [];
      failed = read.error;
    }
    // A catalog that could not be read offers nothing, which is not the same
    // as offering fewer than asked: the step waits for its whole count.
    final available = failed != null ? null : options?.length;
    // An `entries` step that now asks for nothing - its count worked out to
    // 0 once an earlier answer changed - keeps none of what was ticked.
    if (!isSkipped &&
        step['type'] == 'entries' &&
        answer != null &&
        entriesTarget(step, stepContext, available) == 0) {
      dropped[key] = null;
      answer = null;
    }
    var answered = true;
    if (!isSkipped) {
      answered = isAnswered(step, answer, stepContext, document, data, available);
      if (answer != null) kept[key] = answer;
    }
    steps.add(
      PromptStepState(
        step: step,
        context: stepContext,
        answer: answer,
        options: options,
        failed: failed,
        skipped: isSkipped,
        answered: answered,
      ),
    );
  }
  return PromptState(steps: steps, answers: kept, dropped: dropped);
}

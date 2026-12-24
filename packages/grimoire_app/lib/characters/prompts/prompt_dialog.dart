import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import 'prompt_steps.dart';

/// Asks the questions of one of the sheet's `prompts`: the steps showing for
/// the answers so far, each with its own control. A `paged` prompt shows a
/// page at a time with Back and Next; Next waits for the page's own answers,
/// and a page with a `later` prompt can be skipped, to be chosen later.
/// Confirming needs every step showing answered (skipped pages aside);
/// putting the whole prompt off is always allowed.
///
/// Every catalog a step chooses from is read once, as the dialog opens, and
/// its `filter` worked out again at every answer.
class PromptDialog extends StatefulWidget {
  const PromptDialog({
    super.key,
    required this.prompt,
    required this.document,
    required this.data,
    required this.sheet,
    required this.browse,
    required this.onConfirm,
    required this.onSkip,
    this.row,
    this.sourceLabel,
    this.initialAnswers,
    this.initialSkipped,
    this.startAtEnd = false,
    this.onBack,
  });

  final Json prompt;
  final Json? document;
  final Json data;

  /// The sheet as its formulas read it when the prompt opened.
  final Json sheet;
  final Json? row;
  final String? sourceLabel;
  final BrowseEntries browse;

  /// A prompt opened again to be answered anew.
  final Json? initialAnswers;
  final List<String>? initialSkipped;
  final bool startAtEnd;

  /// The answers, the `later` prompts of the pages skipped, and those pages.
  final void Function(Json answers, List<String> later, List<String> skipped) onConfirm;
  final VoidCallback onSkip;

  /// Back from the first page: take back the prompt before it.
  final VoidCallback? onBack;

  @override
  State<PromptDialog> createState() => _PromptDialogState();
}

typedef _Shown = ({PromptPage page, List<PromptStepState> steps});

class _PromptDialogState extends State<PromptDialog> {
  late Json _answers;
  late final List<PromptPage> _pages = promptPages(widget.prompt);
  late Set<String> _skipped;
  late String _pageName;
  final _catalogs = <String, CatalogRead>{};
  final _scroll = ScrollController();

  bool get _paged => truthy(widget.prompt['paged']);

  List<Json> get _steps => [
    for (final s in (widget.prompt['steps'] as List?) ?? const [])
      if (s is Json) s,
  ];

  PromptState _state(Json answers, Set<String> skipped) => promptState(
    widget.prompt,
    context: widget.sheet,
    answers: answers,
    row: widget.row,
    document: widget.document,
    data: widget.data,
    catalogs: _catalogs,
    skipped: skipped,
  );

  List<_Shown> _shownPages(List<PromptStepState> steps) {
    final byKey = {for (final s in steps) '${s.step['key']}': s};
    return [
      for (final page in _pages)
        if (page.keys.any(byKey.containsKey))
          (page: page, steps: [for (final k in page.keys) ?byKey[k]]),
    ];
  }

  @override
  void initState() {
    super.initState();
    // Numbers start from their worked-out default, which counts as an answer.
    _answers = {...?widget.initialAnswers};
    for (final step in _steps) {
      final key = '${step['key']}';
      if (step['type'] != 'number' || _answers.containsKey(key)) continue;
      final value = numberDefault(step, promptContext(widget.sheet, _answers, widget.row));
      if (value != null) _answers[key] = value;
    }
    final first = _shownPages(_state(_answers, const {}).steps);
    _pageName = (widget.startAtEnd ? first.lastOrNull : first.firstOrNull)?.page.name ?? '';
    _skipped = {...?widget.initialSkipped}..remove(_pageName);
    _loadCatalogs();
  }

  // Two steps asking for the same content type with the same fixed filters
  // share a read.
  void _loadCatalogs() {
    final wanted = <String, Json>{};
    for (final step in _steps) {
      final key = catalogKey(step);
      if (key != null) wanted.putIfAbsent(key, () => step);
    }
    for (final MapEntry(:key, value: step) in wanted.entries) {
      loadCatalog(step, widget.browse)
          .then<CatalogRead>(CatalogRead.entries)
          .catchError(
            (Object e) => CatalogRead.failed(
              e is GrimoireException ? e.message : "Couldn't read the catalog",
            ),
          )
          .then((read) {
            if (mounted) setState(() => _catalogs[key] = read);
          });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _answer(String key, Object? value) {
    setState(() {
      // Answering a skipped page's question asks the page again.
      for (final page in _pages) {
        if (page.keys.contains(key)) _skipped.remove(page.name);
      }
      _answers = {..._answers};
      if (value == null) {
        _answers.remove(key);
      } else {
        _answers[key] = value;
      }
    });
  }

  ({List<String> later, List<String> skipped}) _outcome(List<_Shown> showing, Set<String> skipped) {
    final pages = [
      for (final s in showing)
        if (skipped.contains(s.page.name)) s.page,
    ];
    return (
      later: {
        for (final p in pages)
          if (p.later != null && p.later!.isNotEmpty) p.later!,
      }.toList(),
      skipped: [for (final p in pages) p.name],
    );
  }

  void _goToPage(PromptPage page) {
    setState(() {
      _skipped.remove(page.name); // a skipped page gone back to is asked again
      _pageName = page.name;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // Skipping a page drops what it was answering; its `later` prompt asks it
  // again. With no page after it, skipping confirms when nothing else is
  // waiting, and otherwise goes to the page that is.
  void _skipPage(_Shown current) {
    final nextSkipped = {..._skipped, current.page.name};
    final nextAnswers = {..._answers}..removeWhere((k, _) => current.page.keys.contains(k));
    setState(() {
      _skipped = nextSkipped;
      _answers = nextAnswers;
    });
    final after = _state(nextAnswers, nextSkipped);
    final remaining = _shownPages(after.steps);
    final order = _pages.indexOf(current.page);
    final following = remaining.where((s) => _pages.indexOf(s.page) > order).firstOrNull;
    if (following != null) return _goToPage(following.page);
    if (after.steps.isNotEmpty && after.steps.every((s) => s.answered)) {
      final o = _outcome(remaining, nextSkipped);
      widget.onConfirm(after.answers, o.later, o.skipped);
      return;
    }
    final waiting = remaining.where((s) => s.steps.any((st) => !st.answered)).firstOrNull;
    if (waiting != null) _goToPage(waiting.page);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = _state(_answers, _skipped);
    // A choice the `filter` no longer lets through is let go.
    if (state.dropped.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _answers = {..._answers};
          for (final MapEntry(:key, :value) in state.dropped.entries) {
            if (value == null) {
              _answers.remove(key);
            } else {
              _answers[key] = value;
            }
          }
        });
      });
    }
    final shown = _shownPages(state.steps);
    var index = shown.indexWhere((s) => s.page.name == _pageName);
    if (index < 0) {
      final order = _pages.indexWhere((p) => p.name == _pageName);
      index = shown.indexWhere((s) => _pages.indexOf(s.page) >= order);
      if (index < 0) index = shown.length - 1;
    }
    final current = index >= 0 ? shown[index] : null;
    final last = index >= shown.length - 1;
    final pageDone = current?.steps.every((s) => s.answered) ?? false;
    final complete = shown.isNotEmpty && state.steps.every((s) => s.answered);
    final skippable = _paged && (current?.page.later?.isNotEmpty ?? false);
    final label = jsString(widget.prompt['label']);

    return Dialog(
      key: const Key('prompt-dialog'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(label, style: text.titleMedium),
              if (widget.sourceLabel != null)
                Text(
                  'From your ${widget.sourceLabel}',
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                ),
              if (_paged && shown.length > 1)
                Text(
                  'Page ${index + 1} of ${shown.length}'
                  '${(current?.page.label ?? '').isNotEmpty ? ' · ${current!.page.label}' : ''}',
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  controller: _scroll,
                  shrinkWrap: true,
                  children: [
                    for (final item in current?.steps ?? const <PromptStepState>[])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (stepLabel(item.step, item.context) case final heading
                                when heading.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(heading, style: text.titleSmall),
                              ),
                            PromptStepControl(
                              key: ValueKey('step-${item.step['key']}'),
                              state: item,
                              document: widget.document,
                              data: widget.data,
                              onAnswer: (v) => _answer('${item.step['key']}', v),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_paged && (index > 0 || widget.onBack != null))
                    TextButton.icon(
                      onPressed: index > 0 ? () => _goToPage(shown[index - 1].page) : widget.onBack,
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Back'),
                    ),
                  TextButton(
                    onPressed: skippable ? () => _skipPage(current!) : widget.onSkip,
                    child: Text(skippable ? 'Skip this page' : 'Choose later'),
                  ),
                  const Spacer(),
                  if (last)
                    FilledButton.icon(
                      key: const Key('prompt-confirm'),
                      onPressed: complete
                          ? () {
                              final o = _outcome(shown, _skipped);
                              widget.onConfirm(state.answers, o.later, o.skipped);
                            }
                          : null,
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Done'),
                    )
                  else
                    FilledButton.icon(
                      key: const Key('prompt-next'),
                      onPressed: pageDone ? () => _goToPage(shown[index + 1].page) : null,
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: const Text('Next'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

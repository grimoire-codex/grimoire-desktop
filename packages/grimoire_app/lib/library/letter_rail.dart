import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

/// Smallest tab the rail draws: the WCAG minimum target. Largest, so a few
/// letters don't stretch down the page.
const _minTab = 24.0;
const _maxTab = 32.0;

/// The letter rail beside a long list: one tab per run of the list that holds
/// something, neighbours merged into ranges ("U–Z") when space is short. A tab
/// jumps to its run; hovering shows what is there. With the keyboard, the
/// arrows, Home and End move along it and a letter goes to its tab. Mirrors
/// the web's ThumbIndex.
class LetterRail extends StatefulWidget {
  const LetterRail({
    super.key,
    required this.runs,
    required this.current,
    required this.onJump,
    this.noun = 'systems',
    this.unknownLabel,
  });

  final List<IndexRun> runs;

  /// The index of the first item in view, to mark the run it falls in.
  final int current;
  final ValueChanged<int> onJump;

  /// What the list holds, for the previews ("12 systems").
  final String noun;

  /// What the `#` tab shows instead, when it means "unknown" (a year sort's "?").
  final String? unknownLabel;

  @override
  State<LetterRail> createState() => _LetterRailState();
}

class _LetterRailState extends State<LetterRail> {
  final _focus = FocusNode(debugLabel: 'letter rail');
  int? _focused;
  List<RailTab> _tabs = const [];

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  int get _active {
    for (var i = _tabs.length - 1; i >= 0; i--) {
      if (_tabs[i].start <= widget.current) return i;
    }
    return 0;
  }

  void _go(int i) {
    if (_tabs.isEmpty) return;
    final at = i.clamp(0, _tabs.length - 1);
    setState(() => _focused = at);
    widget.onJump(_tabs[at].start);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final from = _focused ?? _active;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _go(from + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _go(from - 1);
    } else if (key == LogicalKeyboardKey.home) {
      _go(0);
    } else if (key == LogicalKeyboardKey.end) {
      _go(_tabs.length - 1);
    } else if (e.character case final c? when c.trim().isNotEmpty) {
      final hit = _tabs.indexWhere((t) => tabMatches(t, c));
      if (hit < 0) return KeyEventResult.ignored;
      _go(hit);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  String _label(RailTab t) =>
      t.label == '#' && widget.unknownLabel != null ? widget.unknownLabel! : t.label;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final space = box.maxHeight - 16;
      _tabs = mergeTabs(widget.runs, (space / _minTab).floor());
      final height = (space / (_tabs.isEmpty ? 1 : _tabs.length)).clamp(_minTab, _maxTab);
      final active = _active;
      return Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        onFocusChange: (_) => setState(() => _focused = null),
        child: Semantics(
          label: 'Jump to a letter',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Tooltip(
                    waitDuration: const Duration(milliseconds: 250),
                    preferBelow: false,
                    message:
                        '${_tabs[i].count} ${_tabs[i].count == 1 ? widget.noun.replaceAll(RegExp(r's$'), '') : widget.noun}\n'
                        '${_tabs[i].preview.join('\n')}',
                    child: InkWell(
                      key: Key('rail-${_tabs[i].label}'),
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        _focus.requestFocus();
                        _go(i);
                      },
                      child: Container(
                        width: _tabs[i].label.length > 2 ? 44 : 28,
                        height: height,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == (_focused ?? -1) && _focus.hasFocus
                              ? GrimoireColors.cardHover
                              : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _label(_tabs[i]),
                          style: TextStyle(
                            fontSize: _tabs[i].label.length > 2 ? 10 : 12,
                            fontWeight: i == active ? FontWeight.w700 : FontWeight.w400,
                            color: i == active ? GrimoireColors.accent : GrimoireColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

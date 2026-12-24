import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'server_settings.dart';
import 'settings_common.dart';

/// Whose lines the log shows: a username, or empty for everyone's. Set by a
/// user's "View in logs" before Logs opens.
class LogsUser extends Notifier<String> {
  @override
  String build() => '';

  void set(String user) => state = user;
}

final logsUserProvider = NotifierProvider<LogsUser, String>(LogsUser.new);

const _levelColors = {
  'DEBUG': Color(0xFF9CA3AF),
  'INFO': GrimoireColors.text,
  'WARNING': Color(0xFFFBBF24),
  'ERROR': GrimoireColors.danger,
  'CRITICAL': Color(0xFFFF6B6B),
};

const _levelBackgrounds = {
  'WARNING': Color(0x12FBBF24),
  'ERROR': Color(0x17F87171),
  'CRITICAL': Color(0x24FF6B6B),
};

/// The server's recent log: from a level up, for one user or all, followed
/// live, searched, and read further back on request. Mirrors the web's LogsTab.
class LogsSection extends ConsumerStatefulWidget {
  const LogsSection({super.key});

  /// How often new lines are asked for while following live.
  static const every = Duration(seconds: 1);
  static const firstPage = 1000;

  @override
  ConsumerState<LogsSection> createState() => _LogsSectionState();
}

class _LogsSectionState extends ConsumerState<LogsSection> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String _level = 'info';
  List<LogEntry> _entries = const [];
  int _total = 0;
  int _lastSeq = 0;
  List<String> _users = const [];
  bool _live = true;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _pinned = true;
  Object? _error;
  Timer? _timer;
  int _request = 0;

  GrimoireClient get _client => ref.read(activeClientProvider)!;
  String get _user => ref.read(logsUserProvider);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      final pinned = p.pixels >= p.maxScrollExtent - 40;
      if (pinned != _pinned) setState(() => _pinned = pinned);
    });
    _search.addListener(() => setState(() {}));
    ref.listenManual(logsUserProvider, (_, _) => _load());
    _load(first: true);
    _timer = Timer.periodic(LogsSection.every, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    final mine = ++_request;
    // The first time, the state already says so.
    if (!first) {
      setState(() {
        _loading = true;
        _error = null;
        _lastSeq = 0;
        _pinned = true;
      });
    }
    try {
      final page = await _client.logs(level: _level, limit: LogsSection.firstPage, user: _user);
      if (!mounted || mine != _request) return;
      setState(() {
        _entries = page.entries;
        _total = page.total;
        _users = page.users;
        _lastSeq = page.maxSeq;
        _loading = false;
      });
      _toBottom();
    } on GrimoireException catch (e) {
      if (mounted && mine == _request) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  /// New lines since the last, while following live. A missed one is asked
  /// for again at the next beat.
  Future<void> _poll() async {
    if (!_live || _lastSeq == 0 || _loading) return;
    final mine = _request;
    try {
      final page = await _client.logs(level: _level, afterSeq: _lastSeq, user: _user);
      if (!mounted || mine != _request || page.entries.isEmpty) return;
      setState(() {
        _entries = [..._entries, ...page.entries];
        _total = page.total;
        _users = page.users;
        _lastSeq = page.maxSeq;
      });
      if (_pinned) _toBottom();
    } on GrimoireException {
      // Tried again at the next beat.
    }
  }

  Future<void> _older() async {
    final more = _total - _entries.length;
    if (more <= 0 || _loadingOlder) return;
    final mine = _request;
    setState(() => _loadingOlder = true);
    try {
      final page = await _client.logs(
        level: _level,
        limit: more < 500 ? more : 500,
        offset: _entries.length,
        user: _user,
      );
      if (!mounted || mine != _request) return;
      // Kept in place: the lines read stay where they were on screen.
      final before = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
      setState(() {
        _entries = [...page.entries, ..._entries];
        _total = page.total;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.offset + _scroll.position.maxScrollExtent - before);
      });
    } on GrimoireException catch (e) {
      if (mounted) settingsTell(context, 'Couldn\'t read older lines - ${refusal(e)}');
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Widget _row(LogEntry e, String query, String user) {
    final color = _levelColors[e.level] ?? GrimoireColors.text;
    final at = matchAt(e.message, query);
    return Container(
      key: Key('log-${e.seq}'),
      color: _levelBackgrounds[e.level],
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              logTime(e.timestamp),
              maxLines: 1,
              style: const TextStyle(color: GrimoireColors.textMuted),
            ),
          ),
          SizedBox(
            width: 76,
            child: Text(
              e.level,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
          if (e.user != null && e.user!.isNotEmpty && user.isEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: 'Show only ${e.user}\'s lines',
                child: InkWell(
                  key: Key('log-user-${e.seq}'),
                  onTap: () => ref.read(logsUserProvider.notifier).set(e.user!),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: GrimoireColors.border),
                    ),
                    child: Text(e.user!, style: const TextStyle(color: GrimoireColors.textDim)),
                  ),
                ),
              ),
            ),
          Expanded(
            child: SelectableText.rich(
              TextSpan(
                style: TextStyle(color: color),
                children: at < 0
                    ? [TextSpan(text: e.message)]
                    : [
                        TextSpan(text: e.message.substring(0, at)),
                        TextSpan(
                          text: e.message.substring(at, at + query.length),
                          style: const TextStyle(backgroundColor: Color(0x59FBBF24)),
                        ),
                        TextSpan(text: e.message.substring(at + query.length)),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(logsUserProvider);
    final query = _search.text.trim();
    final shown = matching(_entries, query);
    final older = _total - _entries.length;
    return SettingsSection(
      key: const Key('section-logs'),
      title: 'Server log',
      description:
          'The server\'s recent log, newest at the bottom. Following live, new lines arrive '
          'each second.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                key: const Key('log-level'),
                showSelectedIcon: false,
                segments: [
                  for (final l in logLevels)
                    ButtonSegment(
                      value: l,
                      label: Text(l.toUpperCase()),
                      tooltip: 'Show ${l.toUpperCase()} and above',
                    ),
                ],
                selected: {_level},
                onSelectionChanged: (v) {
                  setState(() => _level = v.single);
                  _load();
                },
              ),
              OutlinedButton.icon(
                key: const Key('log-live'),
                onPressed: () => setState(() => _live = !_live),
                icon: Icon(_live ? Icons.pause : Icons.play_arrow, size: 18),
                label: Text(_live ? 'Live' : 'Paused'),
              ),
              SizedBox(
                width: 190,
                child: DropdownButton<String>(
                  key: const Key('log-user'),
                  isExpanded: true,
                  value: user,
                  items: [
                    const DropdownMenuItem(value: '', child: Text('All users')),
                    for (final u in {..._users, if (user.isNotEmpty) user})
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (u) => ref.read(logsUserProvider.notifier).set(u ?? ''),
                ),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  key: const Key('log-search'),
                  controller: _search,
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Search log messages…',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 520,
            decoration: BoxDecoration(
              color: GrimoireColors.bgDeep,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: GrimoireColors.border),
            ),
            child: _error != null
                ? ErrorMessage(error: _error!, onRetry: _load)
                : _loading
                ? const Center(child: Text('Reading the log…'))
                : DefaultTextStyle.merge(
                    style: const TextStyle(fontFamily: 'Menlo', fontSize: 12, height: 1.5),
                    child: Stack(
                      children: [
                        ListView.builder(
                          key: const Key('log-lines'),
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: shown.length + 1,
                          itemBuilder: (_, i) {
                            if (i == 0) {
                              if (older <= 0 && shown.isNotEmpty) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.all(8),
                                child: shown.isEmpty && older <= 0
                                    ? Text(
                                        query.isNotEmpty
                                            ? 'No lines matching "$query"'
                                            : user.isNotEmpty
                                            ? 'No lines from $user at $_level or above.'
                                            : 'No lines at $_level or above.',
                                        key: const Key('log-empty'),
                                        style: const TextStyle(color: GrimoireColors.textMuted),
                                      )
                                    : TextButton(
                                        key: const Key('log-older'),
                                        onPressed: _loadingOlder ? null : _older,
                                        child: Text(
                                          _loadingOlder
                                              ? 'Reading older lines…'
                                              : '↑ $older older lines - read more',
                                        ),
                                      ),
                              );
                            }
                            return _row(shown[i - 1], query, user);
                          },
                        ),
                        if (!_pinned)
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: FilledButton.tonalIcon(
                              key: const Key('log-latest'),
                              onPressed: () {
                                setState(() => _pinned = true);
                                _toBottom();
                              },
                              icon: const Icon(Icons.arrow_downward, size: 16),
                              label: const Text('Jump to latest'),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          if (user.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Text(
                    'Showing only $user\'s lines.',
                    style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                  ),
                  TextButton(
                    key: const Key('log-all-users'),
                    onPressed: () => ref.read(logsUserProvider.notifier).set(''),
                    child: const Text('Show all users'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

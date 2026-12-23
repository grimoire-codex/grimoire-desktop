import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import 'server_settings.dart';

/// The library scan as this page knows it: the server's last word, what the
/// last finished scan found, and whether a stop was asked for.
class ScanState {
  const ScanState({this.status, this.lastResult, this.stopping = false});

  /// Null until the first answer.
  final ScanStatusResponse? status;

  /// The last finished scan that found or changed something.
  final ScanStatusResponse? lastResult;
  final bool stopping;

  bool get running => status?.running ?? false;
}

/// Polls the scan status: every second while a scan runs, every 30 seconds
/// otherwise, and not at all once nothing on screen shows it. Mirrors the
/// web's useScanStatus.
class ScanController extends Notifier<ScanState> {
  static const runningEvery = Duration(seconds: 1);
  static const idleEvery = Duration(seconds: 30);

  Timer? _timer;
  bool? _pacedAsRunning;
  String? _lastJson;

  @override
  ScanState build() {
    ref.onDispose(() => _timer?.cancel());
    Future.microtask(_poll);
    return const ScanState();
  }

  GrimoireClient get _client => ref.read(activeClientProvider)!;

  void _pace() {
    final running = state.running;
    if (_pacedAsRunning == running) return;
    _pacedAsRunning = running;
    _timer?.cancel();
    _timer = Timer.periodic(running ? runningEvery : idleEvery, (_) => _poll());
  }

  Future<void> _poll() async {
    if (!ref.mounted) return;
    try {
      final s = await _client.scanStatus();
      if (!ref.mounted) return;
      final json = jsonEncode(s.toJson());
      // The same answer changes nothing on screen.
      if (json != _lastJson) {
        _lastJson = json;
        final found = !s.running && scanFindings(s).isNotEmpty;
        state = ScanState(
          status: s,
          lastResult: found ? s : (s.running ? null : state.lastResult),
          stopping: s.running && state.stopping,
        );
      }
    } on GrimoireException {
      // Tried again at the next beat.
    }
    if (ref.mounted) _pace();
  }

  /// Starts a rescan of the whole library; a readable error, or null.
  /// With [scope], only that folder of the library (`books/Mothership`).
  Future<String?> start(String metadataMode, {String? scope}) async {
    if (state.running) return null;
    final before = state;
    // Shown as running at once, and polled fast, until the server says.
    state = ScanState(
      status: ScanStatusResponse.fromJson({
        ...?state.status?.toJson(),
        'running': true,
        'phase': 'scanning',
      }),
    );
    _lastJson = null;
    _pace();
    try {
      await _client.rescan(metadataMode: metadataMode, scope: scope);
      return null;
    } on GrimoireException catch (e) {
      if (ref.mounted) {
        state = before;
        _pace();
      }
      return refusal(e);
    } finally {
      if (ref.mounted) unawaited(_poll());
    }
  }

  /// Asks the running scan to stop; a readable error, or null.
  Future<String?> stop() async {
    state = ScanState(status: state.status, lastResult: state.lastResult, stopping: true);
    try {
      final answer = await _client.cancelScan();
      if (!ref.mounted) return null;
      // A scan whose process died is cleared outright; one already over has
      // nothing to stop. Either way nothing runs now.
      if (answer == 'cleared_stale' || answer == 'not_running') {
        state = ScanState(
          status: ScanStatusResponse.fromJson({
            ...?state.status?.toJson(),
            'running': false,
            'phase': null,
          }),
          lastResult: state.lastResult,
        );
        _lastJson = null;
        _pace();
      }
      return null;
    } on GrimoireException catch (e) {
      if (ref.mounted) {
        state = ScanState(status: state.status, lastResult: state.lastResult);
      }
      return refusal(e);
    }
  }
}

final scanProvider = NotifierProvider.autoDispose<ScanController, ScanState>(ScanController.new);

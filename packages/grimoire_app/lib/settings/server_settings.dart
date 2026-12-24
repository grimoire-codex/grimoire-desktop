import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

/// Why a settings change was refused, in the server's own words where it
/// gave any: "That folder does not exist." says more than a plain 404.
String refusal(GrimoireException e) =>
    e.isUnauthorized || e.isNetwork || e.message.isEmpty ? describeError(e) : e.message;

/// The server's settings (admins only), kept as the last answer to a change
/// so every section on the page shows what is in force.
class ServerSettingsController extends AsyncNotifier<SettingsResponse> {
  @override
  Future<SettingsResponse> build() => ref.watch(activeClientProvider)!.serverSettings();

  /// Settings whose boxes take the next value from the server even while
  /// edited, as Autopopulate's do; each box takes its own out.
  final replacing = <String>{};

  /// Saves [changes], by the settings' JSON names; a readable error, or null
  /// once saved. With [replace], what is typed in their boxes gives way.
  Future<String?> save(Map<String, Object?> changes, {bool replace = false}) => run((client) {
    if (replace) replacing.addAll(changes.keys);
    return client.updateServerSettings(changes);
  });

  /// Changes still to be sent, one after another: two at once could answer
  /// out of order, and the older answer would then show settings no longer
  /// in force.
  Future<void> _queue = Future.value();

  /// Reads the settings again, as the server has them now.
  Future<void> reload() async {
    await run((client) => client.serverSettings());
  }

  /// Runs [action], which answers with every setting as it now stands, after
  /// any change already on its way.
  Future<String?> run(Future<SettingsResponse> Function(GrimoireClient client) action) {
    final done = _queue.then((_) => _run(action));
    _queue = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<String?> _run(Future<SettingsResponse> Function(GrimoireClient client) action) async {
    try {
      final answer = await action(ref.read(activeClientProvider)!);
      if (!ref.mounted) return null;
      state = AsyncData(answer);
      // Upload limits and guest codes reach screens outside Settings.
      ref.invalidate(uiSettingsProvider);
      return null;
    } on GrimoireException catch (e) {
      return refusal(e);
    }
  }
}

final serverSettingsProvider =
    AsyncNotifierProvider.autoDispose<ServerSettingsController, SettingsResponse>(
      ServerSettingsController.new,
    );

/// Whether this device is connected with an API key, which the server never
/// lets change how people sign in.
final usesApiKeyProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(activeClientProvider)?.credentials.usesApiKey ?? false,
);

/// A note under a setting an environment variable pins.
class PinnedNote extends StatelessWidget {
  const PinnedNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.lock_outline, size: 15, color: GrimoireColors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, color: GrimoireColors.textDim)),
        ),
      ],
    ),
  );
}

/// "Saved", for a moment after a change took.
class SavedMark extends StatelessWidget {
  const SavedMark({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.check_circle_outline, size: 15, color: GrimoireColors.success),
      SizedBox(width: 4),
      Text('Saved', style: TextStyle(fontSize: 12, color: GrimoireColors.success)),
    ],
  );
}

/// A server setting that is on or off and saves the moment it changes. It
/// shows the new value while saving and goes back, saying why, if the server
/// refuses it.
class ServerSwitch extends ConsumerStatefulWidget {
  const ServerSwitch({
    super.key,
    required this.setting,
    required this.title,
    this.subtitle,
    this.pinnedNote,
    this.blocked = false,
    this.readOnly = false,
    this.confirm,
  });

  /// Its JSON name, such as `guest_access_enabled`.
  final String setting;
  final String title;
  final String? subtitle;

  /// Said when an environment variable pins it (`<setting>_env_locked`).
  final String Function(bool value)? pinnedNote;

  /// Can't be changed now, for a reason said beside it.
  final bool blocked;

  /// The whole area is read-only on this device.
  final bool readOnly;

  /// Asked before changing to the given value; false keeps it.
  final Future<bool> Function(bool next)? confirm;

  @override
  ConsumerState<ServerSwitch> createState() => _ServerSwitchState();
}

class _ServerSwitchState extends ConsumerState<ServerSwitch> {
  bool? _pending;
  bool _saved = false;
  String? _error;

  Future<void> _set(bool next) async {
    if (widget.confirm != null && !await widget.confirm!(next)) return;
    if (!mounted) return;
    setState(() {
      _pending = next;
      _saved = false;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({widget.setting: next});
    if (!mounted) return;
    setState(() {
      _pending = null;
      _error = error;
      _saved = error == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(serverSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final pinned = settingLocked(s, widget.setting);
    final value = _pending ?? settingValue(s, widget.setting) == true;
    final off = pinned || widget.blocked || widget.readOnly || _pending != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: Key('switch-${widget.setting}'),
          contentPadding: EdgeInsets.zero,
          title: Row(
            children: [
              Flexible(child: Text(widget.title)),
              if (_pending != null) ...[
                const SizedBox(width: 10),
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ] else if (_saved) ...[
                const SizedBox(width: 10),
                const SavedMark(),
              ],
            ],
          ),
          subtitle: widget.subtitle == null ? null : Text(widget.subtitle!),
          value: value,
          onChanged: off ? null : _set,
        ),
        if (pinned && widget.pinnedNote != null) PinnedNote(widget.pinnedNote!(value)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Not saved - $_error',
              key: Key('error-${widget.setting}'),
              style: const TextStyle(color: GrimoireColors.danger),
            ),
          ),
      ],
    );
  }
}

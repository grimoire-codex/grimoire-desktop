import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import 'server_settings.dart';
import 'settings_common.dart';

/// "Set by environment", beside a setting an environment variable pins.
class PinnedTag extends StatelessWidget {
  const PinnedTag({super.key});

  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'An environment variable sets this, so it can\'t be changed here.',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_outline, size: 12, color: GrimoireColors.textMuted),
        SizedBox(width: 3),
        Text('Set by environment', style: TextStyle(fontSize: 11, color: GrimoireColors.textMuted)),
      ],
    ),
  );
}

/// A server text setting that saves when its box loses focus or Return is
/// pressed. Typed-but-unsaved text holds Settings open; a reload of the
/// settings replaces the text only where it hasn't been edited.
class SettingTextField extends ConsumerStatefulWidget {
  const SettingTextField({
    super.key,
    required this.setting,
    required this.label,
    this.hint,
    this.placeholder,
    this.readOnly = false,
    this.validate,
    this.onChanged,
    this.trailing,
  });

  /// Its JSON name, such as `oidc_client_id`.
  final String setting;
  final String label;
  final String? hint;
  final String? placeholder;
  final bool readOnly;

  /// Why a value can't be saved, or null when it can.
  final String? Function(String value)? validate;

  /// The text as it is now, typed or loaded.
  final ValueChanged<String>? onChanged;

  /// Beside the box, such as Autopopulate.
  final Widget? trailing;

  @override
  ConsumerState<SettingTextField> createState() => _SettingTextFieldState();
}

class _SettingTextFieldState extends ConsumerState<SettingTextField> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  String? _synced;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  String get _dirtyId => 'field-${widget.setting}';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
    ref.listenManual(serverSettingsProvider, (_, next) => _sync(next.value), fireImmediately: true);
  }

  @override
  void didUpdateWidget(SettingTextField old) {
    super.didUpdateWidget(old);
    // Handed another setting: start again from the server's value for it.
    if (old.setting != widget.setting) {
      _synced = null;
      _error = null;
      _saved = false;
      _sync(ref.read(serverSettingsProvider).value);
    }
  }

  /// Takes the server's value only where the box still holds the last one it
  /// showed, so a save elsewhere doesn't wipe what is being typed here.
  void _sync(SettingsResponse? s) {
    if (s == null) return;
    final server = settingText(s, widget.setting);
    final replace = ref.read(serverSettingsProvider.notifier).replacing.remove(widget.setting);
    if (server == _synced && !replace) return;
    if (_synced == null || _text.text == _synced || replace) {
      _text.text = server;
      if (replace) Future.microtask(() => mounted ? _mark() : null);
      if (widget.onChanged case final changed?) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) changed(server);
        });
      }
    }
    _synced = server;
  }

  @override
  void deactivate() {
    final dirty = ref.read(settingsDirtyProvider.notifier);
    final id = _dirtyId;
    Future.microtask(() => dirty.mark(id, false));
    super.deactivate();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _server() {
    final s = ref.read(serverSettingsProvider).value;
    return s == null ? '' : settingText(s, widget.setting);
  }

  void _mark() => ref
      .read(settingsDirtyProvider.notifier)
      .mark(_dirtyId, _text.text.trim() != _server().trim());

  Future<void> _save() async {
    if (!mounted || _saving || widget.readOnly) return;
    final s = ref.read(serverSettingsProvider).value;
    if (s == null || settingLocked(s, widget.setting)) return;
    final value = _text.text.trim();
    if (value == settingText(s, widget.setting).trim()) return;
    final invalid = widget.validate?.call(value);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _saved = false;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({widget.setting: value});
    if (!mounted) return;
    // Shown as the server keeps it (trimmed), unless typed on meanwhile.
    if (error == null && _synced != null && _text.text.trim() == value) _text.text = _synced!;
    setState(() {
      _saving = false;
      _error = error == null ? null : 'Not saved - $error';
      _saved = error == null;
    });
    _mark();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(serverSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final pinned = settingLocked(s, widget.setting);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(widget.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              if (pinned) const PinnedTag(),
              if (_saving)
                const SizedBox.square(
                  dimension: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (_saved)
                const SavedMark(),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: Key('setting-${widget.setting}'),
                  controller: _text,
                  focusNode: _focus,
                  enabled: !pinned && !widget.readOnly,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.placeholder,
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                  onChanged: (v) {
                    _mark();
                    if (_error != null) setState(() => _error = null);
                    widget.onChanged?.call(v);
                  },
                  onSubmitted: (_) => _save(),
                ),
              ),
              if (widget.trailing != null) ...[const SizedBox(width: 8), widget.trailing!],
            ],
          ),
          if (widget.hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                widget.hint!,
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

/// A server setting picked from a list, saving as soon as it changes.
class SettingMenu extends ConsumerStatefulWidget {
  const SettingMenu({
    super.key,
    required this.setting,
    required this.label,
    required this.options,
    required this.fallback,
    this.hint,
    this.readOnly = false,
    this.unknownLabel,
  });

  final String setting;
  final String label;

  /// Each value, with its name.
  final Map<String, String> options;

  /// What an empty value means.
  final String fallback;
  final String? hint;
  final bool readOnly;

  /// How a stored value the list doesn't offer is named, so it shows as what
  /// it is rather than as the first option.
  final String Function(String value)? unknownLabel;

  @override
  ConsumerState<SettingMenu> createState() => _SettingMenuState();
}

class _SettingMenuState extends ConsumerState<SettingMenu> {
  String? _pending;
  bool _saved = false;
  String? _error;

  Future<void> _set(String value) async {
    setState(() {
      _pending = value;
      _saved = false;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({widget.setting: value});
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
    final stored = settingText(s, widget.setting);
    final value = _pending ?? (stored.isEmpty ? widget.fallback : stored);
    final known = widget.options.containsKey(value);
    final pinned = settingLocked(s, widget.setting);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(widget.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              if (pinned) const PinnedTag(),
              if (_pending != null)
                const SizedBox.square(
                  dimension: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (_saved)
                const SavedMark(),
            ],
          ),
          SizedBox(
            width: 280,
            child: DropdownButton<String>(
              key: Key('setting-${widget.setting}'),
              isExpanded: true,
              value: value,
              items: [
                if (!known)
                  DropdownMenuItem(
                    value: value,
                    enabled: false,
                    child: Text(widget.unknownLabel?.call(value) ?? value),
                  ),
                for (final e in widget.options.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: pinned || widget.readOnly || _pending != null
                  ? null
                  : (v) {
                      if (v != null && v != value) _set(v);
                    },
            ),
          ),
          if (widget.hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                widget.hint!,
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted, height: 1.4),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Not saved - $_error',
                style: const TextStyle(color: GrimoireColors.danger),
              ),
            ),
        ],
      ),
    );
  }
}

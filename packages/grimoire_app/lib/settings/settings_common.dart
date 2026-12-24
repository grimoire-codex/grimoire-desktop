import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import '../campaigns/campaign_format.dart';

/// Sections holding edits not yet saved, by id. Leaving an area, or
/// Settings, asks first while any do.
class SettingsDirty extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void mark(String id, bool dirty) {
    // A closing editor clears its mark after the frame, when Settings (or the
    // whole app) may already be gone.
    if (!ref.mounted || dirty == state.contains(id)) return;
    state = dirty ? {...state, id} : ({...state}..remove(id));
  }

  void clear() => state = const {};
}

final settingsDirtyProvider = NotifierProvider<SettingsDirty, Set<String>>(SettingsDirty.new);

/// Asks whether to leave edits unsaved; true to leave.
Future<bool> confirmDiscard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('discard-dialog'),
        title: const Text('Leave without saving?'),
        content: const Text('Your changes in this area have not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('discard-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard changes'),
          ),
        ],
      ),
    ) ==
    true;

/// Opens Settings area [area], asking first while edits are unsaved.
Future<void> openSettingsArea(BuildContext context, WidgetRef ref, String area) async {
  if (ref.read(settingsDirtyProvider).isNotEmpty) {
    if (!await confirmDiscard(context)) return;
    ref.read(settingsDirtyProvider.notifier).clear();
  }
  if (context.mounted) context.go('/settings/$area');
}

/// Asks to go ahead with something that can't be taken back; true to go on.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool danger = true,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 420, child: Text(message)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: danger ? FilledButton.styleFrom(backgroundColor: GrimoireColors.danger) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

void settingsTell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Copies [text], and says so.
Future<void> copyText(BuildContext context, String text, {String what = 'Copied'}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) settingsTell(context, what);
}

/// A server time, which may come without its zone (it is UTC), as local time.
DateTime? serverTime(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final zoned = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(iso) ? iso : '${iso}Z';
  return DateTime.tryParse(zoned)?.toLocal();
}

/// A server time in words, or null.
String? whenText(String? iso) {
  final at = serverTime(iso);
  return at == null ? null : formatDateTime(at);
}

/// One titled section of a settings area.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    this.description,
    required this.child,
    this.danger = false,
  });

  final String title;
  final String? description;
  final Widget child;
  final bool danger;

  @override
  // A Material, so the lists and switches inside show their highlights.
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Material(
      color: GrimoireColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: danger ? GrimoireColors.danger.withValues(alpha: 0.5) : GrimoireColors.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: danger ? GrimoireColors.danger : GrimoireColors.text,
                ),
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 4),
              Text(
                description!,
                style: const TextStyle(fontSize: 13, color: GrimoireColors.textMuted, height: 1.4),
              ),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    ),
  );
}

/// [child] with a tooltip saying [message], or as it is when there is none.
Widget maybeTooltip(String? message, Widget child) =>
    message == null ? child : Tooltip(message: message, child: child);

/// An error line under a form, or nothing.
class SettingsError extends StatelessWidget {
  const SettingsError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message!, style: const TextStyle(color: GrimoireColors.danger)),
        );
}

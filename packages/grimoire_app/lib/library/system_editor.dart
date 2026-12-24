import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../settings/settings_common.dart' show confirmAction;
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'codex_panel.dart';
import 'edit_drafts.dart';
import 'edit_fields.dart';
import 'library_providers.dart';
import 'metadata_fetch_dialog.dart';
import 'system_filters.dart' show tell;

/// A system's books, for choosing which one's cover it shows.
final coverChoicesProvider = FutureProvider.autoDispose.family<List<BookOut>, String>(
  (ref, systemId) async =>
      (await ref.watch(activeClientProvider)!.systemBooks(systemId, limit: 200)).books,
);

/// Everything shown after a system's metadata changes.
void refreshSystem(WidgetRef ref, String systemId) {
  ref.invalidate(systemProvider(systemId));
  ref.invalidate(systemsProvider);
}

/// A system's metadata, edited and saved together (only what changed is
/// sent); its cover, chosen from its books or uploaded, changed at once; and,
/// when it holds nothing, deleting it. GMs and admins; who can see it is an
/// admin's. Mirrors the web's SystemEditor.
class SystemEditorDialog extends ConsumerStatefulWidget {
  const SystemEditorDialog({super.key, required this.system});

  final SystemDetail system;

  @override
  ConsumerState<SystemEditorDialog> createState() => _SystemEditorDialogState();
}

class _SystemEditorDialogState extends ConsumerState<SystemEditorDialog> {
  late final _draft = SystemDraft(widget.system);
  String? _error;
  bool _saving = false;

  SystemDetail get s => widget.system;

  Future<void> _fetch() async {
    final saved = await fetchMetadata(context, kind: 'systems', id: s.id, query: s.name);
    if (saved == null || !mounted) return;
    setState(() => _draft.merge(saved));
    refreshSystem(ref, s.id);
  }

  Future<void> _save() async {
    final problem = _draft.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final admin = ref.read(currentUserProvider).value?.role == 'admin';
    final changes = _draft.changes(admin: admin);
    if (changes.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(activeClientProvider)!.updateSystem(s.id, changes);
      refreshSystem(ref, s.id);
      if (!mounted) return;
      Navigator.pop(context, true);
      tell(context, 'Saved ${_draft.edited()['name']}.');
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = describeError(e);
        });
      }
    }
  }

  Future<void> _cover({required bool remove}) async {
    final client = ref.read(activeClientProvider)!;
    try {
      if (remove) {
        await client.removeSystemCover(s.id);
      } else {
        final image = await ref.read(imagePickerProvider)();
        if (image == null) return;
        await client.uploadSystemCover(s.id, image);
      }
      refreshSystem(ref, s.id);
      if (mounted) tell(context, remove ? 'Cover removed.' : 'Cover uploaded.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmAction(
      context,
      title: 'Delete ${s.name}?',
      message:
          'It holds no books and no other systems. Its record goes; nothing in the library '
          'folder changes.',
      action: 'Delete system',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(activeClientProvider)!.deleteSystem(s.id);
      ref.invalidate(systemsProvider);
      if (!mounted) return;
      Navigator.pop(context, true);
      context.go(
        s.parentId != null
            ? '/system/${Uri.encodeComponent(s.parentId!)}'
            : (s.gameType == 'wargame' ? '/armory' : '/library'),
      );
      tell(context, 'Deleted ${s.name}.');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(coverChoicesProvider(s.id)).value ?? const <BookOut>[];
    final empty = s.bookCount == 0 && s.childCount == 0;
    final canFetch =
        (ref.watch(metadataSourcesProvider((kind: 'systems', id: s.id))).value ??
                const <MetadataSource>[])
            .isNotEmpty;
    return AlertDialog(
      key: const Key('system-editor'),
      title: Text('Edit ${s.name}'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          // Room above the first field for its floating label.
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (canFetch)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    key: const Key('fetch-metadata'),
                    onPressed: _fetch,
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: const Text('Fetch metadata…'),
                  ),
                ),
              SystemFields(draft: _draft, coverChoices: books, onChanged: () => setState(() {})),
              Row(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('system-cover-upload'),
                    onPressed: () => _cover(remove: false),
                    icon: const Icon(Icons.image_outlined, size: 16),
                    label: const Text('Upload a cover…'),
                  ),
                  if (s.hasCover)
                    TextButton(
                      key: const Key('system-cover-remove'),
                      onPressed: () => _cover(remove: true),
                      child: const Text('Remove uploaded cover'),
                    ),
                ],
              ),
              CodexPanel(
                kind: 'systems',
                id: s.id,
                codexId: s.codexId,
                onLinkChanged: () => refreshSystem(ref, s.id),
              ),
              if (empty) ...[
                const Divider(),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'This system holds no books and no other systems.',
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('system-delete'),
                      style: OutlinedButton.styleFrom(foregroundColor: GrimoireColors.danger),
                      onPressed: _delete,
                      child: const Text('Delete system'),
                    ),
                  ],
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  key: const Key('editor-error'),
                  style: const TextStyle(color: GrimoireColors.danger),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('editor-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

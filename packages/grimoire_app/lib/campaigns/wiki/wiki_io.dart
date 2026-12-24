import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/async_body.dart';
import '../../widgets/save_file.dart';
import 'wiki_providers.dart';
import '../../app/app_host.dart';

// ------------------------------------------------------------------ export

const _formats = [
  (
    format: 'md',
    icon: Icons.folder_zip_outlined,
    label: 'Markdown folder (.zip)',
    hint: 'One file per page, with frontmatter. Can be imported again.',
  ),
  (
    format: 'mdfile',
    icon: Icons.description_outlined,
    label: 'Single Markdown file',
    hint: 'Every page in one document, for reading or printing.',
  ),
  (
    format: 'json',
    icon: Icons.data_object,
    label: 'JSON bundle',
    hint: 'The whole wiki as Grimoire JSON. Can be imported again.',
  ),
];

/// The wiki's Export button: a menu of formats, each saved where the user
/// says. Open to every member, archived campaigns included, and holding only
/// the pages they can read.
class WikiExportButton extends ConsumerStatefulWidget {
  const WikiExportButton({super.key, required this.campaignId, required this.campaignName});

  final String campaignId;
  final String campaignName;

  @override
  ConsumerState<WikiExportButton> createState() => _WikiExportButtonState();
}

class _WikiExportButtonState extends ConsumerState<WikiExportButton> {
  bool _busy = false;

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _export(String format) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final file = await client.exportWiki(widget.campaignId, format);
      final ext = switch (format) {
        'json' => 'json',
        'mdfile' => 'md',
        _ => 'zip',
      };
      final name = file.filename ?? '${widget.campaignName}-wiki.$ext';
      final path = await ref.read(saveBytesProvider)(
        safeFileName(name, fallback: 'wiki.$ext'),
        file.bytes,
      );
      if (path != null && mounted) _tell('Saved to $path');
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
    } on FileSystemException catch (e) {
      if (mounted) _tell("Couldn't save the file: ${e.message}");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final f in _formats)
        MenuItemButton(
          key: Key('wiki-export-${f.format}'),
          leadingIcon: Icon(f.icon, size: 18),
          onPressed: () => _export(f.format),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(f.label),
                  Text(
                    f.hint,
                    style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
    builder: (context, menu, _) => TextButton.icon(
      key: const Key('wiki-export'),
      onPressed: _busy ? null : () => menu.isOpen ? menu.close() : menu.open(),
      icon: _busy
          ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.download_outlined, size: 16),
      label: const Text('Export'),
    ),
  );
}

// ------------------------------------------------------------------ import

/// A picked folder's notes, read for import.
class NoteFolder {
  const NoteFolder(this.files, {this.problem});

  final List<({String path, List<int> bytes})> files;

  /// Why it can't be imported in one go, when it can't.
  final String? problem;
}

/// Reads the Markdown and text files under [dir], each named by its path
/// from the folder itself (`Vault/Places/Waterdeep.md`), so the folder and
/// the folders in it become parent pages. Dot folders such as `.obsidian`
/// are skipped, as the server would skip them.
Future<NoteFolder> readNoteFolder(String dir) async {
  final root = Directory(dir);
  final top = p.basename(root.path);
  final found = <({String path, File file})>[];
  Future<void> walk(Directory d, String rel) async {
    final entries = await d.list(followLinks: false).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final e in entries) {
      final name = p.basename(e.path);
      if (name.startsWith('.')) continue;
      final path = '$rel/$name';
      if (e is Directory) {
        await walk(e, path);
      } else if (e is File && isImportableNotePath(path)) {
        found.add((path: path, file: e));
      }
    }
  }

  await walk(root, top);
  if (found.length > wikiImportMaxFiles) {
    return const NoteFolder(
      [],
      problem:
          'That folder holds more than $wikiImportMaxFiles Markdown files, more than one '
          'import takes. Import its folders one at a time.',
    );
  }
  final files = <({String path, List<int> bytes})>[];
  var total = 0;
  for (final f in found) {
    final bytes = await f.file.readAsBytes();
    total += bytes.length;
    if (total > wikiImportMaxBytes) {
      return const NoteFolder(
        [],
        problem:
            "That folder's Markdown adds up to more than 25 MB, more than one import takes. "
            'Import its folders one at a time.',
      );
    }
    files.add((path: f.path, bytes: bytes));
  }
  if (files.isEmpty) {
    return const NoteFolder([], problem: 'That folder has no Markdown files in it.');
  }
  return NoteFolder(files);
}

typedef PickNoteFile = Future<Upload?> Function();
typedef PickNoteFolder = Future<NoteFolder?> Function();

const _noteTypes = file_selector.XTypeGroup(
  label: 'Notes',
  extensions: ['zip', 'json', 'lk', 'md', 'markdown', 'txt'],
  uniformTypeIdentifiers: [
    'public.zip-archive',
    'public.json',
    'public.plain-text',
    'net.daringfireball.markdown',
  ],
);

Future<Upload?> pickNoteFile() async {
  final file = await file_selector.openFile(
    // Android's picker hides files whose kind it doesn't know, .md among them.
    acceptedTypeGroups: Platform.isAndroid ? const [] : const [_noteTypes],
  );
  if (file == null) return null;
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    // The server tells the kinds apart by name and content.
    contentType: 'application/octet-stream',
  );
}

Future<NoteFolder?> pickNoteFolder() async {
  final dir = await file_selector.getDirectoryPath(confirmButtonText: 'Import This Folder');
  return dir == null ? null : readNoteFolder(dir);
}

/// How the import dialog asks for a file or a folder. Tests swap in their own.
final noteFilePickerProvider = Provider<PickNoteFile>((ref) => pickNoteFile);
final noteFolderPickerProvider = Provider<PickNoteFolder>((ref) => pickNoteFolder);

/// Adds pages from a file or a folder. Mirrors the web's `WikiImportModal.tsx`.
class WikiImportDialog extends ConsumerStatefulWidget {
  const WikiImportDialog({super.key, required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<WikiImportDialog> createState() => _WikiImportDialogState();
}

class _WikiImportDialogState extends ConsumerState<WikiImportDialog> {
  bool _busy = false;
  String? _error;
  WikiImportOut? _result;

  Future<void> _run(Future<WikiImportOut> Function(GrimoireClient client) send) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await send(client);
      if (!mounted) return;
      setState(() => _result = result);
      wikiChanged(ref, widget.campaignId);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFile() async {
    final file = await ref.read(noteFilePickerProvider)();
    if (file == null || !mounted) return;
    await _run((c) => c.importWiki(widget.campaignId, file));
  }

  Future<void> _pickFolder() async {
    setState(() => _error = null);
    final NoteFolder? folder;
    try {
      folder = await ref.read(noteFolderPickerProvider)();
    } on FileSystemException catch (e) {
      if (mounted) setState(() => _error = "Couldn't read that folder: ${e.message}");
      return;
    }
    if (folder == null || !mounted) return;
    if (folder.problem != null) {
      setState(() => _error = folder!.problem);
      return;
    }
    await _run((c) => c.importWikiFolder(widget.campaignId, folder!.files));
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    // Phones hand apps files, not folders.
    final folders = !ref.watch(appHostProvider).phone;
    return AlertDialog(
      key: const Key('import-dialog'),
      title: const Text('Import wiki pages'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add pages from Markdown, a Grimoire JSON bundle, or a LegendKeeper export. '
              'Page nesting is kept, and folders become parent pages, in a zip or a chosen '
              'folder. Existing pages are never overwritten.',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 6),
            Text(
              folders
                  ? 'Takes .zip, .json, .lk, .md, .markdown or .txt, or a folder of Markdown.'
                  : 'Takes .zip, .json, .lk, .md, .markdown or .txt.',
              style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                key: const Key('import-status'),
                result == null
                    ? (_busy ? 'Importing…' : '')
                    : result.imported == 1
                    ? 'Imported 1 page.'
                    : 'Imported ${result.imported} pages.',
                style: const TextStyle(color: GrimoireColors.accent),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                key: const Key('import-error'),
                style: const TextStyle(color: GrimoireColors.danger),
              ),
          ],
        ),
      ),
      actions: result != null
          ? [
              FilledButton(
                key: const Key('import-close'),
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ]
          : [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              if (folders)
                OutlinedButton.icon(
                  key: const Key('import-folder'),
                  onPressed: _busy ? null : _pickFolder,
                  icon: const Icon(Icons.drive_folder_upload_outlined, size: 18),
                  label: const Text('Choose folder'),
                ),
              FilledButton.icon(
                key: const Key('import-file'),
                onPressed: _busy ? null : _pickFile,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Choose file'),
              ),
            ],
    );
  }
}
